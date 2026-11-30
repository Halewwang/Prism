export interface CheckoutChannel {
  id: 'china' | 'international';
  label: string;
  comingSoonLabel: string;
  note: string;
  url: string | null;
}

const DODO_CHECKOUT_URL = 'https://checkout.dodopayments.com/buy/pdt_0Nt2X22WlSSo5jMw3HblW?quantity=1';

export const pricing = {
  enabled: true,
  priceDisplay: '$4.99',
  trialDays: 7,
  maxDevices: 2,
  channels: [
    {
      id: 'china',
      label: '微信 / 支付宝购买（$4.99 买断）',
      comingSoonLabel: '微信 / 支付宝购买 · 即将开放',
      note: '支持微信支付、支付宝自动折算人民币 · 付款后立即发放激活码',
      url: DODO_CHECKOUT_URL,
    },
    {
      id: 'international',
      label: 'Buy Prism Pro · $4.99 (Card / Apple Pay)',
      comingSoonLabel: 'Buy with Card / Apple Pay · Coming soon',
      note: 'One-time purchase · Up to 2 Macs · Instant activation code via email',
      url: DODO_CHECKOUT_URL,
    },
  ] satisfies CheckoutChannel[],
};
