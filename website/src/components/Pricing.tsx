import { useEffect, useState } from 'react';
import { motion, useReducedMotion } from 'framer-motion';
import { ArrowDownToLine, ArrowUpRight, Check, Copy } from 'lucide-react';
import { isPromoActive, pricing } from '../pricing';
import { PolicyLinks } from './PolicyPages';
import { release } from '../release';

const freeFeatures = [
  'URL & confirmed source-app routing rules',
  'Fast keyboard Browser Selector window',
  'Local-only History with sensitive parameter stripping',
  'Rule JSON backup & import, browser ordering & aliases',
];

const proFeatures = [
  'Link Preview window mode (glance before opening a tab)',
  'On-device page translation in Link Preview (manual or automatic)',
  'Remembered preview size & window placement across restarts',
  'One-time purchase for up to 2 Macs with deactivation on the current Mac',
  '7-day free trial inside the app · Offline license verification after activation',
];

export const Pricing = () => {
  const reduceMotion = useReducedMotion();
  const [copiedCode, setCopiedCode] = useState(false);
  const promoActive = isPromoActive();

  useEffect(() => {
    if (!copiedCode) return;
    const timer = window.setTimeout(() => setCopiedCode(false), 2000);
    return () => window.clearTimeout(timer);
  }, [copiedCode]);

  const handleCopyCode = async () => {
    try {
      await navigator.clipboard.writeText(pricing.promo.code);
      setCopiedCode(true);
    } catch {
      const textarea = document.createElement('textarea');
      textarea.value = pricing.promo.code;
      textarea.style.position = 'fixed';
      textarea.style.opacity = '0';
      document.body.appendChild(textarea);
      textarea.select();
      try {
        document.execCommand('copy');
        setCopiedCode(true);
      } finally {
        document.body.removeChild(textarea);
      }
    }
  };

  return (
    <section id="pricing" className="pricing-section" aria-labelledby="pricing-title">
      <motion.div
        className="page-width pricing-inner"
        initial={reduceMotion ? false : { opacity: 0, y: 24 }}
        whileInView={{ opacity: 1, y: 0 }}
        viewport={{ once: true, amount: 0.2 }}
      >
        <div className="pricing-header">
          <div>
            <p className="mono-label pricing-eyebrow">02.5 / Free &amp; Prism Pro</p>
            <h2 id="pricing-title">Core routing stays free.<br />Unlock Link Preview with Pro.</h2>
          </div>
          <p className="pricing-summary">
            Try Link Preview free for {pricing.trialDays} days inside Prism—no card or account required.
            Activate once for lifetime access on up to {pricing.maxDevices} Macs, with full offline verification.
          </p>
        </div>

        <div className="pricing-grid">
          <article className="pricing-card">
            <div className="pricing-card-head">
              <p className="mono-label">Free Edition</p>
              <h3>Prism Free</h3>
              <p className="pricing-tagline">Everything you need for automatic browser routing.</p>
            </div>
            <ul className="pricing-list">
              {freeFeatures.map((item) => (
                <li key={item}>
                  <Check size={15} aria-hidden="true" />
                  <span>{item}</span>
                </li>
              ))}
            </ul>
            <div className="pricing-card-foot">
              <a className="pricing-btn pricing-btn-secondary" href={release.downloadUrl}>
                Download Prism <ArrowDownToLine size={16} aria-hidden="true" />
              </a>
            </div>
          </article>

          <article className="pricing-card pricing-card-pro">
            <div className="pricing-card-head">
              <p className="mono-label pricing-pro-badge">Lifetime · {pricing.maxDevices} Macs</p>
              <h3>Prism Pro</h3>
              <p className="pricing-tagline">
                Unlock Link Preview window mode and future Pro features with an activation code.
              </p>
            </div>
            <ul className="pricing-list">
              {proFeatures.map((item) => (
                <li key={item}>
                  <Check size={15} aria-hidden="true" />
                  <span>{item}</span>
                </li>
              ))}
            </ul>
            <div className="pricing-card-foot">
              {promoActive ? (
                <div className="pricing-promo-row">
                  <div className="pricing-promo-text">
                    <span className="pricing-promo-price">{pricing.promo.salePriceDisplay}</span>
                    <s className="pricing-promo-original">{pricing.promo.originalPriceDisplay}</s>
                    <span className="pricing-promo-deadline">
                      before {pricing.promo.expiresLabel} · enter code at checkout
                    </span>
                  </div>
                  <button
                    type="button"
                    className="pricing-promo-code"
                    onClick={handleCopyCode}
                    aria-label={`Copy discount code ${pricing.promo.code}`}
                  >
                    <span>{pricing.promo.code}</span>
                    {copiedCode ? <Check size={13} aria-hidden="true" /> : <Copy size={13} aria-hidden="true" />}
                  </button>
                </div>
              ) : null}
              <div className="pricing-channels">
                {pricing.channels.map((channel) =>
                  channel.url ? (
                    <a
                      key={channel.id}
                      className="pricing-btn pricing-btn-primary"
                      href={channel.url}
                      target="_blank"
                      rel="noreferrer"
                    >
                      <span>
                        {promoActive
                          ? `Buy Prism Pro · ${pricing.promo.salePriceDisplay} with code ${pricing.promo.code}`
                          : channel.label}
                      </span>
                      <ArrowUpRight size={16} aria-hidden="true" />
                    </a>
                  ) : (
                    <button
                      key={channel.id}
                      type="button"
                      className="pricing-btn pricing-btn-primary"
                      disabled
                      aria-disabled="true"
                    >
                      <span>{channel.comingSoonLabel}</span>
                    </button>
                  )
                )}
              </div>
              <PolicyLinks />
              <p className="pricing-footnote">
                Already have an activation code? Open Prism → Settings → Prism Pro to activate.
              </p>
            </div>
          </article>
        </div>
      </motion.div>
    </section>
  );
};
