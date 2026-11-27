<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/banner.svg">
    <img src="assets/banner-light.svg" alt="RepoShell —— 一仓双界面。原生 Git 与离线 Linux Shell 合在同一个 iOS 应用里。" width="100%">
  </picture>
</p>

<p align="center">
  <a href="https://www.gnu.org/licenses/gpl-3.0"><img alt="许可证：GPLv3" src="https://img.shields.io/badge/license-GPLv3-E9A23B?style=for-the-badge"></a>
  <img alt="平台：iOS 18 或更高版本" src="https://img.shields.io/badge/platform-iOS%2018%2B-2E7D5B?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="Xcode 26 / 27" src="https://img.shields.io/badge/Xcode-26%20%2F%2027-2E7D5B?style=for-the-badge&logo=xcode&logoColor=white">
  <img alt="362 项单元测试通过" src="https://img.shields.io/badge/tests-362%20passing-2E7D5B?style=for-the-badge">
</p>

<p align="center"><a href="README.md">English</a> · 简体中文</p>

# RepoShell

**一仓双界面。** RepoShell 把原生 Git 客户端与可持久运行的离线 Linux Shell 放进同一个 iPhone / iPad 应用：在 SwiftUI 界面浏览历史、差异与 Blame，逐文件暂存并提交；也可以在同一仓库打开真实 PTY，使用随应用附带的 Git、Vim 与 nano。两种模式共用一个工作区，并在 Shell 活跃时协调访问。

<p align="center">
  <a href="#界面"><kbd>界面</kbd></a>
  <a href="#功能"><kbd>功能</kbd></a>
  <a href="#用法"><kbd>用法</kbd></a>
  <a href="#下载"><kbd>下载</kbd></a>
  <a href="#安装方式"><kbd>安装方式</kbd></a>
  <a href="#性能"><kbd>性能</kbd></a>
  <a href="#许可证"><kbd>许可证</kbd></a>
</p>

## 界面

<p align="center"><sub>iPad Pro 13 / iOS 18.6 模拟器。以下截图使用中文界面。</sub></p>

| 终端 | 重设终端环境 |
| --- | --- |
| <img src="docs/images/ipad-terminal.png" alt="iPad 上的 RepoShell 终端页，显示仓库内的 PTY 提示符" width="420"> | <img src="docs/images/ipad-terminal-settings.png" alt="iPad 上的 RepoShell 设置页，包含重设终端环境操作" width="420"> |

## 功能

| 原生 Git 界面 | 同一仓库中的真实 Shell |
| --- | --- |
| 浏览历史、Blame 与彩色差异；比较任意两个提交，并在文件历史中跳转。 | 打开带实时 ANSI 输出、Ctrl-C 和窗口尺寸同步的 PTY；Git、Vim 与 nano 随应用提供，可离线运行。 |
| 逐文件暂存，分别查看工作区与暂存区差异；恢复已删除或工作区文件时保留索引。 | `/shared` 指向仓库工作区；切换标签不会结束会话，原生 Git 或「文件」访问运行时会暂停 Shell。 |
| 处理 merge、rebase、cherry-pick 冲突，查看双方并导入外部编辑；管理子模块、Tag、Stash 与 LFS 指针。 | 在设置中重设终端环境，不影响仓库、提交与钥匙串中的账户凭据。 |
| 通过 HTTPS 或 SSH 克隆，支持 GitHub Device Flow 与多账户 GitLab；凭据保存在钥匙串。 | 只读预览图片、PDF、Office、RTF、iWork 与音视频，浏览 ZIP 目录，并渲染支持 GFM 表格、任务列表与脚注的 Markdown。 |

延伸阅读：[文件查阅](docs/file-inspection.md) · [冲突解决](docs/conflict-resolution.md) · [子模块](docs/submodules.md) · [Markdown 预览](docs/markdown-preview.md) · [仓库导入](docs/repository-import.md)。

## 用法

1. **添加仓库。** 通过 HTTPS 或 SSH 克隆；也可以复制导入已有仓库，保留其 Git 数据与未提交状态，不修改源目录。
2. **在原生界面操作。** 在文件、提交与状态页查看修改，逐文件暂存，并提交、抓取、拉取或推送。
3. **打开终端。** 首次切到「终端」时启动 Shell；`/shared` 指向工作区。Shell 活跃期间原生 Git 与「文件」操作会暂停，返回后会话继续。
4. **需要时重设。** 设置 → 重设终端环境会为下次启动准备干净的随附环境；仓库、关联文件夹、提交与已保存凭据都会保留。

## 下载

**本仓库不提供 App Store 版本。** 当前支持的方式是在 Apple Silicon Mac 上用 Xcode 26 或 27 从源码构建。

```sh
open RepoShell.xcodeproj
```

在 Xcode 中选择 `RepoShell` scheme，再选择模拟器或已签名的设备。

- iOS 18.0 或更高版本
- Xcode 26 / 27，Swift 5
- Apple Silicon Mac（内置模拟器运行时为 arm64）
- 仓库内已提供 libgit2 1.8.7、libssh2 1.11.1 和 OpenSSL 3.5.9 的预编译库，以及[对应源码包和离线重建说明](Vendor/git-sources/README.md)。

## 安装方式

- **Xcode** —— 打开工程，选择 `RepoShell` scheme 后运行。
- **未签名 IPA** —— `./scripts/build-ipa.sh` 生成 `build/RepoShell.ipa`。安装到设备前需使用自己的证书与描述文件签名。
- **CI** —— 工程托管到 GitHub 时，[`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) 会构建 `RepoShell-unsigned-ipa`。当前本地副本没有托管发布，也没有配置远程仓库。
- **检查** —— `./scripts/test.sh` 运行模拟器测试；`sh scripts/test-host-policies.sh` 覆盖 macOS 缓存、凭据与 SSH 信任回归；`./scripts/check-localizations.py` 检查本地化覆盖率。

首次开发构建会下载带校验值的 iSH、Alpine 与 APK 产物，之后的构建复用 `build/ish-prototype` 离线进行。运行时来源与声明见 [Vendor/IshRuntime/README.md](Vendor/IshRuntime/README.md)。

## 性能

最新一次本地验证（2026-11-17）：**在 iPhone / iOS 18.6 与 iPhone Duo QA / iOS 27.2 模拟器上，各 362 项单元测试与 2 项 UI 手势测试通过，0 失败、0 跳过。** 宿主策略回归 11/11 通过；同一轮还检查了未签名 Release IPA、离线依赖、本地化与严格的模拟器签名。

模拟器检查不能替代真机或第三方文件提供方验收。证据记录与分领域说明见 [docs/project-progress.md](docs/project-progress.md)。

## 社区

当前本地副本还没有公开的 Issue 跟踪、托管发布或讨论区。仓库托管后，Bug 与功能建议请使用 GitHub Issues；安全问题请通过托管平台的私密安全公告上报，不要公开发 Issue。

## 已知限制

- 不通过 App Store 分发：GPLv3 与 App Store 条款存在已知兼容性争议。发布前请完成许可证审计；这不是法律意见。
- SSH 私钥只支持导入，不生成或导出；主机密钥采用首次信任（TOFU），密钥变化会被拒绝，暂无 known-hosts 管理界面。
- LFS 支持指针下载/检出、clean/upload 与实时进度，但不支持锁定、断点续传或磁盘缓冲下载。
- 预览保留 256 KiB 文本预算与 32 MiB 文件上限；加密 PDF 不解锁，SVG/HTML 仅显示源码，ZIP 不解压内容，GIF 使用首帧。
- 不支持交互式 rebase 和自定义 merge driver；提交差异中超过 256 KB 的文件按二进制处理。
- 本项目是非官方客户端，分发前请自行确认名称、图标与商标的使用权限。

## 许可证

本项目以 [GNU General Public License v3.0](LICENSE) 发布。
