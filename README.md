# 墨璃阅读 (MoliReader-iOS)

原生 iOS SwiftUI 本地小说阅读器，遵循 Apple HIG 与 Liquid Glass 悬浮液态玻璃视觉，白红配色，默认覆盖平移翻页，支持本地 TXT / EPUB 导入、Legado 3.0 书源管理、全文搜索、文字净化与替换、离线听书与本地阅读统计。

## 自动编译 IPA
推送到 `main` 分支后，GitHub Actions（`macos-15` + `XcodeGen` + `xcodebuild`）会自动编译并打包 `MoliReader.ipa`，可在 **Actions → Build iOS IPA → Artifacts** 中直接下载（支持 TrollStore / AltStore / Sideloadly 自签安装）。
