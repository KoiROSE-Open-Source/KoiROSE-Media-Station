# KoiROSE 点歌台（KoiROSE-Media-Station）

**KoiROSE** 官方第三方点歌台扩展（扩展 ID：`imw.media-station`），基于 [IIROSE-MEDIA-WEB](https://github.com/jingming295/IIROSE-MEDIA-WEB) 移植（已获原作者授权），安装后自动接管客户端的「点播影音」入口。

## 主要功能

- **多平台搜索与解析**：支持网易云音乐（单曲 / 歌单 / 专辑 / MV）、哔哩哔哩（视频 / 分 P / 直播 / 番剧课程）以及网络电台。
- **链接直点与剪贴板识别**：支持直接粘贴链接解析点播，支持快捷命令「点播剪贴板里的链接」及可选的输入框 `@链接` 触发。
- **收藏、批量点播与续播控制**：支持本地收藏夹、云端加密同步、批量顺序点播、单曲循环与收藏随机播放。
- **B 站登录与清晰度选择**：支持扫码 / Cookie 登录 B 站以获取更高音画质与个人收藏。
- **歌词与点播播报**：可自由配置网易云歌词（关闭 / 原文 / 翻译 / 双语）及点播播报方式（卡片 / 静默 / 批量总结）。
- **三语支持与沙箱适配**：内置简体中文 / 繁體中文 / English 三语清单与界面文案，完整声明 `ui.decorate` 及封面图域名白名单（`*.music.126.net`、`*.hdslb.com`），打开对话框自动聚焦输入框。

## 安装方式

1. 前往本仓库 [Releases](https://github.com/KoiROSE-Open-Source/KoiROSE-Media-Station/releases) 下载最新的 `imw.media-station-*.rosex` 扩展包。
2. 在 **KoiROSE** 中进入左侧栏 **扩展 → 已安装**，点击右下角 **从文件安装** 按钮导入 `.rosex` 文件并确认权限。
3. 停用或卸载本扩展后，客户端会自动恢复原生点播入口。

## 本地测试与构建 `.rosex`

本扩展依赖 KoiROSE 扩展 SDK（[`KoiROSE-Open-Source/KoiROSE`](https://github.com/KoiROSE-Open-Source/KoiROSE) 中的 `packages/rose_ext`）：

```bash
# 运行扩展单元测试
flutter pub get
flutter test
```

如需自行编译打包为 `.rosex` 字节码包，请配合 `KoiROSE` 仓库中的 `tool/rosex.dart` 使用：

```bash
# 在 KoiROSE 仓库根目录下执行
dart run tool/rosex.dart build /path/to/KoiROSE-Media-Station -o imw.media-station-1.2.1.rosex
```

## 致谢

- 原作项目：[jingming295/IIROSE-MEDIA-WEB](https://github.com/jingming295/IIROSE-MEDIA-WEB)（铭）
- 扩展宿主与 SDK：[KoiROSE-Open-Source/KoiROSE](https://github.com/KoiROSE-Open-Source/KoiROSE)
