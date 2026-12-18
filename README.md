# FTPMount · FTP挂载

A lightweight macOS menu bar app that mounts FTP / NAS directories as local volumes you can open in Finder. One-click mount & unmount, remembered credentials, auto-mount at login.

Powered by [rclone](https://rclone.org/) and [macFUSE](https://macfuse.github.io/).

把 FTP / NAS 的目录挂载成 Finder 里可以直接打开的本地磁盘。菜单栏常驻，支持记住连接、开机自动挂载、一键挂载/卸载。

---

## English Quick Start

**Two packages:**
- **Bundle** (`FTPMount-2.5.8-macos-arm64-bundle.zip`): `rclone` is bundled inside the app, so you don't need Homebrew or a separate rclone install. Only **macFUSE** is still required (bundled as a dmg in the zip).
- **Lite** (`FTPMount-2.5.8-macos-arm64.zip`): smaller, requires `rclone` + `macFUSE`.

**Requirements:** macOS 13+, `macFUSE` (`brew install --cask macfuse`; allow the system extension in System Settings and reboot). The bundle also ships `macFUSE-5.5.0.dmg`.

**Install:** unzip the release, then double-click `安装.command` (install.command). It checks dependencies, removes the quarantine flag, installs the app to `/Applications`, and backs up any previous copy to the Trash.

If Gatekeeper blocks the app: right-click → **Open**, or run `xattr -dr com.apple.quarantine "/Applications/FTP挂载.app"`.

**Use:** the app lives in the menu bar (no Dock icon). On first launch, fill in host / port / user / password, tick *Remember* and optionally *Auto-login*, then **Save & Mount**. The mount point is `~/mnt/ftp_<host>_<port>`, and a Finder window opens automatically.

**Files:** config `~/.config/ftp_mount/config.json` (mode 600), log `~/.cache/rclone_ftp_mount.log`, login item `~/Library/LaunchAgents/com.marvis.ftpmount.plist`.

**Notes:** the password is stored using `rclone obscure` — obfuscated, **not encrypted**. Never commit your own `config.json`.

中文详细说明见下方。

---

## 系统要求

| 项目 | 整合包（bundle） | 轻量包（lite） |
| --- | --- | --- |
| macOS | 13.0 或更高 | 13.0 或更高 |
| 芯片 | 与本安装包一致（arm64 或 x86_64） | 与本安装包一致 |
| rclone | **已内置，无需安装** | 必需，`brew install rclone` |
| macFUSE | 必需（包内附带 `macFUSE-5.5.0.dmg`） | 必需，`brew install --cask macfuse` |
| 包体积 | 约 100 MB | 约 1 MB |

macFUSE 安装后，需要在「系统设置 > 隐私与安全性」中允许其系统扩展，然后**重启电脑**，挂载才能生效。macFUSE 是内核级文件系统扩展，出于 macOS 安全限制，这一步无法由安装程序静默完成。

---

## 安装

### 方式一：一键脚本（推荐）

1. 解压发布包，得到 `FTP挂载.app`、`install.command`、`README.md`（整合包还带 `macFUSE-5.5.0.dmg`）；
2. 双击 `install.command`，按提示确认。脚本会检查依赖、移除下载隔离属性、把 app 安装到「应用程序」，并把旧的同名版本移到废纸篓备份；
3. 整合包用户：脚本检测到没装 macFUSE 时，会直接打开随包的 dmg，装完授权系统扩展、**重启电脑**，再运行一次脚本即可；
4. 完成后 app 会自动打开，菜单栏出现 `FTP` 图标。

整合包与轻量包的区别只在于 rclone 是否内置：整合包的 rclone 位于 `FTP挂载.app/Contents/Resources/bin/rclone`，不会被安装到系统路径，也不影响你机器上已有的 rclone。

若双击脚本提示无法打开，请右键点它选择「打开」。

### 方式二：手动拖入

1. 把 `FTP挂载.app` 拖到「应用程序」；
2. 终端执行一次，去掉下载隔离标记：

```bash
xattr -dr com.apple.quarantine "/Applications/FTP挂载.app"
```

3. 双击运行。

### 关于「无法验证开发者」

本 app 使用 ad-hoc 签名，未经过 Apple 公证。首次打开若被 Gatekeeper 拦截，两种处理任选其一：

- 在 Finder 里右键 app →「打开」→ 再点「打开」；
- 或执行上面的 `xattr -dr com.apple.quarantine` 命令。

---

## 首次使用

1. 启动后菜单栏出现图标，同时自动弹出「FTP 连接设置」窗口；
2. 填写你自己的服务器信息：

| 字段 | 说明 |
| --- | --- |
| 地址 | FTP 服务器 IP 或域名，如 `10.0.0.10`、`nas.local` |
| 端口 | FTP 端口，默认 `21` |
| 用户名 | FTP 账号 |
| 密码 | FTP 密码，经 `rclone obscure` 混淆后保存 |

3. 勾选「记住当前选项」保存配置到 `~/.config/ftp_mount/config.json`（权限 600）；
4. 勾选「自动登录」会写入 `~/Library/LaunchAgents/com.marvis.ftpmount.plist`，登录 Mac 后自动挂载；
5. 点「保存并挂载」，挂载成功后会自动打开挂载点窗口。
6. 「修改 FTP 连接设置」窗口里的「清空配置信息」按钮：二次确认后卸载当前挂载、删除 `config.json`（含同目录历史备份）、清空 rclone 日志、移除自动登录 LaunchAgent，随后弹出空白设置窗口方便重新填写。

挂载点固定为 `~/mnt/ftp_<地址>_<端口>`，例如 `~/mnt/ftp_10_0_0_10_21`。

---

## 菜单栏功能

- 显示当前挂载状态、挂载点路径；
- 挂载 / 卸载；
- 修改连接设置；
- Dock 图标点击：已挂载时直接打开挂载点；未挂载时自动挂载（不要求勾选「自动登录」），挂载失败会自动弹出设置窗口；无配置时弹出连接设置。
- 显示图标（子菜单）：菜单栏显示样式（文字 `FTP` / 硬盘图标，至少保留一个）、在 Dock 显示图标（带运行小圆点）；
- 卸载后自动清空日志。

日志文件：`~/.cache/rclone_ftp_mount.log`

---

## 卸载

1. 顶部菜单 → 卸载当前挂载；
2. 若之前勾选过「自动登录」，先在设置窗口取消，或手动删除 `~/Library/LaunchAgents/com.marvis.ftpmount.plist`；
3. 把 `/Applications/FTP挂载.app` 移到废纸篓；
4. 可选清理：

```bash
rm -rf ~/.config/ftp_mount ~/.cache/rclone_ftp_mount.log
```

---

## 常见问题

**挂载失败，提示检查地址/端口/账号/密码**

用系统自带的 `ftp` 或 `curl` 先验证连通性：

```bash
curl -v "ftp://用户名:密码@10.0.0.10:21/"
```

再查看日志 `~/.cache/rclone_ftp_mount.log` 里的具体错误。

**提示未安装 rclone / macFUSE**

整合包内置 rclone，正常只会提示 macFUSE。轻量包需要两者：

```bash
brew install rclone && brew install --cask macfuse
```

macFUSE 装完要重启，且需在「系统设置 > 隐私与安全性」允许系统扩展。

**如何确认内置 rclone 是否生效**

```bash
"/Applications/FTP挂载.app/Contents/MacOS/FTPMount" --check
```

输出形如 `OK rclone=.../Contents/Resources/bin/rclone bundled=yes macFUSE=ok` 即表示使用的是内置 rclone。

**菜单栏看不到图标**

app 默认是菜单栏程序（LSUIElement），Dock 图标可在「显示图标 → 在 Dock 显示图标（带运行小圆点）」中开启。若菜单栏项满了被挤掉，退出其他菜单栏程序后再试，或重新打开 app。

**卸载后目录还在**

`umount` 之后 macFUSE/rclone 释放句柄需要一两秒，稍等再操作即可。残留空目录可以直接删掉。

---

## 从源码构建

仓库结构：

```
main.swift            # 全部应用逻辑
build.sh              # 构建脚本
Resources/applet.icns # 图标
install.command       # 分发用安装脚本
README.md
```

构建（需安装 Xcode Command Line Tools）：

```bash
chmod +x build.sh
./build.sh              # 产物：当前目录/FTP挂载.app
./build.sh /tmp/out     # 或指定输出目录
```

脚本会按本机架构编译、生成 Info.plist、做 ad-hoc 签名，并打印签名校验结果。

---

## 版本历史 / Changelog

### v2.5.8
- 新增：「修改 FTP 连接设置」窗口增加「清空配置信息」按钮（二次确认），一次清掉挂载、配置文件及其历史备份、日志与自动登录项。
- 改进：点击 Dock / 访达 / 启动台图标时，未挂载即自动挂载（不再要求勾选「自动登录」），已挂载则直接打开挂载点；自动挂载失败会自动带出设置窗口便于修正账号密码。

### v2.5.0
- 新增整合安装包：`rclone` 直接内置在 app 内（`Contents/Resources/bin/rclone`，v1.76.0），使用者无需 Homebrew、无需单独安装 rclone；整合包同时附带 `macFUSE-5.5.0.dmg`。
  New bundled package: rclone is shipped inside the app, no Homebrew or separate rclone install needed.
- 依赖检测优先使用内置 rclone，未内置时自动回退到系统 rclone；`--check` 输出新增 `bundled=yes/no` 标记。
- 修复：全新系统上 `~/.cache` 目录不存在时，挂载日志重定向失败会导致 rclone 无法启动、挂载无提示失败。现在启动前会自动创建日志目录。
  Fixed: mounting failed silently on a fresh macOS account where `~/.cache` did not exist.
- 安装脚本适配整合包：内置 rclone 时跳过 rclone 检查，缺 macFUSE 时优先打开随包 dmg 并给出授权/重启步骤。

### v2.4.1
- 修复：已挂载状态下点击程序图标（或从 Finder 重新打开）会错误弹出「修改挂载点」窗口，现在改为直接打开挂载点；未挂载时按「自动登录」设置决定是自动挂载还是打开设置窗。
  Fixed: clicking the app icon while mounted no longer pops up the settings window — it opens the mount point in Finder instead.
- 修复：设置窗口中点击「取消」后，菜单栏图标不再异常跳动。
  Fixed: dismissing the settings window no longer causes the menu bar icon to jitter.

### v2.4.0
- 首个公开版本。First public release.

---

## 说明

- 本程序不联网上传任何数据，只在你填写的服务器与你本机之间建立挂载；
- 配置文件与日志均在用户目录下，不含明文密码（密码经 `rclone obscure` 混淆，仍建议保护好 `~/.config/ftp_mount/config.json`）；
- 分发给别人时，请勿附带自己的 `~/.config/ftp_mount/config.json`。

---

## Support / 支持作者

This tool is free and open source, no ads, no tracking, no paid tier. If it saved you some time, a small tip (¥5 / ¥10, whatever you feel like) is more than welcome.

本工具完全免费开源，没有广告、没有统计、没有付费档。如果它帮你省了点时间，欢迎小额赞赏（5 元 / 10 元随意）；不打赏也照样能用全部功能。

<img src="docs/sponsor/wechat.png" alt="微信赞赏码 / WeChat" width="300">

微信扫码赞赏 · Scan with WeChat
