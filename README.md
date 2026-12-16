# Prism

简体中文 · [English](README.en.md)

<div align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/brand/sources/brand-dark-128.svg" />
    <img src="assets/brand/sources/brand-128.svg" alt="Prism" width="96" height="96" />
  </picture>
  <h2>链接，自有去处</h2>
  <p>为工作链接指定浏览器，让每次打开都少一次选择。</p>
  <p>Prism 是原生 macOS 浏览器路由工具。按网址或已确认的来源应用自动分流链接，<br />没有匹配规则时，可以先预览网页，再选择浏览器继续。</p>
  <p>
    <a href="https://prismlink.cc/">官网</a> ·
    <a href="https://github.com/Halewwang/Prism/releases/download/v1.15.15/Prism-1.15.15-universal-test.dmg">下载 macOS 版</a> ·
    <a href="https://github.com/Halewwang/homebrew-tap">Homebrew 安装</a> ·
    <a href="https://github.com/Halewwang/Prism/releases/tag/v1.15.15">发布说明</a>
  </p>
  <p><small>v1.15.15 · 构建 30 · 原生公开测试版 · macOS 15+ · Apple Silicon / Intel</small></p>
</div>

## 免费版与 Prism Pro

| 免费版 | Prism Pro |
| --- | --- |
| 网址与来源应用分流、浏览器选择器、本地历史、规则导入与导出 | 包含免费版功能，并解锁链接预览窗口、预览尺寸与位置记忆，以及后续全部 Pro 功能 |

从 v1.15.12 起，链接预览可在 App 内免费试用 7 天，无需注册或绑卡。试用到期后回到免费浏览器选择器。原有规则、历史和预览偏好均保留。Pro 原价 US$4.99，一次购买可在最多两台 Mac 上同时激活。首次激活需要联网，之后在本机离线验证授权。

[价格与购买](https://prismlink.cc/#pricing) · [软件许可条款](https://prismlink.cc/terms?lang=zh) · [隐私政策](https://prismlink.cc/privacy?lang=zh) · [退款、找回激活码与换机帮助](https://prismlink.cc/support?lang=zh)

## 界面演示

从邮件点开链接，Prism 弹出选择器，再用选中的浏览器打开同一网页。下方动图录自官网的模拟演示。

[![官网动图：点击邮件里的链接，选择 Safari 并打开网页](docs/media/prism-browser-routing.gif)](https://prismlink.cc/#try-prism)

在链接预览窗里先看网页内容，再交给常用的浏览器继续。

![Prism 官网链接预览示例，顶部显示来源、网页地址和可选浏览器](docs/media/prism-link-preview.png)

到官网体验交互版，在浏览器选择演示区切换「Link preview」和「Browser picker」。[打开 Prism 官网](https://prismlink.cc/)

<details>
<summary>查看规则、历史和设置截图</summary>

![Prism 规则页面：管理网址和来源应用规则](website/public/screenshots/1.14.9/prism-rules-zh.png)

| 历史 | 设置 |
| --- | --- |
| <img src="website/public/screenshots/1.14.9/prism-history-zh.png" alt="搜索历史链接并筛选处理结果" width="400" /> | <img src="website/public/screenshots/1.14.9/prism-settings-zh.png" alt="调整分流方式、浏览器和历史记录" width="400" /> |

截图来自 v1.14.9，使用示例数据。

</details>

## 为不同链接，找到合适的浏览器

工作链接用 Chrome，个人阅读用 Safari，开发地址用专用浏览器。将 Prism 设为默认浏览器后，从其他应用打开的 HTTP / HTTPS 链接会按你的规则交给目标浏览器。

- **按网址分流**：匹配精确域名、域名及子域名，或网址中的指定文本。
- **按来源应用分流**：为不同应用指定浏览器；仅在系统已确认链接来源时执行来源规则。
- **先预览，再打开（Pro）**：在浮窗中浏览、本机翻译并操作网页，再交给目标浏览器继续；设置中可随时切回传统浏览器选择器。
- **快速选择浏览器**：放大浏览器图标并将快捷键键帽置于图标右下角，支持点击、数字键、方向键与 Return 确认；1:1 来源与关闭框释放更多地址栏空间，Esc 关闭。
- **按需调整预览（Pro）**：拖动浮窗、调整尺寸，可记住上次关闭的位置。支持触控板捏合和 ⌘+ / ⌘− / ⌘0 网页缩放。
- **按习惯打开**：未匹配时，可显示选择器、使用首选浏览器，或沿用上次成功使用的浏览器。选择器也会优先显示最近使用的浏览器。
- **回看与调整**：搜索链接历史、筛选处理结果，查看命中规则并跳转调整；规则预览无需打开浏览器。
- **数据留在本机**：路由、规则和历史在此 Mac 上处理与保存。更新检查会连接 GitHub，可在设置中关闭自动检查。

## 最近公测更新

- **v1.15.15**　修复 Mac 休眠或 Prism 长时间运行后 Pro 试用状态更新不及时的问题。到期或取消激活后，当前链接会保留在免费浏览器选择器中。[发布说明](https://github.com/Halewwang/Prism/releases/tag/v1.15.15)
- **v1.15.14**　链接预览新增本机网页翻译（支持地址栏一键翻译及设置内手动/自动模式与目标语言）；四段式顶栏与浏览器选择器统一升级为 1:1 图标来源/关闭框、放大浏览器图标与右下角快捷键键帽、前置导航组与短竖线分隔、地址栏底部 `2pt` 细加载条，以及滚动态/恢复态 1:1 浏览器卡片。[发布说明](https://github.com/Halewwang/Prism/releases/tag/v1.15.14)
- **v1.15.13**　Prism Pro 授权接口切换至 `api.prismlink.cc`，应用内新增中英文购买与隐私政策入口，并新增 Homebrew Cask 安装通道。[发布说明](https://github.com/Halewwang/Prism/releases/tag/v1.15.13)
- **v1.15.7**　开启链接预览后，在「设置 → 链接处理 → 预览窗位置」选择跟随鼠标（默认），或记住上次关闭的位置。记住的位置在重启后仍然有效。[发布说明](https://github.com/Halewwang/Prism/releases/tag/v1.15.7)
- **v1.15.6**　在 Finder 中通过「打开方式 → Prism」将本地 `.html` 或 `.htm` 文件交给所选浏览器。[发布说明](https://github.com/Halewwang/Prism/releases/tag/v1.15.6)
- **v1.15.5**　为浏览器和 Chromium Profile 设置备用名称，通过勾选管理哪些浏览器显示在选择界面，并可在关闭所有常规窗口后隐藏程序坞图标。[发布说明](https://github.com/Halewwang/Prism/releases/tag/v1.15.5)
- **v1.15.4**　以 JSON 导入和导出规则，清除链接预览的网站数据，并在历史记录中筛选打开失败的链接。[发布说明](https://github.com/Halewwang/Prism/releases/tag/v1.15.4)

## 开始使用

**通过 Homebrew 安装（推荐，自动跳过首次隔离弹窗）：**

```bash
brew install --cask --no-quarantine halewwang/tap/prism
```

**或手动下载 DMG：**

1. 下载 [Prism for macOS](https://github.com/Halewwang/Prism/releases/download/v1.15.15/Prism-1.15.15-universal-test.dmg)，打开 DMG，将 Prism 拖入“应用程序”。更新前先退出旧版。
2. 打开 Prism，按引导将其设为默认浏览器。
3. 选择未匹配链接的打开方式；需要手动选择时，可在设置中选用“链接预览”或“浏览器选择器”。再添加常用网址或来源应用规则。
4. 从其他应用点击链接，验证分流结果。

当前为 ad hoc 签名的公开测试版，尚未完成 Developer ID 签名与 Apple 公证。首次打开、文件校验及已知限制见 [安装与公测说明](https://prismlink.cc/#public-test)。

v1.15.11 全新重构 5 步统一网格引导页、极简软件更新弹窗（支持结构化更新日志与跳过此版本）以及更精炼扁平的菜单栏菜单结构与命名。

v1.15.10 修复「选择窗口模式」线框卡片点击后出现双层描边框的问题，现在卡片始终保持单层轻量 `1pt` 内描边。

v1.15.9 进一步减轻窗口模式线框卡片的选中描边、将历史记录保留上限文案精简为「N 条」，并将菜单栏图标有效图形由 `12.65pt` 放大至 `15pt`，与系统及常见状态栏图标视觉更协调。

v1.15.8 将「设置 → 链接处理 → 选择窗口模式」由下拉菜单升级为可视化线框选项卡片，直观展示「浏览器选择器」与「链接预览」两种窗口形态的差异，支持浅色/深色外观、高对比度与键盘方向键切换。

链接预览使用 macOS WebKit，登录会话独立，不继承外部浏览器的登录状态。网站兼容性随系统与网站而异；登录或网页功能不受支持时，可交给完整浏览器继续。来源识别因应用而异；原生版暂不支持正则规则，Chrome / Edge Profile 为实验功能。

v1.14.11 及以后的原生版可在设置或菜单栏菜单中检查更新。v1.14.10 及更早原生版需手动安装一次，以切换到新的更新地址。本机规则、设置和历史会保留。

## 开发与反馈

截至 [v1.15.12](https://github.com/Halewwang/Prism/tree/v1.15.12) 的原生应用历史源码归档位于该标签下的 [`native/`](https://github.com/Halewwang/Prism/tree/v1.15.12/native) 目录，采用 SwiftUI、AppKit 与 SwiftData；构建方式见历史[原生开发与发布说明](https://github.com/Halewwang/Prism/blob/v1.15.12/native/docs/signing-and-release.md)。当前仓库 `main` 分支持续托管官网源码（[`website/`](website)）、发布说明与安装包分发。

欢迎通过 [Issues](https://github.com/Halewwang/Prism/issues) 反馈问题。反馈时请附版本、macOS 版本与复现步骤，并移除私人链接。

## 源码与许可范围

截至 [v1.15.12](https://github.com/Halewwang/Prism/tree/v1.15.12)，仓库中公开的历史源码包含链接预览及授权服务，项目尚未发布项目级开源许可证。从 v1.15.12 之后的下一次应用发布开始，新的应用与授权服务实现转为私下维护。公开仓库保留截至 [v1.15.12](https://github.com/Halewwang/Prism/tree/v1.15.12) 的历史公开源码，并持续提供官网源码、安装包下载、发布说明与问题反馈。各第三方组件仍适用各自的许可证。

软件由 Eager 提供。已购买的 Pro 授权继续按购买时承诺的范围使用。订单、换机及隐私请求请私下发送至 [halewwang@gmail.com](mailto:halewwang@gmail.com)。请勿在公开 Issue 中粘贴订单、完整激活码或私人链接。
