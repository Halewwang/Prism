# Prism 1.15.15（构建 30）公开测试版

本次更新修复了 Prism 长时间运行或 Mac 休眠后，Pro 试用剩余天数和预览权限未及时更新的问题。

- 试用从首次开启时连续计算 7 天（168 小时）。Mac 休眠、关机或退出 Prism 都不会暂停计时。更新不会重置试用期。
- 试用到期或取消激活后，已打开的链接预览会切回免费浏览器选择器，当前链接和预览偏好都会保留。
- 改善了设备标识保存失败和取消激活时的错误处理。常规状态刷新减少了磁盘读写，无需定期联网检查授权。

## 更新与安装

支持 macOS 15 及以上版本，兼容 Apple Silicon 和 Intel。可在 Prism 内检查更新，或[下载 Universal 安装包](https://github.com/Halewwang/Prism/releases/download/v1.15.15/Prism-1.15.15-universal-test.dmg)。手动更新时请先退出 Prism，再将新版拖入“应用程序”。已有规则、历史记录和有效的终身授权会保留。

本版采用 ad hoc 签名，尚未通过 Apple 公证。App 内更新会验证更新清单签名、安装包大小和 SHA-256。手动下载可使用[校验文件](https://github.com/Halewwang/Prism/releases/download/v1.15.15/SHA256SUMS.txt)核对安装包。

## English

Prism now refreshes the Pro trial countdown and Link Preview access after long sessions and Mac sleep.

- The seven-day trial runs for 168 consecutive hours from first activation, including time asleep, powered off, or away from Prism. Updating does not restart the trial.
- When a trial ends or you deactivate this Mac, an open preview returns to the free Browser Picker. Your link and preview preference are preserved.
- This update improves error handling during deactivation and device identification. Routine status refreshes use less disk I/O and require no periodic network checks.

Use Check for Updates in Prism or [download the Universal installer](https://github.com/Halewwang/Prism/releases/download/v1.15.15/Prism-1.15.15-universal-test.dmg) for macOS 15 or later on Apple Silicon and Intel. For a manual update, quit Prism and drag the new app into Applications. Your rules, history, and valid lifetime activation are preserved.

This public test is ad hoc signed and has not been notarized by Apple. In-app updates verify the signed manifest, file size, and SHA-256. A [checksum file](https://github.com/Halewwang/Prism/releases/download/v1.15.15/SHA256SUMS.txt) is available for manual downloads.
