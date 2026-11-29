import AppKit
import PrismCore
import SwiftUI

struct LicenseActivationSheet: View {
    @Environment(\.dismiss) private var dismiss

    let licenseManager: any LicenseManaging
    var onUnlocked: (@MainActor () -> Void)? = nil

    @State private var codeInput = ""
    @State private var showDeactivateConfirmation = false

    private var isPaidPro: Bool {
        licenseManager.state.isPaidPro
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            header

            if case let .pro(maskedCode, activatedAt, activeDevices, maxDevices) = licenseManager.state {
                activeProDetails(
                    maskedCode: maskedCode,
                    activatedAt: activatedAt,
                    activeDevices: activeDevices,
                    maxDevices: maxDevices
                )
            } else {
                unlockContent
            }

            if let error = licenseManager.lastError {
                errorBanner(error.localizedMessage)
            }

            footerActions
        }
        .padding(24)
        .frame(width: 460)
        .background(SettingsPalette.elevated)
        .onAppear {
            licenseManager.clearError()
            licenseManager.refreshExpirationIfNeeded()
        }
        .onChange(of: codeInput) { _, _ in
            if licenseManager.lastError != nil {
                licenseManager.clearError()
            }
        }
        .alert("license.deactivate.confirmTitle", isPresented: $showDeactivateConfirmation) {
            Button("Cancel", role: .cancel) {}
                .keyboardShortcut(.cancelAction)
            Button("license.deactivate.confirmAction", role: .destructive) {
                Task {
                    if await licenseManager.deactivateCurrentMac() {
                        dismiss()
                    }
                }
            }
            .accessibilityIdentifier("license.sheet.confirmDeactivate")
        } message: {
            Text("license.deactivate.confirmMessage")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("license.sheet")
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(SettingsPalette.window)
                    .frame(width: 40, height: 40)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(SettingsPalette.border, lineWidth: 1)
                    .frame(width: 40, height: 40)
                Image(systemName: isPaidPro ? "checkmark.seal.fill" : "sparkles")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(SettingsPalette.primary)
            }
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(LocalizedStringKey(isPaidPro ? "license.sheet.manageTitle" : "license.sheet.title"))
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(SettingsPalette.primary)
                Text(LocalizedStringKey(isPaidPro ? "license.sheet.manageSubtitle" : "license.sheet.subtitle"))
                    .font(.system(size: 12.5))
                    .foregroundStyle(SettingsPalette.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private var unlockContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                benefitRow(symbol: "macwindow", textKey: "license.benefit.linkPreview")
                benefitRow(symbol: "laptopcomputer.and.iphone", textKey: "license.benefit.twoMacs")
                benefitRow(symbol: "wifi.slash", textKey: "license.benefit.offline")
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsPalette.group, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(SettingsPalette.borderSubtle, lineWidth: 1)
            }

            trialStatusBlock

            VStack(alignment: .leading, spacing: 6) {
                Text("license.input.label")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(SettingsPalette.secondary)

                WorkspaceInputField(
                    placeholder: "PRISM-XXXX-XXXX-XXXX-XXXX",
                    text: $codeInput
                )
                .font(.system(size: 13, design: .monospaced))
                .onSubmit {
                    submitActivation()
                }
                .accessibilityIdentifier("license.sheet.codeInput")
            }
        }
    }

    @ViewBuilder
    private var trialStatusBlock: some View {
        switch licenseManager.state {
        case .free:
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("license.trial.bannerTitle")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(SettingsPalette.primary)
                    Text("license.trial.bannerDetail")
                        .font(.system(size: 11.5))
                        .foregroundStyle(SettingsPalette.tertiary)
                }
                Spacer(minLength: 8)
                Button {
                    Task {
                        if await licenseManager.startSevenDayTrial() {
                            onUnlocked?()
                            dismiss()
                        }
                    }
                } label: {
                    Text("license.action.startTrial")
                }
                .buttonStyle(WorkspaceButtonStyle(kind: .secondary, height: 31, horizontalPadding: 12, fontSize: 12))
                .disabled(licenseManager.isBusy)
                .accessibilityIdentifier("license.sheet.startTrial")
            }
            .padding(12)
            .background(SettingsPalette.window, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(SettingsPalette.border, lineWidth: 1)
            }

        case let .trial(_, remainingDays):
            HStack(spacing: 8) {
                Image(systemName: "clock")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsPalette.secondary)
                Text(
                    String(
                        format: String(
                            localized: "license.trial.activeStatus",
                            defaultValue: "7-day free trial active · %lld days remaining"
                        ),
                        Int64(remainingDays)
                    )
                )
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(SettingsPalette.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsPalette.window, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(SettingsPalette.border, lineWidth: 1)
            }

        case .trialExpired:
            HStack(spacing: 8) {
                Image(systemName: "hourglass.bottomhalf.filled")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsPalette.tertiary)
                Text("license.trial.expiredNotice")
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsPalette.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SettingsPalette.window, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(SettingsPalette.border, lineWidth: 1)
            }

        case .pro:
            EmptyView()
        }
    }

    private func activeProDetails(
        maskedCode: String,
        activatedAt: Date,
        activeDevices: Int,
        maxDevices: Int
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            detailRow(
                label: "license.detail.status",
                value: String(localized: "license.status.proActive", defaultValue: "Prism Pro (Lifetime)")
            )
            SettingsSeparator(color: SettingsPalette.borderSubtle)
            detailRow(label: "license.detail.code", value: maskedCode, monospaced: true)
            SettingsSeparator(color: SettingsPalette.borderSubtle)
            detailRow(
                label: "license.detail.devices",
                value: String(
                    format: String(
                        localized: "license.detail.devicesFormat",
                        defaultValue: "%lld / %lld Macs"
                    ),
                    Int64(activeDevices),
                    Int64(maxDevices)
                )
            )
            SettingsSeparator(color: SettingsPalette.borderSubtle)
            detailRow(
                label: "license.detail.activatedAt",
                value: activatedAt.formatted(date: .abbreviated, time: .omitted)
            )
        }
        .padding(14)
        .background(SettingsPalette.group, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(SettingsPalette.borderSubtle, lineWidth: 1)
        }
    }

    private func detailRow(label: String, value: String, monospaced: Bool = false) -> some View {
        HStack {
            Text(LocalizedStringKey(label))
                .font(.system(size: 12.5))
                .foregroundStyle(SettingsPalette.tertiary)
            Spacer(minLength: 8)
            Text(value)
                .font(monospaced ? .system(size: 12.5, weight: .medium, design: .monospaced) : .system(size: 12.5, weight: .medium))
                .foregroundStyle(SettingsPalette.primary)
        }
    }

    private func benefitRow(symbol: String, textKey: String) -> some View {
        HStack(alignment: .center, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12))
                .foregroundStyle(SettingsPalette.secondary)
                .frame(width: 16)
                .accessibilityHidden(true)
            Text(LocalizedStringKey(textKey))
                .font(.system(size: 12.5))
                .foregroundStyle(SettingsPalette.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 12.5))
                .foregroundStyle(SettingsPalette.danger)
                .padding(.top, 1)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(SettingsPalette.danger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SettingsPalette.danger.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .accessibilityIdentifier("license.sheet.error")
    }

    private var footerActions: some View {
        HStack(spacing: 10) {
            if isPaidPro {
                if licenseManager.canDeactivateCurrentMac {
                    Button {
                        showDeactivateConfirmation = true
                    } label: {
                        Text("license.action.deactivateMac")
                            .foregroundStyle(SettingsPalette.danger)
                    }
                    .buttonStyle(WorkspaceButtonStyle(kind: .secondary, height: 34, horizontalPadding: 12, fontSize: 12.5))
                    .disabled(licenseManager.isBusy)
                    .accessibilityIdentifier("license.sheet.deactivate")
                }
                Spacer(minLength: 8)
                Button("Done") { dismiss() }
                    .buttonStyle(WorkspaceButtonStyle(kind: .primary, height: 34, horizontalPadding: 16, fontSize: 12.5))
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("license.sheet.done")
            } else {
                Button {
                    NSWorkspace.shared.open(licenseManager.purchaseURL)
                } label: {
                    HStack(spacing: 4) {
                        Text("license.action.buy")
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 11))
                    }
                }
                .buttonStyle(WorkspaceButtonStyle(kind: .quiet, height: 34, horizontalPadding: 4, fontSize: 12.5))
                .accessibilityIdentifier("license.sheet.buy")

                Spacer(minLength: 8)

                Button("Cancel") { dismiss() }
                    .buttonStyle(WorkspaceButtonStyle(kind: .secondary, height: 34, horizontalPadding: 14, fontSize: 12.5))
                    .keyboardShortcut(.cancelAction)
                    .disabled(licenseManager.isBusy)

                Button {
                    submitActivation()
                } label: {
                    if licenseManager.isBusy {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 44)
                    } else {
                        Text("license.action.activate")
                    }
                }
                .buttonStyle(WorkspaceButtonStyle(kind: .primary, height: 34, horizontalPadding: 16, fontSize: 12.5))
                .disabled(licenseManager.isBusy || codeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("license.sheet.activate")
            }
        }
    }

    private func submitActivation() {
        guard !licenseManager.isBusy else { return }
        let code = codeInput
        Task {
            if await licenseManager.activate(code: code) {
                onUnlocked?()
                dismiss()
            }
        }
    }
}
