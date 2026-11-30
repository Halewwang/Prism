import { useEffect, useState } from 'react';
import { ArrowRight, Check, Copy } from 'lucide-react';
import { isPromoActive, pricing } from '../pricing';

export const PromoBanner = () => {
  const [copied, setCopied] = useState(false);

  useEffect(() => {
    if (!copied) return;
    const timer = window.setTimeout(() => setCopied(false), 2000);
    return () => window.clearTimeout(timer);
  }, [copied]);

  if (!isPromoActive()) {
    return null;
  }

  const { promo } = pricing;

  const handleCopy = async () => {
    try {
      await navigator.clipboard.writeText(promo.code);
      setCopied(true);
    } catch {
      // Fallback for non-secure or restricted clipboard environments
      const textarea = document.createElement('textarea');
      textarea.value = promo.code;
      textarea.style.position = 'fixed';
      textarea.style.opacity = '0';
      document.body.appendChild(textarea);
      textarea.select();
      try {
        document.execCommand('copy');
        setCopied(true);
      } finally {
        document.body.removeChild(textarea);
      }
    }
  };

  return (
    <aside className="promo-banner" aria-label="Limited-time launch offer">
      <div className="page-width promo-banner-inner">
        <span className="mono-label promo-pill">Limited Offer</span>
        <p className="promo-copy">
          Prism Pro for <strong>{promo.salePriceDisplay}</strong>{' '}
          <s className="promo-strike">{promo.originalPriceDisplay}</s> before {promo.expiresLabel} — use code
        </p>
        <button
          type="button"
          className="promo-code-btn"
          onClick={handleCopy}
          aria-label={`Copy discount code ${promo.code}`}
        >
          <span className="promo-code-value">{promo.code}</span>
          {copied ? (
            <span className="promo-code-state">
              <Check size={13} aria-hidden="true" /> Copied
            </span>
          ) : (
            <span className="promo-code-state">
              <Copy size={13} aria-hidden="true" /> Copy
            </span>
          )}
        </button>
        <a className="promo-cta" href="#pricing">
          Claim offer <ArrowRight size={14} aria-hidden="true" />
        </a>
      </div>
    </aside>
  );
};
