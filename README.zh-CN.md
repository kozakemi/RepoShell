<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/banner-zh-light.png?v=0.2.0">
    <img src="assets/banner-zh.png?v=0.2.0" alt="RepoShell —— 把原生 Git 与离线 Linux 终端装进 iPhone 和 iPad" width="100%">
  </picture>
</p>

<p align="center">
  <img alt="版本 0.2.0" src="https://img.shields.io/badge/version-0.2.0-248288?style=for-the-badge">
  <img alt="许可证 GPLv3" src="https://img.shields.io/badge/license-GPLv3-15545A?style=for-the-badge">
  <img alt="平台 iOS 17 或更高" src="https://img.shields.io/badge/platform-iOS%2017%2B-248288?style=for-the-badge&logo=apple&logoColor=white">
  <img alt="Xcode 26 或 27" src="https://img.shields.io/badge/Xcode-26%20%2F%2027-15545A?style=for-the-badge&logo=xcode&logoColor=white">
</p>

<p align="center"><a href="README.md">English</a> · 简体中文 · <a href="README.ja.md">日本語</a></p>

<h1 align="center">RepoShell</h1>

**一个仓库，两种界面。** RepoShell 是面向 iPhone 和 iPad 的原生 Git 客户端，同时内置持久化的离线 Linux 终端。你可以在 SwiftUI 里看差异、暂存文件、提交，再打开同一个工作区，在真实 PTY 里用 Git、Vim 和 nano 继续操作——两种模式共享同一个仓库，并会互相让出访问权。

<p align="center">
  <a href="#界面"><kbd>界面</kbd></a>&nbsp;
  <a href="#功能"><kbd>功能</kbd></a>&nbsp;
  <a href="#下载"><kbd>下载</kbd></a>&nbsp;
  <a href="#安装方式"><kbd>安装方式</kbd></a>&nbsp;
  <a href="#用法"><kbd>用法</kbd></a>&nbsp;
  <a href="#性能"><kbd>性能</kbd></a>&nbsp;
  <a href="#社区"><kbd>社区</kbd></a>&nbsp;
  <a href="#许可证"><kbd>许可证</kbd></a>
</p>

<p align="center">
  <strong>源码构建</strong> · iOS 17+ · Xcode 26 / 27 · <a href="#安装方式">三步开始 →</a>
  <br>
  <small>如果 iOS 17 模拟器拒绝注册文件提供程序，请打开“文件”→“我的 iPhone”→ RepoShell → repositories。</small>
</p>

## 界面

| iPhone 16 Pro · 暂存与提交 | iPhone 16 Pro · 工作区差异 |
| --- | --- |
| <img src="docs/images/readme/iphone-status.png" width="300" alt="iPhone 上的 RepoShell 0.2.0「状态」页，显示分支切换胶囊、显式暂存按钮、分组计数与全部暂存并提交"> | <img src="docs/images/readme/iphone-diff.png" width="300" alt="iPhone 上的 RepoShell 0.2.0 工作区差异，带有半透明语义底色、折叠头信息与顶栏暂存按钮"> |

**iPhone 16 Pro · 文件图标与面包屑导航。** 按扩展名区分的文件图标、Git 状态角标，以及左对齐、优先保留顶层与末尾层级的可点击面包屑。

| 文件列表与状态角标 | 子目录面包屑路径 |
| --- | --- |
| <img src="docs/images/readme/iphone-file-actions.png" width="300" alt="带有分支切换胶囊、文件类型图标与 Git 状态角标的文件列表"> | <img src="docs/images/readme/iphone-file-paste.png" width="300" alt="子目录视图，展示可点击左对齐面包屑与修改状态角标"> |

**iPad Pro 13 英寸 · 逐行追溯。** 仓库侧栏、行号和所选行对应的提交同屏显示。

<p align="center">
  <img src="docs/images/readme/ipad-blame.png" width="860" alt="iPad Pro 横屏上的 RepoShell 追溯页，显示文件、行号、作者以及所选行的提交">
</p>

**iPhone Duo · 仓库列表与 Markdown 渲染。** 在主屏直接浏览仓库，再阅读带表格、任务列表和脚注的 Markdown 文档。

| iPhone Duo · 仓库 | iPhone Duo · Markdown 预览 |
| --- | --- |
| <img src="docs/images/readme/duo-repo.png" width="380" alt="iPhone Duo 上的 RepoShell 主屏，仓库列表显示分支、同步状态和搜索框"> | <img src="docs/images/readme/duo-markdown.png" width="380" alt="iPhone Duo 上的 RepoShell Markdown 路线指南预览，包含表格、任务列表和文件操作"> |

截图来自运行中的应用和本地示例仓库，采集于 iPhone 16 Pro（iOS 27.2）、iPhone Duo（iOS 27.1）和 iPad Pro 13 英寸 M4（iPadOS 18.0）模拟器。界面支持英文与简体中文。应用支持 iOS 与 iPadOS 17.0 及以上。

## 功能

<table align="center">
<tr>
  <td width="50%" valign="top"><strong>为触控而生的原生 Git。</strong><br>用 HTTPS 或 SSH 克隆、新建本地仓库，或复制导入已有仓库，保留提交历史与未提交修改。查看暂存区与工作区差异，逐文件暂存或取消暂存，在「状态」页直接提交。</td>
  <td width="50%" valign="top"><strong>同一工作区里的真实终端。</strong><br>打开真实 PTY，支持 ANSI 输出、Ctrl-C 和窗口缩放。仓库挂载在 <code>/shared</code>，Git、Vim 和 nano 均可离线运行。原生 Git 工作时终端暂停，返回后继续会话。</td>
</tr>
<tr>
  <td width="50%" valign="top"><strong>可以追问的历史。</strong><br>搜索提交、比较任意两个版本、按文件查看历史并逐行追溯。合并、变基和拣选冲突会同时展示双方内容，处理完再提交。</td>
  <td width="50%" valign="top"><strong>日常 Git 全都在。</strong><br>管理分支、标签、暂存记录和子模块，处理 Git LFS 文件与实时进度。联网后抓取、拉取或推送；已保存凭据存放在系统钥匙串。</td>
</tr>
<tr>
  <td width="50%" valign="top"><strong>就地查看任何文件。</strong><br>Markdown 可在源码与渲染结果之间切换，支持表格、任务列表和脚注。文本和源代码支持行号与文件内搜索；还可预览图片、PDF、Office、iWork、音频、视频和 ZIP 列表。</td>
  <td width="50%" valign="top"><strong>你的账号，你的密钥。</strong><br>支持 GitHub 设备授权登录、GitLab 多账户和 SSH 密钥导入。主机密钥采用首次信任，密钥变化会被拒绝。</td>
</tr>
</table>

## 一览

| 项目 | 内容 |
| --- | --- |
| **平台** | iPhone 与 iPad · iOS / iPadOS 17.0 及以上 |
| **技术栈** | SwiftUI、libgit2 1.8.7、libssh2 1.11.1、OpenSSL 3.5.9 |
| **终端** | 基于 iSH 的 Linux 运行时，含 Git、Vim 和 nano；工作区挂载在 `/shared` |
| **语言** | 应用界面：英文与简体中文；README：英文、简体中文、日文 |
| **分发** | 源码构建与未签名 IPA |
| **许可证** | GPLv3 |

## 下载

可从 GitHub Releases 下载未签名 IPA，也可从源码构建。IPA 安装到设备前需要签名。

| 方式 | 你会得到 | 从哪里开始 |
| --- | --- | --- |
| **发布版 IPA** | 未签名的 `RepoShell.ipa` | [下载 IPA](https://github.com/kozakemi/RepoShell/releases/latest/download/RepoShell.ipa) · [发布说明](https://github.com/kozakemi/RepoShell/releases/latest) |
| **源码构建** | 在 Xcode 中运行、可调试的应用 | [安装方式](#安装方式) |
| **未签名 IPA** | `build/RepoShell.ipa`，用自己的证书和描述文件签名 | `./scripts/build-ipa.sh` |
| **CI 产物** | macOS 构建工作流产出的 `RepoShell-unsigned-ipa` | [`.github/workflows/build-ipa.yml`](.github/workflows/build-ipa.yml) |

## 安装方式

**环境要求**

- Apple Silicon Mac，安装 **Xcode 26 或 27**
- **iOS 或 iPadOS 17.0 及以上**的模拟器，或已签名设备
- 运行仓库检查需要 `python3`

**构建与运行**

```sh
open RepoShell.xcodeproj
```

选择 `RepoShell` scheme，指定模拟器或已签名设备后运行。首次开发构建会下载带校验值的终端运行时产物，后续构建复用本地缓存。

**未签名 IPA**

```sh
./scripts/build-ipa.sh
```

生成 `build/RepoShell.ipa`。安装到设备前需要签名；运行时缓存就绪后，构建不再需要网络。

**检查**

```sh
./scripts/test.sh                 # 在指定 iPhone 上运行模拟器测试
sh scripts/test-host-policies.sh  # macOS 缓存、凭据与 SSH 信任回归
python3 scripts/check-localizations.py
```

运行时与依赖源码：[终端运行时](Vendor/IshRuntime/README.md) · [Git 依赖库](Vendor/git-sources/README.md)。发布步骤见 [PUBLISHING.md](PUBLISHING.md)。

## 用法

1. **添加仓库。** 用 HTTPS 或 SSH 克隆、新建本地仓库，或复制导入已有仓库。导入会保留提交历史与未提交状态，且不改动源仓库。
2. **查看并提交。** 在「文件」「历史」「状态」页检查改动、打开彩色差异、逐文件暂存，并提交、抓取、拉取或推送。
3. **打开终端。** 首次进入即启动 shell，`/shared` 指向工作区。终端运行时原生 Git 和「文件」操作会暂停，返回后继续会话。
4. **需要时重置。** 设置 → 重置终端环境，会为下次启动准备干净的运行时，同时保留仓库、链接文件夹、提交和已保存凭据。
5. **离线使用。** 本地 Git 操作和内置终端无需网络；远程抓取、拉取和推送等重新联网后再进行。

## 性能

测试套件已入库，每次推送都会运行：

| 证据 | 当前值 |
| --- | --- |
| 单元测试 | `RepoShellTests/` 中 416 个测试方法 |
| UI 测试 | `RepoShellUITests/` 中 34 个手势与布局测试方法 |
| 主机策略回归 | 11 项缓存、凭据与 SSH 信任检查 |
| CI | `.github/workflows/build-ipa.yml` 在 macOS 上构建未签名 IPA 并运行检查 |
| 最近一次完整验证 | 2026-11-17 —— 362 个单元测试和 2 个 UI 手势测试在 iPhone 16 Pro（iOS 18.6）与 iPhone Duo（iOS 27.2）上全部通过；主机策略 11/11 通过 |

记录之后测试数量又有增加；引用通过数量前请先运行 `./scripts/test.sh`。口径、范围与未覆盖项见 [BENCHMARK.md](BENCHMARK.md)。模拟器检查不能替代真机或第三方文件提供器的验收。

## 已知限制

- **SSH 密钥只支持导入**，不生成也不导出。主机密钥采用首次信任，没有 known_hosts 管理界面，密钥变化会被拒绝。
- **Git LFS** 支持指针下载/检出、clean/upload 和进度，但不支持锁定、断点续传或落盘下载缓冲。
- **预览**的文本预算为 256 KiB，单文件上限 32 MiB。加密 PDF 不会解锁，SVG 和 HTML 只显示源码，ZIP 不会解压，GIF 只显示第一帧。
- **Git 范围。** 不支持交互式变基和自定义合并驱动；超过 256 KB 的文件在差异中按二进制处理。
- **非官方客户端。** 分发构建前请自行核实项目名称、图标和商标的使用权限。

## 社区

- **问题与需求：** 在仓库的 GitHub Issues 提交，附上版本、设备、复现步骤和脱敏后的示例仓库。
- **贡献：** 构建、测试和 PR 规则见 [CONTRIBUTING.md](CONTRIBUTING.md)，变更记录见 [CHANGELOG.md](CHANGELOG.md)。
- **项目网站** · [RepoShell GitHub Pages](https://kozakemi.github.io/RepoShell/)

## 许可证

[GNU General Public License v3.0](LICENSE)。RepoShell 是独立应用：名称、图标、bundle identifier 和数据模型都属于本项目，不会从其他客户端自动迁移数据。

<p align="center">
  <sub>RepoShell 0.2.0 · iPhone + iPad · 原生 Git 与离线 Linux 终端</sub>
</p>
