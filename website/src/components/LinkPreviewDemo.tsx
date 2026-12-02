import { useEffect, useId, useRef, useState, type KeyboardEvent } from 'react';
import { ArrowUpRight, ChevronDown, ChevronLeft, ChevronRight, ChevronUp, Lock, Mail, MoreVertical, RotateCw, X } from 'lucide-react';
import chromeIcon from '../assets/browsers/chrome.png';
import safariIcon from '../assets/browsers/safari.png';
import diaIcon from '../assets/browsers/dia.png';
import arcIcon from '../assets/browsers/arc.png';
import firefoxIcon from '../assets/browsers/firefox.png';
import './link-preview-demo.css';

const TranslateGlyph = () => (
  <svg width="15" height="15" viewBox="0 0 24 24" fill="currentColor" aria-hidden="true">
    <path d="M24,7v2c0,.552-.448,1-1,1s-1-.448-1-1v-2c0-1.103-.897-2-2-2h-2.029l1.25,1.307c.383,.398,.371,1.031-.028,1.414-.194,.187-.443,.279-.693,.279-.262,0-.524-.103-.721-.307l-2.212-2.301c-.761-.761-.761-2.023,.013-2.798L17.779,.307c.383-.398,1.017-.41,1.414-.028,.398,.383,.411,1.016,.028,1.414l-1.257,1.307h2.036c2.206,0,4,1.794,4,4ZM6.221,16.307c-.383-.398-1.016-.409-1.414-.027-.398,.383-.411,1.016-.028,1.414l1.25,1.307h-2.029c-1.103,0-2-.897-2-2v-2c0-.553-.448-1-1-1s-1,.447-1,1v2c0,2.206,1.794,4,4,4h2.035l-1.256,1.307c-.383,.398-.371,1.031,.028,1.414,.194,.187,.443,.279,.693,.279,.262,0,.524-.103,.721-.307l2.199-2.288c.773-.774,.773-2.036,.013-2.798l-2.212-2.301Zm5.779-8.307c0,2.209-1.791,4-4,4H4c-2.209,0-4-1.791-4-4V4C0,1.791,1.791,0,4,0h4c2.209,0,4,1.791,4,4v4Zm-2.5-4.384c0-.34-.276-.616-.616-.616h-2.257v-.384c0-.34-.276-.616-.616-.616h-.021c-.34,0-.616,.276-.616,.616v.384H3.116c-.34,0-.616,.276-.616,.616v.021c0,.34,.276,.616,.616,.616H7.308c-.111,.963-.484,2.151-1.303,3.071-.276-.31-.507-.648-.692-1-.106-.202-.318-.325-.545-.325-.464,0-.769,.492-.553,.903,.225,.43,.501,.843,.83,1.22-.539,.328-1.189,.559-1.977,.635-.32,.031-.568,.293-.568,.614v.021c0,.365,.316,.648,.679,.614,1.146-.107,2.079-.485,2.832-1.022,.749,.533,1.671,.913,2.808,1.022,.364,.035,.68-.248,.68-.613v-.021c0-.316-.24-.583-.555-.613-.792-.075-1.442-.31-1.984-.639,.99-1.135,1.485-2.591,1.607-3.866h.316c.34,0,.616-.276,.616-.616v-.021Zm14.5,12.384v4c0,2.209-1.791,4-4,4h-4c-2.209,0-4-1.791-4-4v-4c0-2.209,1.791-4,4-4h4c2.209,0,4,1.791,4,4Zm-3.196,5.144l-1.363-5.948c-.107-.464-.403-.886-.842-1.07-.919-.385-1.855,.155-2.056,1.021l-1.413,5.993c-.104,.439,.23,.86,.681,.86h0c.324,0,.606-.223,.681-.539l.274-1.161h2.409l.265,1.157c.073,.318,.356,.543,.682,.543h.002c.449,0,.782-.418,.682-.856Zm-2.818-5.744c-.038,0-.071,.026-.079,.063l-.811,3.437h1.757l-.787-3.437c-.009-.037-.041-.063-.079-.063Z" />
  </svg>
);

const browsers = [
  { name: 'Google Chrome', icon: chromeIcon },
  { name: 'Safari', icon: safariIcon },
  { name: 'Dia', icon: diaIcon },
  { name: 'Arc', icon: arcIcon },
  { name: 'Firefox', icon: firefoxIcon },
];

export const LinkPreviewDemo = () => {
  const id = useId();
  const windowRef = useRef<HTMLDivElement>(null);
  const controlsRef = useRef<HTMLDivElement>(null);
  const compactRef = useRef<HTMLButtonElement>(null);
  const choicesRef = useRef<HTMLDivElement>(null);
  const stripRef = useRef<HTMLDivElement>(null);
  const pageRef = useRef<HTMLDivElement>(null);
  const reopenRef = useRef<HTMLButtonElement>(null);
  const restoreBrowserFocus = useRef(false);
  const [selected, setSelected] = useState(0);
  const [choicesOpen, setChoicesOpen] = useState(false);
  const [closed, setClosed] = useState(false);
  const [translated, setTranslated] = useState(false);
  const [reloading, setReloading] = useState(false);
  const reloadTimer = useRef<number | null>(null);
  const [message, setMessage] = useState('Google page screenshot · Interactive toolbar demo.');

  useEffect(() => () => {
    if (reloadTimer.current !== null) window.clearTimeout(reloadTimer.current);
  }, []);

  const triggerReload = () => {
    pageRef.current?.scrollTo({ top: 0, behavior: 'instant' });
    setReloading(false);
    window.requestAnimationFrame(() => setReloading(true));
    if (reloadTimer.current !== null) window.clearTimeout(reloadTimer.current);
    reloadTimer.current = window.setTimeout(() => setReloading(false), 620);
    setMessage('Reloaded preview with slim address-bar progress indicator.');
  };

  useEffect(() => {
    if (closed) reopenRef.current?.focus({ preventScroll: true });
    else if (restoreBrowserFocus.current) {
      restoreBrowserFocus.current = false;
      const browser = compactRef.current?.getClientRects().length
        ? compactRef.current
        : controlsRef.current?.querySelector<HTMLButtonElement>(`.link-preview-demo-wide [data-browser-index="${selected}"]`);
      browser?.focus({ preventScroll: true });
    }
  }, [closed, selected]);

  useEffect(() => {
    const windowElement = windowRef.current;
    if (!windowElement) return;
    const observer = new ResizeObserver(([entry]) => {
      if (entry.contentRect.width >= 560) setChoicesOpen(false);
    });
    observer.observe(windowElement);
    return () => observer.disconnect();
  }, [closed]);

  useEffect(() => {
    const list = choicesOpen ? choicesRef.current : stripRef.current;
    const choice = list?.querySelector<HTMLButtonElement>(`[data-browser-index="${selected}"]`);
    if (!list || !choice) return;
    if (choicesOpen) {
      list.scrollTop = Math.max(0, choice.offsetTop - (list.clientHeight - choice.offsetHeight) / 2);
    } else {
      list.scrollLeft = Math.max(0, choice.offsetLeft - (list.clientWidth - choice.offsetWidth) / 2);
    }
  }, [selected, choicesOpen]);

  const isCompact = () => Boolean(compactRef.current?.getClientRects().length);

  const moveBrowser = (delta: number) => {
    const next = (selected + delta + browsers.length) % browsers.length;
    setSelected(next);
    if (isCompact()) setChoicesOpen(true);
    const focusScope = isCompact()
      ? choicesRef.current?.contains(document.activeElement) ? choicesRef.current : null
      : controlsRef.current?.querySelector('.link-preview-demo-wide');
    focusScope?.querySelector<HTMLButtonElement>(`[data-browser-index="${next}"]`)?.focus({ preventScroll: true });
    setMessage(`${browsers[next].name} selected. Press Enter to try opening the page.`);
  };

  const openBrowser = (index: number) => {
    setSelected(index);
    setChoicesOpen(false);
    setMessage(`Demo: this page would open in ${browsers[index].name}. No app was launched.`);
    const browser = isCompact()
      ? compactRef.current
      : controlsRef.current?.querySelector<HTMLButtonElement>(`.link-preview-demo-wide [data-browser-index="${index}"]`);
    browser?.focus({ preventScroll: true });
  };

  const closePreview = () => {
    setChoicesOpen(false);
    setClosed(true);
    setMessage('Preview closed. Open it again to keep exploring.');
  };

  const handleKey = (event: KeyboardEvent<HTMLDivElement>) => {
    if (event.altKey || event.ctrlKey || event.metaKey || event.isPropagationStopped()) return;
    if (event.key === 'Escape') {
      event.preventDefault();
      closePreview();
      return;
    }
    const inBrowserControls = controlsRef.current?.contains(event.target as Node);
    if (!inBrowserControls) return;
    if (/^[1-5]$/.test(event.key)) {
      event.preventDefault();
      openBrowser(Number(event.key) - 1);
    } else if (['ArrowUp', 'ArrowLeft', 'ArrowDown', 'ArrowRight'].includes(event.key)) {
      event.preventDefault();
      moveBrowser(event.key === 'ArrowUp' || event.key === 'ArrowLeft' ? -1 : 1);
    } else if (event.key === 'Enter') {
      event.preventDefault();
      const focusedIndex = (event.target as HTMLElement).closest<HTMLButtonElement>('[data-browser-index]')?.dataset.browserIndex;
      openBrowser(focusedIndex === undefined ? selected : Number(focusedIndex));
    }
  };

  const browserButton = (index: number) => (
    <button
      key={index}
      type="button"
      className="link-preview-demo-choice"
      data-browser-index={index}
      aria-label={`Open sample page in ${browsers[index].name}, shortcut ${index + 1}`}
      aria-pressed={selected === index}
      title={`${browsers[index].name}${index === 0 ? ' · Recommended' : ''}`}
      onClick={() => openBrowser(index)}
      onFocus={() => setSelected(index)}
    >
      <span className="link-preview-demo-icon-wrap">
        <img src={browsers[index].icon} alt="" width={32} height={32} />
        <kbd aria-hidden="true">{index + 1}</kbd>
      </span>
    </button>
  );

  return (
    <div className="link-preview-demo">
      <div className="link-preview-demo-stage">
        {closed ? (
          <div className="link-preview-demo-closed">
            <span className="link-preview-demo-closed-mark"><Mail size={24} aria-hidden="true" /></span>
            <p>A quick look, then back to your day.</p>
            <button ref={reopenRef} type="button" onClick={() => { restoreBrowserFocus.current = true; setClosed(false); setMessage('Preview reopened. Choose a browser to continue.'); }}>Open preview <ArrowUpRight size={16} aria-hidden="true" /></button>
          </div>
        ) : (
          <div
            ref={windowRef}
            className="link-preview-demo-window"
            role="group"
            aria-label="Interactive link preview example"
            onKeyDown={handleKey}
            onPointerDownCapture={(event) => {
              if (!controlsRef.current?.contains(event.target as Node)) setChoicesOpen(false);
            }}
          >
            <div className="link-preview-demo-toolbar">
              <div className="link-preview-demo-source" title="Mail" aria-label="Link from Mail">
                <span><Mail size={18} aria-hidden="true" /></span>
              </div>
              <div className="link-preview-demo-address">
                <div className="link-preview-demo-nav">
                  <button type="button" disabled aria-label="Back, no previous page"><ChevronLeft size={15} aria-hidden="true" /></button>
                  <button type="button" className="link-preview-demo-wide-only" disabled aria-label="Forward, no next page"><ChevronRight size={15} aria-hidden="true" /></button>
                  <button type="button" className="link-preview-demo-wide-only" aria-label="Reload preview" title="Reload" onClick={triggerReload}><RotateCw size={14} aria-hidden="true" /></button>
                  <button type="button" className="link-preview-demo-narrow-only" aria-label="Page actions" title="Page Actions" onClick={triggerReload}><MoreVertical size={14} aria-hidden="true" /></button>
                </div>
                <span className="link-preview-demo-address-divider" aria-hidden="true" />
                <Lock className="link-preview-demo-lock" size={11} aria-hidden="true" />
                <span title="https://www.google.com/">https://www.google.com/</span>
                <button
                  type="button"
                  className={translated ? 'is-active' : undefined}
                  aria-label={translated ? 'Show Original' : 'Translate Page'}
                  aria-pressed={translated}
                  title={translated ? 'Show Original' : 'Translate Page'}
                  onClick={() => {
                    const next = !translated;
                    setTranslated(next);
                    setMessage(next ? 'On-device translation enabled in preview (demo toggle).' : 'Restored original page language.');
                  }}
                >
                  <TranslateGlyph />
                </button>
                <span className={`link-preview-demo-progress${reloading ? ' is-loading' : ''}`} aria-hidden="true" />
              </div>
              <div
                ref={controlsRef}
                className="link-preview-demo-browser-controls"
                role="group"
                aria-label="Choose a browser for the sample page"
                onBlur={(event) => { if (!event.currentTarget.contains(event.relatedTarget as Node | null)) setChoicesOpen(false); }}
              >
                <div className="link-preview-demo-wide">
                  {browserButton(0)}
                  <span className="link-preview-demo-divider" aria-hidden="true" />
                  <div ref={stripRef} className="link-preview-demo-strip">{browsers.slice(1).map((_, index) => browserButton(index + 1))}</div>
                </div>
                <div className="link-preview-demo-compact">
                  <button ref={compactRef} type="button" className="link-preview-demo-choice" data-browser-index={selected} title={browsers[selected].name} aria-label={`Open sample page in ${browsers[selected].name}, shortcut ${selected + 1}`} onClick={() => openBrowser(selected)}>
                    <span className="link-preview-demo-icon-wrap">
                      <img src={browsers[selected].icon} alt="" width={32} height={32} />
                      <kbd aria-hidden="true">{selected + 1}</kbd>
                    </span>
                  </button>
                  <div className="link-preview-demo-steppers">
                    <button type="button" aria-label="Previous browser" aria-expanded={choicesOpen} aria-controls={`${id}-choices`} onClick={() => moveBrowser(-1)}><ChevronUp size={12} aria-hidden="true" /></button>
                    <button type="button" aria-label="Next browser" aria-expanded={choicesOpen} aria-controls={`${id}-choices`} onClick={() => moveBrowser(1)}><ChevronDown size={12} aria-hidden="true" /></button>
                  </div>
                </div>
                {choicesOpen && <div ref={choicesRef} id={`${id}-choices`} className="link-preview-demo-candidates" role="group" aria-label="Browser candidates">{browsers.map((_, index) => browserButton(index))}</div>}
              </div>
              <button type="button" className="link-preview-demo-close" title="Close preview (Esc)" aria-label="Close sample preview, Escape" onClick={closePreview}><X size={16} aria-hidden="true" /></button>
            </div>
            <div ref={pageRef} className="link-preview-demo-page" tabIndex={0} aria-label="Google home page screenshot preview">
              <img className="link-preview-demo-page-image" src="/screenshots/1.15.0/google-home.jpg" alt="Actual Google home page screenshot" width={900} height={600} />
            </div>
          </div>
        )}
      </div>
      <p className="link-preview-demo-feedback" role="status" aria-live="polite" aria-atomic="true">{message}</p>
    </div>
  );
};
