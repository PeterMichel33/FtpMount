#!/bin/zsh
# 构建 FTP挂载.app（可在任意目录执行：./build.sh [输出目录]）
set -e

ROOT="$(cd "$(dirname "$0")" && pwd)"
BUILD_DIR="${1:-$ROOT}"
APP="$BUILD_DIR/FTP挂载.app"
# 版本可用环境变量覆盖：FTPMOUNT_VERSION=2.5.0
VERSION="${FTPMOUNT_VERSION:-2.5.0}"
BUILD_NUM="${FTPMOUNT_BUILD:-$(printf '%s' "$VERSION" | tr -d '.')}"
# BUNDLE_RCLONE=1 生成整合包（把 rclone 内置到 Resources/bin）
BUNDLE_RCLONE="${BUNDLE_RCLONE:-0}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

/usr/bin/swiftc -O -swift-version 5 \
  -target "$(uname -m)-apple-macos13.0" \
  -framework AppKit \
  -o "$APP/Contents/MacOS/FTPMount" \
  "$ROOT/main.swift"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>FTP挂载</string>
    <key>CFBundleDisplayName</key>
    <string>FTP挂载</string>
    <key>CFBundleExecutable</key>
    <string>FTPMount</string>
    <key>CFBundleIdentifier</key>
    <string>com.marvis.ftpmount</string>
    <key>CFBundleIconFile</key>
    <string>applet</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUM}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSHumanReadableCopyright</key>
    <string>FTP挂载 ${VERSION}</string>
</dict>
</plist>
PLIST

if [[ -f "$ROOT/Resources/applet.icns" ]]; then
  cp "$ROOT/Resources/applet.icns" "$APP/Contents/Resources/applet.icns"
else
  echo "warn: 未找到 Resources/applet.icns，将使用系统默认图标"
fi
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [[ "$BUNDLE_RCLONE" == "1" ]]; then
  RC="${RCLONE_SRC:-}"
  if [[ -z "$RC" ]]; then
    for p in /opt/homebrew/bin/rclone /usr/local/bin/rclone /usr/bin/rclone /opt/local/bin/rclone; do
      [[ -x "$p" ]] && RC="$p" && break
    done
  fi
  if [[ -z "$RC" || ! -x "$RC" ]]; then
    echo "error: 未找到可用的 rclone 源文件（可用 RCLONE_SRC 指定），无法生成整合包"
    exit 1
  fi
  mkdir -p "$APP/Contents/Resources/bin"
  /usr/bin/ditto "$RC" "$APP/Contents/Resources/bin/rclone"
  /bin/chmod 755 "$APP/Contents/Resources/bin/rclone"
  /usr/bin/xattr -cr "$APP/Contents/Resources/bin/rclone" 2>/dev/null || true
  echo "bundled rclone: $RC ($(/usr/bin/du -h "$APP/Contents/Resources/bin/rclone" | /usr/bin/awk '{print $1}'))"
fi

/usr/bin/xattr -cr "$APP"
/usr/bin/codesign --force --deep -s - "$APP"
/usr/bin/codesign -v --deep --strict "$APP" 2>&1 || true
echo "BUILD OK: $APP (v${VERSION})"
