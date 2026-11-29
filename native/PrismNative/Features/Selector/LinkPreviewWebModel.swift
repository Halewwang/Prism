import AppKit
import Observation
import SwiftUI
import WebKit

enum LinkPreviewNavigationPolicy {
    static func canOpen(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil
        else {
            return false
        }
        return true
    }
}

enum LinkPreviewJavaScriptDialogPolicy {
    static let maxDialogsPerNavigation = 3
    static let rapidBurstThresholdSeconds: TimeInterval = 1.0
    static let maxRapidBurstCount = 2
    static let maxMessageLength = 500
    static let maxDefaultInputLength = 200

    static func isOpaqueOrigin(frameHost: String) -> Bool {
        frameHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func attributedTitle(frameHost: String, pageHost: String?) -> String {
        let trimmedFrameHost = frameHost.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedFrameHost.isEmpty {
            return String(
                format: String(localized: "preview.jsDialog.pageTitleFormat", defaultValue: "Webpage %@ says:"),
                trimmedFrameHost
            )
        }
        let trimmedPageHost = pageHost?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmedPageHost.isEmpty {
            return String(
                format: String(localized: "preview.jsDialog.embeddedTitleFormat", defaultValue: "Embedded content on %@ says:"),
                trimmedPageHost
            )
        }
        return String(localized: "preview.jsDialog.unknownTitle", defaultValue: "An embedded webpage says:")
    }

    static func truncated(_ text: String, maxLength: Int) -> String {
        guard text.count > maxLength, maxLength > 1 else { return text }
        return String(text.prefix(maxLength - 1)) + "…"
    }
}

struct LinkPreviewDownloadFallback {
    let url: URL
    let documentURL: URL?

    func remainsValid(for documentURL: URL?) -> Bool { self.documentURL == documentURL }
}

@MainActor
@Observable
final class LinkPreviewWebModel: NSObject, WKNavigationDelegate, WKUIDelegate {
    private(set) var currentURL: URL
    private(set) var canGoBack = false
    private(set) var canGoForward = false
    private(set) var isLoading = false
    private(set) var progress: Double = 0
    private(set) var errorMessage: String?
    private(set) var pageScale: CGFloat = 1
    private(set) var isSecureConnection = false
    var navigationEnabled = true
    @ObservationIgnored let webView: WKWebView
    @ObservationIgnored private var observations: [NSKeyValueObservation] = []
    @ObservationIgnored private var hasStarted = false
    @ObservationIgnored private var hasStopped = false
    @ObservationIgnored private var downloadFallback: LinkPreviewDownloadFallback?
    @ObservationIgnored private var uncommittedAddress: URL?
    @ObservationIgnored var browserShortcutAction: (@MainActor (Int) -> Void)?
    @ObservationIgnored private var browserShortcutCount = 0
    @ObservationIgnored private var shortcutFrames: [String: WKFrameInfo] = [:]
    @ObservationIgnored private var scriptDialogs: [UUID: (alert: NSAlert, completion: @MainActor (NSApplication.ModalResponse) -> Void)] = [:]
    @ObservationIgnored private var scriptDialogsSuppressedForPage = false
    @ObservationIgnored private var scriptDialogCountForPage = 0
    @ObservationIgnored private var rapidScriptDialogBurstCount = 0
    @ObservationIgnored private var lastScriptDialogDismissedAt: Date?

    init(url: URL, configuration: WKWebViewConfiguration = WKWebViewConfiguration()) {
        currentURL = url
        isSecureConnection = url.scheme?.lowercased() == "https"
        if configuration.applicationNameForUserAgent == nil {
            configuration.applicationNameForUserAgent = LinkPreviewBrowserIdentity.systemApplicationName
        }
        if configuration.mediaTypesRequiringUserActionForPlayback.isEmpty {
            configuration.mediaTypesRequiringUserActionForPlayback = .all
        }
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        // Isolate the bridge from website scripts; only trusted key events request handoff.
        let keyboardHandler = LinkPreviewShortcutMessageHandler()
        keyboardHandler.owner = self
        configuration.userContentController.add(keyboardHandler, contentWorld: LinkPreviewWebShortcuts.world, name: LinkPreviewWebShortcuts.handlerName)
        configuration.userContentController.addUserScript(WKUserScript(
            source: LinkPreviewWebShortcuts.source, injectionTime: .atDocumentStart,
            forMainFrameOnly: false, in: LinkPreviewWebShortcuts.world
        ))
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsMagnification = true
        webView.setAccessibilityIdentifier("linkPreview.webView")
        observations = [
            webView.observe(\.url, options: [.new]) { [weak self] _, _ in self?.scheduleUpdate() },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in self?.scheduleUpdate() },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] _, _ in self?.scheduleUpdate() },
            webView.observe(\.isLoading, options: [.new]) { [weak self] _, _ in self?.scheduleUpdate() },
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] _, _ in self?.scheduleUpdate() },
            webView.observe(\.hasOnlySecureContent, options: [.new]) { [weak self] _, _ in self?.scheduleUpdate() },
            webView.observe(\.pageZoom, options: [.new]) { [weak self] _, _ in self?.scheduleUpdate() },
            webView.observe(\.magnification, options: [.new]) { [weak self] _, _ in self?.scheduleUpdate() },
        ]
    }

    nonisolated private func scheduleUpdate() {
        Task { @MainActor [weak self] in self?.update() }
    }

    var handoffURL: URL {
        if let uncommittedAddress { return uncommittedAddress }
        if let downloadFallback, downloadFallback.remainsValid(for: webView.backForwardList.currentItem?.url) {
            return downloadFallback.url
        }
        if let url = webView.url, LinkPreviewNavigationPolicy.canOpen(url) { return url }
        return currentURL
    }

    func start() {
        guard !hasStarted, !hasStopped else { return }
        hasStarted = true
        load(currentURL)
    }

    func load(_ url: URL) {
        guard !hasStopped, navigationEnabled, LinkPreviewNavigationPolicy.canOpen(url) else { return }
        resetScriptDialogState()
        uncommittedAddress = url
        downloadFallback = nil
        errorMessage = nil
        currentURL = url
        isSecureConnection = url.scheme?.lowercased() == "https"
        webView.load(URLRequest(url: url))
    }

    func goBack() { uncommittedAddress = nil; downloadFallback = nil; errorMessage = nil; webView.goBack() }
    func goForward() { uncommittedAddress = nil; downloadFallback = nil; errorMessage = nil; webView.goForward() }
    func reload() {
        errorMessage = nil
        if uncommittedAddress != nil || downloadFallback != nil || webView.url == nil { load(currentURL) } else { webView.reload() }
    }

    var zoomPercentage: Int { Int((pageScale * 100).rounded()) }

    func zoom(_ action: LinkPreviewZoomAction) {
        let scale = LinkPreviewPageZoom.scale(after: action, current: webView.pageZoom * webView.magnification)
        webView.magnification = 1
        webView.pageZoom = scale
        pageScale = scale
    }

    func stop() {
        guard !hasStopped else { return }
        hasStopped = true
        uncommittedAddress = nil
        downloadFallback = nil
        resetScriptDialogState()
        let dialogs = scriptDialogs
        scriptDialogs.removeAll()
        for dialog in dialogs.values {
            if let parent = dialog.alert.window.sheetParent {
                parent.endSheet(dialog.alert.window, returnCode: .cancel)
            }
            dialog.completion(.cancel)
        }
        webView.stopLoading()
        webView.closeAllMediaPresentations(completionHandler: nil)
        webView.pauseAllMediaPlayback()
        observations.removeAll()
        webView.navigationDelegate = nil
        webView.uiDelegate = nil
        browserShortcutAction = nil
        shortcutFrames.removeAll()
        webView.configuration.userContentController.removeAllUserScripts()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: LinkPreviewWebShortcuts.handlerName, contentWorld: LinkPreviewWebShortcuts.world)
        // Load about:blank after clearing delegates to terminate timers, WebSockets, and WebAudio immediately.
        webView.load(URLRequest(url: URL(string: "about:blank")!))
    }

    isolated deinit { stop() }

    private static let maxTrackedShortcutFrames = 64

    func updateBrowserShortcuts(count: Int) {
        browserShortcutCount = min(max(0, count), 9)
        for (documentID, frame) in shortcutFrames { updateShortcutFrame(frame, documentID: documentID) }
    }

    func registerShortcutFrame(_ frame: WKFrameInfo, documentID: String) {
        guard !hasStopped else { return }
        if shortcutFrames[documentID] == nil, shortcutFrames.count >= Self.maxTrackedShortcutFrames {
            return
        }
        shortcutFrames[documentID] = frame
        updateShortcutFrame(frame, documentID: documentID)
    }

    func unregisterShortcutFrame(documentID: String) {
        shortcutFrames[documentID] = nil
    }

    private func updateShortcutFrame(_ frame: WKFrameInfo, documentID: String) {
        webView.evaluateJavaScript("globalThis.prismSetBrowserShortcutCount(\(browserShortcutCount))", in: frame, in: LinkPreviewWebShortcuts.world) { [weak self] result in
            if case let .failure(error) = result, (error as? WKError)?.code == .javaScriptInvalidFrameTarget,
               self?.shortcutFrames[documentID] === frame {
                self?.shortcutFrames[documentID] = nil
            }
        }
    }

    private func update() {
        if let downloadFallback, !downloadFallback.remainsValid(for: webView.backForwardList.currentItem?.url) {
            self.downloadFallback = nil
            errorMessage = nil
        }
        if uncommittedAddress == nil, let url = downloadFallback?.url ?? webView.url,
           LinkPreviewNavigationPolicy.canOpen(url) { currentURL = url }
        canGoBack = webView.canGoBack
        canGoForward = webView.canGoForward
        isLoading = webView.isLoading
        progress = webView.estimatedProgress
        if let activeURL = webView.url, LinkPreviewNavigationPolicy.canOpen(activeURL) {
            isSecureConnection = activeURL.scheme?.lowercased() == "https" && webView.hasOnlySecureContent
        } else {
            isSecureConnection = currentURL.scheme?.lowercased() == "https"
        }
        pageScale = webView.pageZoom * webView.magnification
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void) {
        guard navigationEnabled else { decisionHandler(.cancel); return }
        guard let url = action.request.url else { decisionHandler(.cancel); return }
        // Embedded frames need local documents; only HTTP(S) can become the top-level page.
        if action.targetFrame?.isMainFrame == false, ["about", "blob", "data"].contains((url.scheme ?? "").lowercased()) {
            decisionHandler(.allow)
        } else if LinkPreviewNavigationPolicy.canOpen(url) {
            if action.shouldPerformDownload, action.targetFrame?.isMainFrame != false {
                presentDownloadFallback(for: url, in: webView)
                decisionHandler(.cancel)
            } else if action.targetFrame == nil {
                webView.load(action.request)
                decisionHandler(.cancel)
            } else {
                decisionHandler(.allow)
            }
        } else {
            if action.targetFrame?.isMainFrame != false {
                errorMessage = String(localized: "preview.unsupportedLink", defaultValue: "This link cannot open in the preview. Continue in a browser.")
            }
            decisionHandler(.cancel)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping @MainActor (WKNavigationResponsePolicy) -> Void) {
        let isAttachment: Bool
        if let httpResponse = response.response as? HTTPURLResponse,
           let disposition = httpResponse.value(forHTTPHeaderField: "Content-Disposition") {
            isAttachment = disposition
                .split(separator: ";")
                .first?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased() == "attachment"
        } else {
            isAttachment = false
        }
        if !response.canShowMIMEType || isAttachment {
            if response.isForMainFrame {
                presentDownloadFallback(for: response.response.url, in: webView)
            }
            decisionHandler(.cancel)
        } else { decisionHandler(.allow) }
    }

    private func presentDownloadFallback(for url: URL?, in webView: WKWebView) {
        if let url, LinkPreviewNavigationPolicy.canOpen(url) {
            uncommittedAddress = nil
            downloadFallback = LinkPreviewDownloadFallback(url: url, documentURL: webView.backForwardList.currentItem?.url)
            currentURL = url
            isSecureConnection = url.scheme?.lowercased() == "https"
        }
        errorMessage = String(localized: "preview.download", defaultValue: "Open this link in a browser to download the file.")
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        resetScriptDialogState()
        shortcutFrames.removeAll()
        downloadFallback = nil; errorMessage = nil; update()
    }
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) { uncommittedAddress = nil; update() }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { update() }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) { failed(error) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) { failed(error) }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        shortcutFrames.removeAll()
        errorMessage = String(localized: "preview.processStopped", defaultValue: "The preview stopped. Reload to continue.")
        update()
    }

    private func failed(_ error: any Error) {
        guard downloadFallback == nil, (error as NSError).code != NSURLErrorCancelled else { return }
        errorMessage = error.localizedDescription
        update()
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard navigationEnabled else { return nil }
        if let url = action.request.url, LinkPreviewNavigationPolicy.canOpen(url) { webView.load(action.request) }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        requestMediaCapturePermissionFor origin: WKSecurityOrigin,
        initiatedByFrame frame: WKFrameInfo,
        type: WKMediaCaptureType,
        decisionHandler: @escaping @MainActor (WKPermissionDecision) -> Void
    ) {
        // Quick link previews never grant camera or microphone capture permissions.
        decisionHandler(.deny)
    }

    func webView(
        _ webView: WKWebView,
        runOpenPanelWith parameters: WKOpenPanelParameters,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping @MainActor ([URL]?) -> Void
    ) {
        // Quick link previews do not expose local file pickers; continue in a browser for uploads.
        completionHandler(nil)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor () -> Void) {
        guard let window = webView.window, allowNextScriptDialog() else {
            completionHandler()
            return
        }
        let alert = makeScriptAlert(
            frameHost: frame.securityOrigin.host,
            message: message
        )
        presentScriptDialogWithTracking(alert, in: window) { _ in completionHandler() }
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping @MainActor (Bool) -> Void) {
        guard let window = webView.window, allowNextScriptDialog() else {
            completionHandler(false)
            return
        }
        let alert = makeScriptAlert(
            frameHost: frame.securityOrigin.host,
            message: message
        )
        alert.addButton(withTitle: String(localized: "preview.ok", defaultValue: "OK"))
        alert.addButton(withTitle: String(localized: "selector.cancel", defaultValue: "Cancel"))
        presentScriptDialogWithTracking(alert, in: window) { completionHandler($0 == .alertFirstButtonReturn) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?, initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping @MainActor (String?) -> Void) {
        // Never allow opaque-origin frames (data:/blob:/about:/sandbox) to present a native text input sheet.
        if LinkPreviewJavaScriptDialogPolicy.isOpaqueOrigin(frameHost: frame.securityOrigin.host) {
            errorMessage = String(
                localized: "preview.jsDialog.blocked",
                defaultValue: "Pop-up dialogs from this page were blocked. Open in a browser to continue."
            )
            completionHandler(nil)
            return
        }
        guard let window = webView.window, allowNextScriptDialog() else {
            completionHandler(nil)
            return
        }
        let alert = makeScriptAlert(
            frameHost: frame.securityOrigin.host,
            message: prompt
        )
        let truncatedDefault = LinkPreviewJavaScriptDialogPolicy.truncated(
            defaultText ?? "",
            maxLength: LinkPreviewJavaScriptDialogPolicy.maxDefaultInputLength
        )
        let input = NSTextField(string: truncatedDefault)
        input.frame = CGRect(x: 0, y: 0, width: 260, height: 24)
        alert.accessoryView = input
        alert.addButton(withTitle: String(localized: "preview.ok", defaultValue: "OK"))
        alert.addButton(withTitle: String(localized: "selector.cancel", defaultValue: "Cancel"))
        presentScriptDialogWithTracking(alert, in: window) { completionHandler($0 == .alertFirstButtonReturn ? input.stringValue : nil) }
    }

    func allowNextScriptDialog(now: Date = Date()) -> Bool {
        guard !hasStopped, !scriptDialogsSuppressedForPage else { return false }
        if let lastDismissed = lastScriptDialogDismissedAt,
           now.timeIntervalSince(lastDismissed) < LinkPreviewJavaScriptDialogPolicy.rapidBurstThresholdSeconds {
            rapidScriptDialogBurstCount += 1
        } else {
            rapidScriptDialogBurstCount = 0
        }
        if scriptDialogCountForPage >= LinkPreviewJavaScriptDialogPolicy.maxDialogsPerNavigation ||
            rapidScriptDialogBurstCount >= LinkPreviewJavaScriptDialogPolicy.maxRapidBurstCount {
            scriptDialogsSuppressedForPage = true
            errorMessage = String(
                localized: "preview.jsDialog.blocked",
                defaultValue: "Pop-up dialogs from this page were blocked. Open in a browser to continue."
            )
            return false
        }
        scriptDialogCountForPage += 1
        return true
    }

    func makeScriptAlert(frameHost: String, message: String) -> NSAlert {
        let alert = NSAlert()
        alert.messageText = LinkPreviewJavaScriptDialogPolicy.attributedTitle(
            frameHost: frameHost,
            pageHost: webView.url?.host ?? currentURL.host
        )
        alert.informativeText = LinkPreviewJavaScriptDialogPolicy.truncated(
            message,
            maxLength: LinkPreviewJavaScriptDialogPolicy.maxMessageLength
        )
        if scriptDialogCountForPage >= 2 {
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = String(
                localized: "preview.jsDialog.suppressCheckbox",
                defaultValue: "Block further dialogs from this page"
            )
        }
        return alert
    }

    private func presentScriptDialogWithTracking(
        _ alert: NSAlert,
        in window: NSWindow,
        completion: @escaping @MainActor (NSApplication.ModalResponse) -> Void
    ) {
        presentJavaScriptDialog(alert, in: window) { [weak self] response in
            if let self {
                self.lastScriptDialogDismissedAt = Date()
                if alert.showsSuppressionButton, alert.suppressionButton?.state == .on {
                    self.scriptDialogsSuppressedForPage = true
                }
            }
            completion(response)
        }
    }

    private func resetScriptDialogState() {
        scriptDialogsSuppressedForPage = false
        scriptDialogCountForPage = 0
        rapidScriptDialogBurstCount = 0
        lastScriptDialogDismissedAt = nil
    }

    func presentJavaScriptDialog(
        _ alert: NSAlert, in window: NSWindow,
        completion: @escaping @MainActor (NSApplication.ModalResponse) -> Void
    ) {
        guard !hasStopped, !scriptDialogsSuppressedForPage else { completion(.cancel); return }
        let id = UUID()
        scriptDialogs[id] = (alert, completion)
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let dialog = self?.scriptDialogs.removeValue(forKey: id) else { return }
            dialog.completion(response)
        }
    }
}

struct LinkPreviewWebView: NSViewRepresentable {
    let model: LinkPreviewWebModel
    func makeNSView(context: Context) -> WKWebView { model.start(); return model.webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
