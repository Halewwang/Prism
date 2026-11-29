export interface CheckoutChannel {
  id: 'china' | 'international';
  label: string;
  comingSoonLabel: string;
  note: string;
  /** Replace null with your live checkout URL (e.g. 爱发电 / 面包多 / Creem / Polar). */
  url: string | null;
}

export const pricing = {
  /** Keep false until custom domains and live checkout URLs are configured. */
  enabled: false,
  trialDays: 7,
  maxDevices: 2,
  channels: [
    {
      id: 'china',
      label: '微信 / 支付宝购买',
      comingSoonLabel: '微信 / 支付宝购买 · 即将开放',
      note: '国内渠道 · 支付后立即获得激活码',
      url: null,
    },
    {
      id: 'international',
      label: 'Buy with Card / Apple Pay',
      comingSoonLabel: 'Buy with Card / Apple Pay · Coming soon',
      note: 'Global checkout · Instant activation code',
      url: null,
    },
  ] satisfies CheckoutChannel[],
};
