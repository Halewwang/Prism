# Prism 1.15.13（构建 28）公开测试版

将 Prism Pro 授权客户端切换至独立域名 `api.prismlink.cc`、在应用内展示中英文购买与隐私政策入口，并新增 Homebrew Cask 安装通道。支持 macOS 15+，提供适用于 Apple Silicon 和 Intel 的 Universal 安装包。

## 本版更新

- **独立域名与授权链路切换**：
  - Prism Pro 试用、激活与设备解绑接口切换至 `https://api.prismlink.cc`，购买入口指向 `https://prismlink.cc/#pricing`，提升各地区访问稳定性。
- **应用内合规与支持入口**：
  - 在「关于 Prism」与「Prism Pro 与许可证」弹窗中直接展示「软件许可条款」「隐私政策」「退款与购买帮助」链接，并随应用语言自动打开中文或英文页面。
  - 优化激活码输入框提示与错误引导文案，更贴合 Dodo Payments 购买邮件中的完整激活码格式。
- **新增 Homebrew 安装方式**：
  - 可通过 `brew install --cask --no-quarantine halewwang/tap/prism` 一键安装并跳过首次隔离弹窗。

## 更新与安装

- **Homebrew 安装（推荐）**：
  ```bash
  brew install --cask --no-quarantine halewwang/tap/prism
  ```
- **App 内更新**：v1.14.11 及以后原生版可在 Prism 偏好设置或菜单栏菜单中检查更新。若系统要求允许本次未公证公测更新，请确认下载来源后再选择。
- **手动安装**：首次安装或仍在使用 v1.14.10 及更早原生版时，退出 Prism，打开 DMG，将应用拖入「应用程序」，再重新打开。规则、设置和历史保存在应用包外。[下载安装包](https://github.com/Halewwang/Prism/releases/download/v1.15.13/Prism-1.15.13-universal-test.dmg)
- 本版使用 ad hoc 签名，尚未通过 Apple 公证。在下载目录运行 `shasum -a 256 -c SHA256SUMS.txt` 可校验安装包。App 内更新也会校验清单签名、包大小与 SHA-256。[下载校验文件](https://github.com/Halewwang/Prism/releases/download/v1.15.13/SHA256SUMS.txt)

已在 Apple Silicon Mac 上通过自动化测试与构建验证；Intel 实机与自动安装仍待验证。

## English

Migrates the Prism Pro licensing client to the dedicated `api.prismlink.cc` domain, adds localized legal and purchase-support links inside the app, and introduces Homebrew Cask installation. This Universal public test supports macOS 15 or later on Apple Silicon and Intel Macs.

- **Dedicated licensing domain**: Prism Pro trial, activation, and deactivation requests now use `https://api.prismlink.cc`, and purchase links open `https://prismlink.cc/#pricing`.
- **In-app policy & support links**: The **About Prism** window and **Prism Pro & License** sheet now include localized links to License terms, Privacy policy, and Refunds & support (`prismlink.cc/terms`, `/privacy`, `/support`), alongside clearer activation code input and error copy.
- **Homebrew Cask support**: Install or upgrade via `brew install --cask --no-quarantine halewwang/tap/prism` to bypass the first-open quarantine prompt.
- **Updating & installation**: Native v1.14.11 and later can check for updates in Prism Settings or the menu bar menu. For manual installation, quit Prism, open the DMG, drag Prism into Applications, and reopen it. [Download the installer](https://github.com/Halewwang/Prism/releases/download/v1.15.13/Prism-1.15.13-universal-test.dmg)
- This release is ad hoc-signed and is not Apple-notarized. Run `shasum -a 256 -c SHA256SUMS.txt` in the download folder to verify the installer. In-app updates also verify the manifest signature, package size, and SHA-256. [Download the checksum file](https://github.com/Halewwang/Prism/releases/download/v1.15.13/SHA256SUMS.txt)
