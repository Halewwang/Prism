# Prism License Server

Cloudflare Workers + D1 minimal license & 7-day trial server for Prism Pro.

- **Cost**: Runs comfortably inside Cloudflare Workers + D1 free tier ($0/month).
- **Privacy**: Only receives an irreversible SHA-256 device hash and optional Mac name on activation/deactivation. Daily usage in Prism is 100% offline via Ed25519 signed tickets.
- **Channel agnostic**: Generate short activation codes (`PRISM-XXXX-XXXX-XXXX-XXXX`) and distribute them through any domestic (爱发电 / 面包多 / 发卡网) or overseas (Creem / Polar / Paddle) channel.

## Quick Start

1. **Generate Ed25519 keypair** (do NOT commit the private key):

```bash
npm run keys:generate
```

Paste the public key into `native/PrismNative/Licensing/PrismLicenseTrust.swift`.

2. **Create D1 database & run migrations**:

```bash
npm install
npx wrangler d1 create prism-licenses
# Update database_id in wrangler.toml
npm run db:migrate:remote
```

3. **Configure Worker secrets**:

```bash
npx wrangler secret put LICENSE_SIGNING_PRIVATE_KEY_BASE64
npx wrangler secret put ADMIN_TOKEN
```

4. **Deploy** (recommended: attach a custom domain such as `license.yourdomain.com` for reliable access in China and overseas):

```bash
npm run deploy
```

5. **Generate or revoke activation codes**:

```bash
# Batch generate 100 codes (2 Macs each) into a text file for card/shop upload
PRISM_LICENSE_API_URL=https://license.yourdomain.com \
PRISM_LICENSE_ADMIN_TOKEN=your-secret-token \
npm run licenses:generate -- --count 100 --channel afdian --max-devices 2 --format txt --out codes.txt

# Revoke a refunded code
PRISM_LICENSE_API_URL=https://license.yourdomain.com \
PRISM_LICENSE_ADMIN_TOKEN=your-secret-token \
npm run licenses:revoke -- --code PRISM-XXXX-XXXX-XXXX-XXXX
```

## Run Tests

```bash
npm test
```
