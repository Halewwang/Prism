export const pages = [
  { path: '/terms', en: 'Software license terms', zh: '软件许可条款' },
  { path: '/privacy', en: 'Privacy', zh: '隐私说明' },
  { path: '/support', en: 'Purchase & refund help', zh: '购买与退款帮助' },
] as const;

export const policyPage = pages.find(({ path }) => path === window.location.pathname.replace(/(?:\.html|\/)$/, ''));
export const zh = new URLSearchParams(window.location.search).get('lang') === 'zh';
