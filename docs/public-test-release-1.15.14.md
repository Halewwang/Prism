# Prism 1.15.14（构建 29）公开测试版

为链接预览新增本机网页翻译能力，全面优化链接预览四段式顶栏与浏览器选择器的 1:1 视觉比例，并将加载进度条精简为贴附域名栏底部的细线。支持 macOS 15+，提供适用于 Apple Silicon 和 Intel 的 Universal 安装包。

## 本版更新

- **链接预览内置本机网页翻译（Pro）**：
  - 基于 Apple Translation 框架在设备端翻译预览网页，支持地址栏一键翻译/还原原文，也可在「设置 → 链接处理」中切换手动或自动翻译并设定目标语言。
- **链接预览四段式顶栏重排**：
  - 左侧来源应用与右侧关闭按钮调整为 `48×48` 1:1 仅图标方框（隐藏冗余文字，保留悬停提示与 `×` 悬停态高亮），为地址栏释放更多可读空间。
  - 浏览器图标放大至 `32×32`，快捷键数字键帽移至图标右下角，识别更直观。
  - 刷新按钮前移至前进/后退旁组成导航操作组，并以居中细竖线与域名区隔；窄窗（`< 400pt`）将前进与刷新收进前置竖三点菜单（`⋮`），兼顾空间与效率。
  - 将原网页顶部的粗进度条移入域名栏底部内侧，改为 `2pt` 细加载进度线。
- **浏览器选择器 1:1 视觉统一**：
  - 同步升级为 `40×40` 1:1 来源图标框与带悬停态高亮的 `×` 关闭按钮，地址栏额外加宽 `74pt`。
  - 卡片内浏览器图标放大并将快捷键数字移至图标右下角；滚动态（4 个及以上浏览器）与恢复态卡片均保持 1:1 正方形比例，恢复态自动增加面板高度避免压扁卡片，同时移除恢复条内重复的 Cancel 按钮。

## 更新与安装

- **Homebrew 安装（推荐）**：
  ```bash
  brew install --cask --no-quarantine halewwang/tap/prism
  ```
- **App 内更新**：v1.14.11 及以后原生版可在 Prism 偏好设置或菜单栏菜单中检查更新。若系统要求允许本次未公证公测更新，请确认下载来源后再选择。
- **手动安装**：首次安装或仍在使用 v1.14.10 及更早原生版时，退出 Prism，打开 DMG，将应用拖入「应用程序」，再重新打开。规则、设置和历史保存在应用包外。[下载安装包](https://github.com/Halewwang/Prism/releases/download/v1.15.14/Prism-1.15.14-universal-test.dmg)
- 本版使用 ad hoc 签名，尚未通过 Apple 公证。在下载目录运行 `shasum -a 256 -c SHA256SUMS.txt` 可校验安装包。App 内更新也会校验清单签名、包大小与 SHA-256。[下载校验文件](https://github.com/Halewwang/Prism/releases/download/v1.15.14/SHA256SUMS.txt)

已在 Apple Silicon Mac 上通过自动化测试与构建验证；Intel 实机与自动安装仍待验证。

## English

Introduces on-device page translation inside Link Preview, refines both the four-segment Link Preview toolbar and the classic Browser Picker with clean 1:1 proportions and larger corner-badged browser icons, and moves page loading progress into a slim 2pt bar along the bottom of the address field. This Universal public test supports macOS 15 or later on Apple Silicon and Intel Macs.

- **On-device Link Preview translation (Pro)**: Translate pages directly inside Link Preview using Apple’s Translation framework. Trigger translation or restore the original from the address bar, or configure manual/automatic translation and your target language in **Settings → Link Handling**.
- **Refined four-segment Link Preview toolbar**:
  - Source app and close buttons are now `48×48` 1:1 icon-only squares (with tooltips and hover feedback on `×`), freeing extra width for URLs.
  - Browser icons are enlarged to `32×32` with rounded-square shortcut keycaps tucked into the bottom-right corner.
  - Reload moves alongside Back and Forward before a centered hairline vertical divider; narrow windows (`< 400pt`) group page actions into a compact leading vertical menu (`⋮`).
  - Page load progress is now a slim `2pt` accent bar along the bottom edge of the address field instead of a thick bar over page content.
- **Unified 1:1 Browser Picker**:
  - Source app and close buttons adopt the same `40×40` 1:1 icon-only style with hover feedback, expanding URL width by `+74pt`.
  - Browser cards feature larger icons with bottom-right shortcut keycaps and maintain true 1:1 square proportions across scrolling (4+ browsers) and recovery states by adapting panel height instead of squashing cards.
- **Updating & installation**: Install or upgrade via `brew install --cask --no-quarantine halewwang/tap/prism`, check for updates inside Prism (v1.14.11+), or download manually. [Download the installer](https://github.com/Halewwang/Prism/releases/download/v1.15.14/Prism-1.15.14-universal-test.dmg)
- This release is ad hoc-signed and is not Apple-notarized. Run `shasum -a 256 -c SHA256SUMS.txt` in the download folder to verify the installer. In-app updates also verify the manifest signature, package size, and SHA-256. [Download the checksum file](https://github.com/Halewwang/Prism/releases/download/v1.15.14/SHA256SUMS.txt)
