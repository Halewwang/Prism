export interface CheckoutChannel {
  id: 'default';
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
      id: 'default',
      label: 'Buy Prism Pro · $4.99',
      comingSoonLabel: 'Buy Prism Pro · Coming soon',
      note: 'One-time purchase · Up to 2 Macs · Instant activation code via email',
      url: DODO_CHECKOUT_URL,
    },
  ] satisfies CheckoutChannel[],
};
