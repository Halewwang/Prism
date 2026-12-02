import { useEffect, useRef, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { ArrowDownToLine, Check, Copy, Terminal } from 'lucide-react';
import { release } from '../release';

export const PublicTest = () => {
  const reduceMotion = useReducedMotion();
  const guideRef = useRef<HTMLDetailsElement>(null);
  const [copiedBrew, setCopiedBrew] = useState(false);

  useEffect(() => {
    if (!copiedBrew) return;
    const timer = window.setTimeout(() => setCopiedBrew(false), 2000);
    return () => window.clearTimeout(timer);
  }, [copiedBrew]);

  const handleCopyBrew = async () => {
    try {
      await navigator.clipboard.writeText(release.homebrewCommand);
      setCopiedBrew(true);
    } catch {
      const textarea = document.createElement('textarea');
      textarea.value = release.homebrewCommand;
      textarea.style.position = 'fixed';
      textarea.style.opacity = '0';
      document.body.appendChild(textarea);
      textarea.select();
      try {
        document.execCommand('copy');
        setCopiedBrew(true);
      } finally {
        document.body.removeChild(textarea);
      }
    }
  };

  return (
    <>
      <section id="download" className="closing-download" aria-labelledby="download-title">
        <motion.div className="page-width closing-inner" initial={reduceMotion ? false : { opacity: 0, y: 24 }} whileInView={{ opacity: 1, y: 0 }} viewport={{ once: true, amount: 0.25 }}>
          <p className="mono-label">03 / Try Prism on macOS</p>
          <div className="closing-row">
            <h2 id="download-title">Choose where<br />your links open.</h2>
            <div className="closing-actions">
              <a className="download-button download-button-dark" href={release.downloadUrl}>
                Download public test <ArrowDownToLine size={18} aria-hidden="true" />
              </a>
              <p className="mono-label">{release.minimumSystem} / Universal installer</p>
            </div>
          </div>
        </motion.div>
      </section>
      <section id="public-test" className="installation page-width" aria-labelledby="installation-title">
        <div className="installation-label">
          <h2 id="installation-title" className="mono-label">Before you install</h2>
          <p>v{release.version} · Build {release.build}</p>
        </div>
        <div className="installation-content">
          <p>This public test uses ad hoc signing, without Developer ID signing or Apple notarization. Install with Homebrew below to skip the first-open Gatekeeper prompt, or verify the DMG checksum before installing. Chrome and Edge profile targets are experimental; the Intel build has not been tested on a physical Intel Mac.</p>
          <div className="homebrew-install-box">
            <div className="homebrew-install-head">
              <span className="mono-label">
                <Terminal size={13} aria-hidden="true" /> Install via Homebrew (Recommended)
              </span>
              <a href={release.homebrewTapUrl} target="_blank" rel="noreferrer">View tap ↗</a>
            </div>
            <div className="homebrew-command-row">
              <code>{release.homebrewCommand}</code>
              <button
                type="button"
                className="homebrew-copy-btn"
                onClick={handleCopyBrew}
                aria-label="Copy Homebrew install command"
              >
                {copiedBrew ? <Check size={14} aria-hidden="true" /> : <Copy size={14} aria-hidden="true" />}
                <span>{copiedBrew ? 'Copied' : 'Copy'}</span>
              </button>
            </div>
          </div>
          <div className="support-links">
            <a href="#installation-guide" onClick={() => guideRef.current?.setAttribute('open', '')}>Installation guide ↗</a>
            <a href={release.notesUrl}>Release notes ↗</a>
            <a href={release.issuesUrl}>Report an issue ↗</a>
          </div>
          <details id="installation-guide" ref={guideRef} className="installation-guide">
            <summary>Installation guide &amp; test limits</summary>
            <div className="installation-instructions">
              <p>v{release.version}, build {release.build} requires {release.minimumSystem}. The Universal download includes Apple Silicon and Intel binaries.</p>
              <ol>
                <li><strong>Fastest via Homebrew:</strong> Run <code>{release.homebrewCommand}</code> in Terminal. To update later, run <code>brew upgrade --cask --no-quarantine halewwang/tap/prism</code>.</li>
                <li><strong>Manual DMG:</strong> Download the DMG and <a href={release.checksumsUrl}>SHA256SUMS.txt</a>. In the download folder, run <code>shasum -a 256 -c SHA256SUMS.txt</code> to check file integrity, then quit Prism, open the DMG, and drag Prism into Applications.</li>
                <li><strong>First-open approval (manual DMG):</strong> If macOS blocks this trusted download because it cannot verify the developer, go to System Settings → Privacy &amp; Security → Open Anyway, then confirm Open (or run <code>xattr -dr com.apple.quarantine /Applications/Prism.app</code>). Follow <a href="https://support.apple.com/en-us/102445">Apple’s first-open guidance</a>. Do not use this step for a malware or damaged-app warning.</li>
              </ol>
              <h3>New in v{release.version}</h3>
              <ul>
                <li><strong>On-device Link Preview translation:</strong> Translate pages inside Link Preview manually from the address bar or automatically based on your preferred target language in Settings, powered by Apple’s Translation framework.</li>
                <li><strong>Refined 1:1 toolbar &amp; Browser Picker UI:</strong> Source app and close buttons are now crisp 1:1 icon-only squares with hover feedback; browser icons are larger with bottom-right shortcut keycaps; Back, Forward, and Reload sit together before a vertical divider with a compact leading vertical menu on narrow windows and a slim 2pt address-bar loading bar.</li>
                <li><strong>Square 1:1 Browser Picker cards:</strong> Scrolling (4+ browsers) and recovery states now preserve 1:1 card proportions by adapting panel height instead of squashing cards.</li>
              </ul>
              <h3>Updating this public test</h3>
              <p>After the repository rename, native v1.14.10 and earlier need one manual installation of the current version. From v1.14.11 onward, Prism can download and verify future updates in the app, then ask you to confirm installation. In this version, start a check in Settings or the menu bar menu. The option to allow an unnotarized public-test update is off by default and applies only to that installation. Prism restores the previous version if the new app fails to launch. macOS may still block an unnotarized app, and manual installation may be needed.</p>
              <h3>What still needs real-world testing</h3>
              <ul>
                <li>Link preview uses the macOS WebKit engine and its own sign-in session; it does not inherit logins from external browsers. Compatibility varies by website and macOS version; open a page in your browser if its sign-in or features are unsupported.</li>
                <li>Source-app routing only runs for a confirmed sender. Real-app coverage is still incomplete; not every app or link can be identified.</li>
                <li>Stable Chrome and Edge profile targets are experimental. Cold and already-running launches, account context, and profile removal still need real-browser validation.</li>
                <li>The Intel binary is included, but this release has not been verified on a physical Intel Mac. Supported macOS versions have not all been tested.</li>
              </ul>
            </div>
          </details>
        </div>
      </section>
    </>
  );
};
