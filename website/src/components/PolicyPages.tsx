import { release } from '../release';
import { pricing } from '../pricing';

import { pages, policyPage, zh } from '../policyRoutes';

const buyerTerms = 'https://dodopayments.com/legal/buyer-terms';
const buyerHelp = 'https://dodopayments.com/support/why-has-dodo-payments-charged-me';

export function PolicyLinks({ localized = false }: { localized?: boolean }) {
  const chinese = localized && zh;
  return (
    <nav className="policy-links" aria-label={chinese ? '条款与帮助' : 'Terms and help'}>
      {pages.map(({ path, en, zh: label }) => (
        <a key={path} href={chinese ? path + '?lang=zh' : path}
          aria-current={policyPage?.path === path ? 'page' : undefined}>
          {chinese ? label : en}
        </a>
      ))}
    </nav>
  );
}

export function PolicyPage() {
  if (!policyPage) return null;
  const title = zh ? policyPage.zh : policyPage.en;
  const support = zh ? '/support?lang=zh' : '/support';
  const termsLink = <a href={buyerTerms}>{zh ? 'Dodo 买家条款' : 'Dodo Buyer Terms'}</a>;
  const helpLink = <a href={buyerHelp}>{zh ? 'Dodo 买家支持' : 'Dodo buyer support'}</a>;
  const eagerSupport = <a href="mailto:halewwang@gmail.com">halewwang@gmail.com</a>;
  const issuesLink = <a href={release.issuesUrl}>{zh ? 'Prism GitHub 工单' : 'Prism GitHub issues'}</a>;
  return (
    <main id="main" tabIndex={-1} className="page-width policy-page">
      <div className="policy-heading">
        <a className="brand" href="/">
          <img src="/brand/titlebar-32.svg" alt="" width={32} height={32} /> Prism
        </a>
        <a href={policyPage.path + (zh ? '' : '?lang=zh')} lang={zh ? 'en' : 'zh-Hans'}>
          {zh ? 'English' : '简体中文'}
        </a>
      </div>
      <article>
        <h1>{title}</h1>
        <p className="mono-label">{zh ? '协议版本 · 2026 年 11 月 30 日' : 'Policy version · November 30, 2026'}</p>
        {policyPage.path === '/terms' && <>
          <p>{zh ? 'Prism 由 Eager 运营。关于本条款或 Prism 授权的问题，请私下联系 ' : 'Eager operates Prism. For questions about these terms or your Prism license, contact '}{eagerSupport}{zh ? '。' : '.'}</p>
          <p>{zh ? 'Eager 授予购买者在本条款约定的设备上安装和使用 Prism Pro 的非独占许可。购买价格对应软件使用权。Prism 中的第三方组件依各自的许可证授权。已有购买继续享有成交时列明的权益。' : 'Eager grants the purchaser a non-exclusive license to install and use Prism Pro on the devices covered by these terms. The purchase price covers use of the software. Third-party components are licensed under their respective terms. Existing purchases keep the entitlements offered at the time of sale.'}</p>
          <h2>{zh ? '试用与购买' : 'Trial and purchase'}</h2>
          <p>{zh
            ? `Prism Pro 可在应用内免费试用 ${pricing.trialDays} 天，无需绑定银行卡，也不会自动扣费。Pro 常规价格为 ${pricing.priceDisplay} 美元，一次付费，包含当前及未来所有 Prism Pro 功能。实际付款金额、优惠与适用税费以结账页为准。`
            : `Try Prism Pro in the app for ${pricing.trialDays} days without a payment card or automatic charge. The standard price is US${pricing.priceDisplay}, paid once for current and all future Prism Pro features. Checkout shows the final amount, any discount and applicable taxes.`}</p>
          <p>{zh ? 'Dodo Payments 是交易的名义商户，负责收款与账单。交易及退款遵循 ' : 'Dodo Payments is the merchant of record and handles payment and billing. Purchases and refunds are governed by '}{termsLink}{zh ? '及适用法律。法定消费者权利仍然适用。' : ' and applicable law. Statutory consumer rights continue to apply.'}</p>
          <h2>{zh ? '许可证与设备' : 'License and devices'}</h2>
          <p>{zh
            ? `每份许可证可同时激活最多 ${pricing.maxDevices} 台 Mac。请妥善保管激活码。首次激活和解绑需要联网。激活后，应用可在本机离线验证签名。可在 Prism 设置中解绑当前 Mac，释放一个设备名额。`
            : `Each license can be active on up to ${pricing.maxDevices} Macs at a time. Keep your activation code private. Activation and deactivation require a connection. After activation, Prism can verify the signed license offline. Deactivate the current Mac in Prism Settings to free a device slot.`}</p>
          <p>{zh ? '旧 Mac 损坏或无法访问时，请保留收据并查阅' : 'If your old Mac is broken or inaccessible, keep your receipt and see ' }<a href={support}>{zh ? '购买与退款帮助' : 'purchase and refund help'}</a>{zh ? '。' : '.'}</p>
        </>}
        {policyPage.path === '/privacy' && <>
          <p>{zh ? 'Prism 由 Eager 运营。' : 'Eager operates Prism.'}</p>
          <h2>{zh ? '本机数据与网页预览' : 'Local data and link previews'}</h2>
          <p>{zh
            ? 'Prism 将路由规则、路由历史和本机授权状态保存在 Mac 上。使用网页预览时，预览窗口会连接目标网站及网页加载的第三方服务。WebKit 可在本机保留网站 Cookie 与站点数据。目标网站及其服务可能接收 IP 地址和常规网页请求信息，并按各自的隐私规则处理。'
            : 'Prism stores routing rules, routing history and local license state on your Mac. When you preview a link, the preview connects to the destination and services loaded by the page. WebKit may store cookies and website data on your Mac. Those sites can receive your IP address and ordinary web request information under their own privacy policies.'}</p>
          <h2>{zh ? '购买与激活' : 'Purchases and activation'}</h2>
          <p>{zh
            ? 'Dodo Payments 处理结账、付款信息和收据。Prism 的授权服务在 Cloudflare 上运行，处理哈希化的设备标识、Mac 型号，以及 Dodo 客户、付款和许可证 ID，用于登记购买与试用、验证授权、管理设备名额和处理退款。授权服务使用请求 IP 地址进行限流。'
            : 'Dodo Payments handles checkout, payment information and receipts. Prism’s licensing service runs on Cloudflare. It processes a hashed device identifier, Mac model and Dodo customer, payment and license IDs to register purchases and trials, verify licenses, manage device slots and process refunds. The licensing service uses the request IP address to limit repeated requests.'}</p>
          <h2>{zh ? '网站与更新' : 'Website and updates'}</h2>
          <p>{zh
            ? '官网通过 Vercel 托管。访问官网时，托管服务会接收提供网页所需的网络请求信息，例如 IP 地址和请求路径。检查更新和下载时，应用会连接发布服务，包括 GitHub。通过 GitHub 提交工单时，工单内容可能公开。'
            : 'Vercel hosts this website and receives network request information needed to serve it, such as IP addresses and request paths. Update checks and downloads contact release services including GitHub. Issues filed on GitHub may be public.'}</p>
          <h2>{zh ? '数据保留与删除申请' : 'Retention and deletion requests'}</h2>
          <p>{zh
            ? '授权及相关记录按管理购买与激活、处理支持和争议、维护安全及履行法定义务所需的时间保留。你可以申请删除个人数据。依法或为处理尚未解决的交易与争议所需的记录可能继续保留。对于 Dodo 的结账数据，请联系 Dodo。'
            : 'License and related records are retained as needed to administer purchases and activation, resolve support requests and disputes, maintain security and meet legal obligations. You can request deletion of personal data. Records may be retained where required by law or needed to resolve outstanding transactions or disputes. Contact Dodo about checkout data it holds.'}</p>
          <p>{zh ? '如需行使隐私权利或申请删除 Prism 授权数据，请私下联系 Eager ' : 'To exercise your privacy rights or request deletion of Prism licensing data, contact Eager privately at '}{eagerSupport}{zh ? '。' : '.'}</p>
        </>}
        {policyPage.path === '/support' && <>
          <p>{zh ? '如需退款、换机或找回授权，可私下联系 Eager ' : 'For refund, device replacement or license recovery help, contact Eager privately at '}{eagerSupport}{zh ? '，并提供购买邮箱及收据或订单编号。' : ' with your purchase email and receipt or order reference.'}</p>
          <h2>{zh ? '付款、收据与退款' : 'Payments, receipts and refunds'}</h2>
          <p>{zh ? '如需收据、遇到重复扣款、未收到激活码或希望申请退款，请通过 ' : 'For receipts, duplicate charges, missing activation codes or refund requests, contact '}{helpLink}{zh ? '私下联系。请提供购买邮箱、订单编号和问题说明。' : ' privately with your purchase email, order reference and a description of the issue.'}</p>
          <p>{zh ? 'Dodo Payments 按 ' : 'Dodo Payments reviews refund requests under the '}{termsLink}{zh ? '及适用法律审核退款。法定消费者权利仍然适用。' : ' and applicable law. Statutory consumer rights continue to apply.'}</p>
          <p>{zh ? '全额退款后，该订单提供的 Pro 使用许可终止。请停止使用该订单授权的 Pro 功能。退款成功后，授权服务会撤销对应激活码，阻止再次激活。已离线的 Mac 可能继续显示先前的激活状态。' : 'A full refund ends the Pro license for that purchase. Please stop using Pro features under the refunded license. The licensing service revokes the activation code after a successful refund, preventing new activations. A Mac that is offline may still display its prior activation status.'}</p>
          <h2>{zh ? '激活与更换 Mac' : 'Activation and replacing a Mac'}</h2>
          <p>{zh
            ? '在 Prism → 设置 → Prism Pro 输入购买后收到的激活码。更换 Mac 前，可在旧 Mac 的同一页面解绑当前设备。旧 Mac 损坏或无法访问时，请凭收据联系上述 Eager 邮箱，说明你需要授权设备名额方面的帮助。'
            : 'Enter the activation code from your purchase in Prism → Settings → Prism Pro. Before replacing a Mac, deactivate it from the same settings pane. If the old Mac is broken or inaccessible, email Eager at the address above with your receipt and explain that you need help with a Prism license device slot.'}</p>
          <h2>{zh ? '产品问题' : 'Product issues'}</h2>
          <p>{zh ? '功能问题可通过 ' : 'Report app issues through '}{issuesLink}{zh ? '反馈。请仅提供应用版本、macOS 版本和去除敏感信息的复现步骤。请勿公开购买邮箱、收据、付款信息、激活码、设备标识或其他个人数据。' : '. Share your Prism version, macOS version and reproduction steps with sensitive details removed. Keep purchase emails, receipts, payment details, activation codes, device identifiers and other personal data out of public issues.'}</p>
        </>}
      </article>
    </main>
  );
}

if (policyPage) {
  document.documentElement.lang = zh ? 'zh-Hans' : 'en';
  document.title = (zh ? policyPage.zh : policyPage.en) + ' | Prism';
}
