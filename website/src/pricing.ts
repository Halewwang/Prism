export interface CheckoutChannel {
  id: 'default';
  label: string;
  comingSoonLabel: string;
  note: string;
  url: string | null;
}

export interface PromoOffer {
  enabled: boolean;
  code: string;
  salePriceDisplay: string;
  originalPriceDisplay: string;
  expiresAt: string;
  expiresLabel: string;
}

const DODO_CHECKOUT_URL = 'https://checkout.dodopayments.com/buy/pdt_0Nt2X22WlSSo5jMw3HblW?quantity=1';

export const pricing = {
  enabled: true,
  priceDisplay: '$4.99',
  trialDays: 7,
  maxDevices: 2,
  promo: {
    enabled: true,
    code: 'PRISM099',
    salePriceDisplay: '$0.99',
    originalPriceDisplay: '$4.99',
    expiresAt: '2026-12-30T23:59:59Z',
    expiresLabel: 'Dec 30',
  } satisfies PromoOffer,
  channels: [
    {
      id: 'default',
      label: 'Buy Prism Pro · $4.99',
      comingSoonLabel: 'Buy Prism Pro · Coming soon',
      note: 'One-time purchase · Up to 2 Macs · Instant activation code via email',
      url: DODO_CHECKOUT_URL,
    },
  ] satisfies CheckoutChannel[],
};

export const isPromoActive = (now: number = Date.now()): boolean => {
  if (!pricing.enabled || !pricing.promo.enabled) {
    return false;
  }
  const expiresMs = Date.parse(pricing.promo.expiresAt);
  return Number.isFinite(expiresMs) && now <= expiresMs;
};
