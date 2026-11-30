import { PolicyLinks } from './PolicyPages';

export const Footer = ({ localized = false }: { localized?: boolean }) => (
  <footer className="site-footer page-width">
    <div className="footer-baseline">
      <a className="brand" href="/" aria-label="Prism home">
        <img src="/brand/titlebar-32.svg" alt="" width={32} height={32} />
        <span>Prism</span>
      </a>
      <p className="mono-label">A native browser router for macOS.</p>
      <PolicyLinks localized={localized} />
      <p className="mono-label">© 2026 Prism</p>
    </div>
  </footer>
);
