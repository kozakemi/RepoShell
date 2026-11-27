# RepoShell

One Repo, Two Modes / 一仓双界面。

Repo 代表仓库，Shell 代表命令行环境。RepoShell 将原生 Git 操作与持久化 Linux Shell 放在同一个仓库工作区中。

## 图标

1024×1024，sRGB、RGB 不透明 PNG；无圆角、边框、文字或渐变。

- 背景：与应用强调色一致的蓝绿色 `#248288`（RGB 36、130、136）。
- 图形：纯白 `#FFFFFF`，用于终端符号、光标、Git 分支和提交点。
- 底部 `>` 由圆头斜线构成，光标的中点连接 Git 主干。
- 主干伸出左右分支，较大的圆点表示 HEAD。
- 所有尺寸从同一张 1024×1024 母版等比缩放，统一构图和线宽比例。

通过 `python3 scripts/generate-app-icon.py` 可重新生成图标（需要 Pillow）。
图标位于 `RepoShell/Assets.xcassets/AppIcon.appiconset`，预览位于 `docs/images/reposhell-icon-preview.png`。

## 独立应用标识

- 主应用：`com.kozakemi.reposhell.ios`
- 文件扩展：`com.kozakemi.reposhell.ios.fileprovider`
- 共享容器：`group.com.kozakemi.reposhell.ios`

RepoShell 与原 Gitling 使用独立应用容器及钥匙串服务。旧应用的数据不会自动迁移，可通过仓库导入功能复制所需仓库。真机签名需要在开发者账号中配置这些新标识。

RepoShell 当前为本地派生工程名称，应用商店名称及商标尚未核验。
