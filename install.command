#!/bin/zsh
# FTP挂载 一键安装脚本
# 用途：校验依赖、移除下载隔离属性、把 app 安装到 /Applications
set -u

DIR="$(cd "$(dirname "$0")" && pwd)"
APP="$DIR/FTP挂载.app"
TARGET="/Applications/FTP挂载.app"
STAMP="$(date +%Y%m%d-%H%M%S)"

say()  { printf '%s\n' "$*"; }
line() { printf '%s\n' "----------------------------------------"; }

line
say "FTP挂载 安装程序"
line

if [[ ! -d "$APP" ]]; then
  say "错误：当前目录下没有找到 FTP挂载.app，请把本脚本与 app 放在同一文件夹后再运行。"
  say "当前目录：$DIR"
  read "REPLY?按回车键退出..."
  exit 1
fi

# 1. 依赖检查
say ""
say "[1/3] 检查运行依赖"

RC=""
for p in /opt/homebrew/bin/rclone /usr/local/bin/rclone /usr/bin/rclone /opt/local/bin/rclone; do
  [[ -x "$p" ]] && RC="$p" && break
done
[[ -z "$RC" ]] && RC="$(command -v rclone 2>/dev/null || true)"
[[ -n "$RC" ]] && say "  · rclone: $RC" || say "  · rclone: 未安装"

MF="/Library/Filesystems/macfuse.fs/Contents/Resources/mount_macfuse"
[[ -x "$MF" ]] && say "  · macFUSE: 已安装" || say "  · macFUSE: 未安装"

NEED=()
[[ -z "$RC" ]] && NEED+=("rclone")
[[ ! -x "$MF" ]] && NEED+=("macFUSE")

if (( ${#NEED[@]} > 0 )); then
  say ""
  say "缺少：${(j:、:)NEED}"
  say "推荐用 Homebrew 安装："
  [[ -z "$RC" ]] && say "  brew install rclone"
  [[ ! -x "$MF" ]] && say "  brew install --cask macfuse"
  say ""
  say "注意：macFUSE 安装后需在「系统设置 > 隐私与安全性」允许其系统扩展，并重启电脑。"
  say ""
  if command -v brew >/dev/null 2>&1; then
    read "ANS?现在用 Homebrew 自动安装吗？(y/N) "
    if [[ "$ANS" == [yY] ]]; then
      [[ -z "$RC" ]] && brew install rclone
      [[ ! -x "$MF" ]] && brew install --cask macfuse
      say "依赖安装流程已结束；若安装了 macFUSE，请重启电脑后再使用。"
    else
      say "已跳过依赖安装。缺少依赖时 app 会弹出提示，无法挂载。"
    fi
  else
    say "未检测到 Homebrew，请先安装 Homebrew（https://brew.sh）后重试。"
  fi
fi

# 2. 安装 app
say ""
say "[2/3] 安装到 /Applications"
/usr/bin/xattr -cr "$APP" 2>/dev/null

if [[ -d "$TARGET" ]]; then
  say "  发现已安装的旧版本，先移到废纸篓备份"
  mkdir -p "$HOME/.Trash"
  mv "$TARGET" "$HOME/.Trash/FTP挂载.app.bak-$STAMP" || {
    say "  备份失败，请关闭正在运行的 FTP挂载 后重试。"
    read "REPLY?按回车键退出..."
    exit 1
  }
  say "  旧版本已移至：~/.Trash/FTP挂载.app.bak-$STAMP"
fi

/usr/bin/ditto "$APP" "$TARGET" || {
  say "  复制失败。请确认有写入 /Applications 的权限后重试。"
  read "REPLY?按回车键退出..."
  exit 1
}
/usr/bin/xattr -dr com.apple.quarantine "$TARGET" 2>/dev/null
/usr/bin/codesign --force --deep -s - "$TARGET" >/dev/null 2>&1
say "  已安装：$TARGET"

# 3. 自检
say ""
say "[3/3] 自检"
if [[ -x "$TARGET/Contents/MacOS/FTPMount" ]]; then
  "$TARGET/Contents/MacOS/FTPMount" --check || true
else
  say "  可执行文件缺失，安装包可能不完整。"
fi

say ""
line
say "安装完成：打开「应用程序」中的 FTP挂载，菜单栏会出现图标，首次启动会弹出连接设置窗口。"
say "如果系统提示无法验证开发者：右键点击 app 选择「打开」，或在终端执行"
say '  xattr -dr com.apple.quarantine "/Applications/FTP挂载.app"'
read "REPLY?按回车键打开应用..."
open "$TARGET"
