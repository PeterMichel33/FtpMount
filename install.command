#!/bin/zsh
# FTP挂载 一键安装脚本（整合包版：app 已内置 rclone）
set -u

DIR="$(cd "$(dirname "$0")" && pwd)"
APP="$DIR/FTP挂载.app"
TARGET="/Applications/FTP挂载.app"
STAMP="$(date +%Y%m%d-%H%M%S)"

say()  { printf '%s\n' "$*"; }
line() { printf '%s\n' "----------------------------------------"; }

line
say "FTP挂载 安装程序（整合包）"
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

BUILTIN="$APP/Contents/Resources/bin/rclone"
NEED=()

if [[ -x "$BUILTIN" ]]; then
  say "  · rclone: 已内置（无需安装）"
else
  RC=""
  for p in /opt/homebrew/bin/rclone /usr/local/bin/rclone /usr/bin/rclone /opt/local/bin/rclone; do
    [[ -x "$p" ]] && RC="$p" && break
  done
  [[ -z "$RC" ]] && RC="$(command -v rclone 2>/dev/null || true)"
  if [[ -n "$RC" ]]; then
    say "  · rclone: $RC（系统已安装）"
  else
    say "  · rclone: 未找到（本包未内内置，需要手动安装）"
    NEED+=("rclone")
  fi
fi

MF="/Library/Filesystems/macfuse.fs/Contents/Resources/mount_macfuse"
[[ -x "$MF" ]] && say "  · macFUSE: 已安装" || { say "  · macFUSE: 未安装"; NEED+=("macFUSE"); }

if (( ${#NEED[@]} > 0 )); then
  say ""
  say "缺少：${(j:、:)NEED}"

  if [[ " ${NEED[*]} " == *" macFUSE "* ]]; then
    DMG=""
    for f in "$DIR"/macFUSE*.dmg(N) "$DIR"/*macfuse*.dmg(N); do
      [[ -f "$f" ]] && DMG="$f" && break
    done
    if [[ -n "$DMG" ]]; then
      say ""
      say "本安装包自带 macFUSE 安装镜像：$(basename "$DMG")"
      read "ANS?现在打开该镜像安装 macFUSE 吗？(Y/n) "
      if [[ "$ANS" != [nN] ]]; then
        open "$DMG"
        say ""
        say "macFUSE 安装步骤："
        say "  1) 在打开的窗口中双击 macFUSE.pkg 并完成安装（需要输入管理员密码）"
        say "  2) 打开「系统设置 > 隐私与安全性」，点击“允许”macFUSE 的系统扩展"
        say "  3) 重启电脑"
        say "  4) 重启后再次运行本安装脚本"
        say ""
        read "REPLY?完成 macFUSE 安装并重启后，按回车键退出本脚本..."
        exit 0
      fi
    else
      say ""
      say "未随包找到 macFUSE 安装镜像，请用 Homebrew 安装："
      say "  brew install --cask macfuse"
      say "安装后需在「系统设置 > 隐私与安全性」允许其系统扩展，并重启电脑。"
    fi
  fi

  if [[ " ${NEED[*]} " == *" rclone "* ]]; then
    say ""
    say "rclone 可用 Homebrew 安装：brew install rclone"
  fi

  if command -v brew >/dev/null 2>&1; then
    read "ANS2?现在用 Homebrew 安装剩余依赖吗？(y/N) "
    if [[ "$ANS2" == [yY] ]]; then
      [[ " ${NEED[*]} " == *" rclone "* ]] && brew install rclone
      [[ " ${NEED[*]} " == *" macFUSE "* ]] && brew install --cask macfuse
      say "依赖安装流程已结束；若安装了 macFUSE，请重启电脑后再使用。"
    fi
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
    say "  备份失败。请先退出正在运行的 FTP挂载（菜单栏图标 → 退出）后重试。"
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
/usr/bin/xattr -dr com.apple.quarantine "$TARGET/Contents/Resources/bin/rclone" 2>/dev/null
/bin/chmod 755 "$TARGET/Contents/Resources/bin/rclone" 2>/dev/null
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
