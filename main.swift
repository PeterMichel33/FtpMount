import AppKit
import Foundation

// MARK: - 基础工具

func hq(_ s: String) -> String {
    return "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
}

func aq(_ s: String) -> String {
    return "\"" + s.replacingOccurrences(of: "\\", with: "\\\\")
        .replacingOccurrences(of: "\"", with: "\\\"") + "\""
}

@discardableResult
func run(_ path: String, _ args: [String]) -> (Int32, String) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = pipe
    do { try p.run() } catch { return (-1, "") }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return (p.terminationStatus, String(data: data, encoding: .utf8) ?? "")
}

func home() -> String {
    // 允许通过环境变量覆盖家目录，便于隔离测试；正常运行不受影响
    if let h = ProcessInfo.processInfo.environment["FTPMOUNT_HOME"], !h.isEmpty { return h }
    return FileManager.default.homeDirectoryForCurrentUser.path
}

// MARK: - 配置

struct FTPConfig: Codable {
    var host: String
    var port: Int
    var user: String
    var passObscured: String
    var autoLogin: Bool
    var remember: Bool
    // 菜单栏是否显示 "FTP" 文字；缺省 true
    var showTitle: Bool?
    // 菜单栏是否显示硬盘图标；缺省 true
    var showDiskIcon: Bool?
}

// 通用默认值：不含任何私人连接信息，首次启动由用户自行填写
let defaultHost = ""
let defaultPort = 21
let defaultUser = ""

func configDir() -> URL {
    URL(fileURLWithPath: home()).appendingPathComponent(".config/ftp_mount", isDirectory: true)
}
func configFile() -> URL { configDir().appendingPathComponent("config.json") }
func logFile() -> URL {
    URL(fileURLWithPath: home()).appendingPathComponent(".cache/rclone_ftp_mount.log")
}
func agentFile() -> URL {
    URL(fileURLWithPath: home()).appendingPathComponent("Library/LaunchAgents/com.marvis.ftpmount.plist")
}
let agentLabel = "com.marvis.ftpmount"

func loadConfig() -> FTPConfig? {
    guard let d = try? Data(contentsOf: configFile()) else { return nil }
    return try? JSONDecoder().decode(FTPConfig.self, from: d)
}

func saveConfig(_ cfg: FTPConfig) {
    let dir = configDir()
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
    let enc = JSONEncoder()
    enc.outputFormatting = [.prettyPrinted, .sortedKeys]
    guard let data = try? enc.encode(cfg) else { return }
    try? data.write(to: configFile())
    try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: configFile().path)
}

// MARK: - rclone 相关

/// app 包内置的 rclone：FTP挂载.app/Contents/Resources/bin/rclone
func bundledRclone() -> String? {
    guard let res = Bundle.main.resourcePath else { return nil }
    let p = res + "/bin/rclone"
    return FileManager.default.isExecutableFile(atPath: p) ? p : nil
}

func rclonePath() -> String? {
    let fake = ProcessInfo.processInfo.environment["FTPMOUNT_DEPCHECK_FAKE"] ?? ""
    if fake.split(separator: ",").map(String.init).contains("rclone") { return nil }
    // 整合包优先使用内置 rclone，用户无需自行安装
    if let b = bundledRclone() { return b }
    for p in ["/opt/homebrew/bin/rclone", "/usr/local/bin/rclone",
              "/usr/bin/rclone", "/opt/local/bin/rclone"] {
        if FileManager.default.isExecutableFile(atPath: p) { return p }
    }
    let (code, out) = run("/bin/zsh", ["-lc", "command -v rclone 2>/dev/null"])
    let s = out.trimmingCharacters(in: .whitespacesAndNewlines)
    if code == 0, !s.isEmpty, FileManager.default.isExecutableFile(atPath: s) { return s }
    return nil
}

func rcloneBin() -> String { rclonePath() ?? "/opt/homebrew/bin/rclone" }

func hasMacFUSE() -> Bool {
    let fake = ProcessInfo.processInfo.environment["FTPMOUNT_DEPCHECK_FAKE"] ?? ""
    if fake.split(separator: ",").map(String.init).contains("macfuse") { return false }
    return FileManager.default.isExecutableFile(
        atPath: "/Library/Filesystems/macfuse.fs/Contents/Resources/mount_macfuse")
}

func missingDependencies() -> [String] {
    var m: [String] = []
    if rclonePath() == nil { m.append("rclone") }
    if !hasMacFUSE() { m.append("macFUSE") }
    return m
}

func installCommand(for missing: [String]) -> String {
    var parts: [String] = []
    if missing.contains("rclone") { parts.append("brew install rclone") }
    if missing.contains("macFUSE") { parts.append("brew install --cask macfuse") }
    return parts.joined(separator: " && ")
}

func showDependencyAlert(_ missing: [String]) {
    let cmd = installCommand(for: missing)
    let alert = NSAlert()
    alert.messageText = "缺少运行依赖，暂时无法挂载"
    alert.informativeText = "FTP挂载 依赖以下组件，请先安装：\n\n"
        + missing.map { "· \($0)" }.joined(separator: "\n")
        + "\n\n推荐用 Homebrew 安装：\n\(cmd)"
        + (missing.contains("macFUSE")
           ? "\n\n注意：macFUSE 安装后需在「系统设置 > 隐私与安全性」中允许其系统扩展，并重启电脑后才会生效。"
           : "")
    alert.alertStyle = .warning
    alert.addButton(withTitle: "复制安装命令")
    alert.addButton(withTitle: "在终端中安装")
    alert.addButton(withTitle: "稍后")
    NSApp.setActivationPolicy(.regular)
    NSApp.activate(ignoringOtherApps: true)
    alert.window.level = .floating
    alert.window.center()
    alert.window.orderFrontRegardless()
    let resp = alert.runModal()
    NSApp.setActivationPolicy(.accessory)
    if resp == .alertFirstButtonReturn {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(cmd, forType: .string)
        notify("安装命令已复制到剪贴板，粘贴到终端执行即可")
    } else if resp == .alertSecondButtonReturn {
        let escaped = cmd.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let script = "tell application \"Terminal\" to do script \"\(escaped)\"\n"
            + "tell application \"Terminal\" to activate"
        run("/usr/bin/osascript", ["-e", script])
    }
}

func obscurePassword(_ plain: String) -> String {
    if plain.isEmpty { return "" }
    let (code, out) = run(rcloneBin(), ["obscure", plain])
    let s = out.trimmingCharacters(in: .whitespacesAndNewlines)
    if code == 0 && !s.isEmpty { return s }
    return plain
}

func revealPassword(_ obscured: String) -> String {
    if obscured.isEmpty { return "" }
    let (code, out) = run(rcloneBin(), ["reveal", obscured])
    let s = out.trimmingCharacters(in: .whitespacesAndNewlines)
    if code == 0 && !s.isEmpty { return s }
    return obscured
}

func mountPoint(for cfg: FTPConfig) -> String {
    var safe = cfg.host.replacingOccurrences(of: ".", with: "_")
    safe = safe.replacingOccurrences(of: ":", with: "_")
    safe = safe.replacingOccurrences(of: "/", with: "_")
    if safe.isEmpty { safe = "ftp" }
    return "\(home())/mnt/ftp_\(safe)_\(cfg.port)"
}

func isMounted(_ mp: String) -> Bool {
    let (_, out) = run("/sbin/mount", [])
    for line in out.split(separator: "\n") {
        if line.contains(" on \(mp)") { return true }
    }
    return false
}

func rcloneMountPids(_ mp: String) -> [String] {
    let (_, out) = run("/usr/bin/pgrep", ["-fl", "rclone"])
    var pids: [String] = []
    for line in out.split(separator: "\n") {
        let s = String(line)
        if s.contains("mount") && s.contains(mp) {
            if let pid = s.split(separator: " ").first { pids.append(String(pid)) }
        }
    }
    return pids
}

// 卸载后清空日志：先等日志句柄释放，最多 3 秒
func clearLog() {
    let log = logFile().path
    var i = 0
    while i < 6 {
        let (code, out) = run("/usr/sbin/lsof", ["-t", log])
        if code != 0 || out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { break }
        Thread.sleep(forTimeInterval: 0.5)
        i += 1
    }
    try? "".write(to: logFile(), atomically: false, encoding: .utf8)
}

func notify(_ text: String, title: String = "FTP 挂载") {
    let script = "display notification \(aq(text)) with title \(aq(title))"
    run("/usr/bin/osascript", ["-e", script])
}

// MARK: - 应用代理

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    var statusItem: NSStatusItem!
    var menu: NSMenu!
    var cfg: FTPConfig?
    var busy = false
    var loginShowing = false

    // 菜单项
    var statusLabelItem: NSMenuItem!
    var mountToggleItem: NSMenuItem!
    var openItem: NSMenuItem!
    var autoItem: NSMenuItem!
    var settingsItem: NSMenuItem!
    var showTitleItem: NSMenuItem!
    var showDiskItem: NSMenuItem!
    var titleFallback = true
    var diskFallback = true

    func applicationDidFinishLaunching(_ note: Notification) {
        if let bid = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bid)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if !others.isEmpty {
                NSApp.terminate(nil)
                return
            }
        }

        cfg = loadConfig()
        titleFallback = cfg?.showTitle ?? true
        diskFallback = cfg?.showDiskIcon ?? true
        setupStatusItem()

        let args = CommandLine.arguments

        if args.contains("--check") {
            let m = missingDependencies()
            if m.isEmpty {
                print("OK rclone=\(rclonePath() ?? "") bundled=\(bundledRclone() != nil ? "yes" : "no") macFUSE=ok")
                exit(0)
            } else {
                print("MISSING \(m.joined(separator: ","))")
                exit(2)
            }
        }
        let missing = missingDependencies()
        let silentRun = args.contains("--auto") || args.contains("--mount-once")
            || args.contains("--unmount-once")
        if !missing.isEmpty && !silentRun {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { showDependencyAlert(missing) }
        }
        if args.contains("--mount-once") {
            if let c = cfg { doMount(c) } else { notify("没有已保存的配置") }
            return
        }
        if args.contains("--unmount-once") {
            if let c = cfg { doUnmount(c) } else { notify("没有已保存的配置") }
            return
        }
        if args.contains("--auto") {
            if let c = cfg, c.autoLogin, !isMounted(mountPoint(for: c)) {
                doMount(c, silent: true)
            }
            return
        }

        if let c = cfg {
            if c.autoLogin {
                if !isMounted(mountPoint(for: c)) { doMount(c) }
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                    self.showLogin(prefill: c)
                }
            }
        } else if missing.isEmpty {
            // 缺依赖时先让用户处理依赖，避免配置窗口与依赖提示叠加
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                self.showLogin(prefill: nil)
            }
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { return false }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        debugLog("reopen triggered")
        // 已挂载时再次点击图标（Dock / 访达 / 启动台）应打开挂载点，而不是弹设置窗口
        if let c = cfg {
            let mp = mountPoint(for: c)
            if isMounted(mp) {
                debugLog("reopen -> open mount point \(mp)")
                NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: mp)
                return true
            }
            // 未挂载且开启了自动登录：直接挂载（成功后自动打开挂载点）
            if c.autoLogin {
                debugLog("reopen -> automount \(c.host):\(c.port)")
                doMount(c)
                return true
            }
        }
        debugLog("reopen -> settings")
        showLogin(prefill: cfg)
        return true
    }

    // MARK: 菜单栏

    func setIcon(mounted: Bool) {
        guard let btn = statusItem.button else { return }
        var showTitle = cfg?.showTitle ?? titleFallback
        let showDisk = cfg?.showDiskIcon ?? diskFallback
        // 兜底：文字与硬盘图标都不显示时，菜单栏将没有任何标识，强制保留 "FTP" 文字
        if !showTitle && !showDisk { showTitle = true }
        btn.title = showTitle ? " FTP" : ""
        btn.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        if showDisk {
            let names = mounted
                ? ["externaldrive.fill", "externaldrive"]
                : ["externaldrive", "externaldrive.fill"]
            var img: NSImage? = nil
            for n in names {
                if let i = NSImage(systemSymbolName: n, accessibilityDescription: "FTP 挂载") {
                    i.isTemplate = true
                    img = i
                    break
                }
            }
            btn.image = img
            btn.imagePosition = showTitle ? .imageLeading : .imageOnly
        } else {
            btn.image = nil
            btn.imagePosition = .noImage
        }
    }

    func currentMounted() -> Bool {
        guard let c = cfg else { return false }
        return isMounted(mountPoint(for: c))
    }

    /// 菜单栏项偶发未被系统布局（窗口高度为 0 / 屏幕外）时，重建一次
    func ensureStatusItemVisible(after seconds: Double = 1.5) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            let h = self.statusItem?.button?.window?.frame.height ?? 0
            let o = self.statusItem?.button?.window?.frame.origin ?? .zero
            self.debugLog("statusItemCheck height=\(h) origin=\(o)")
            guard h < 1 else { return }
            if let old = self.statusItem {
                NSStatusBar.system.removeStatusItem(old)
            }
            self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
            self.setIcon(mounted: self.currentMounted())
            self.statusItem.button?.toolTip = "FTP 挂载"
            self.statusItem.menu = self.menu
            let h2 = self.statusItem.button?.window?.frame.height ?? 0
            self.debugLog("statusItemRebuilt height=\(h2)")
        }
    }

    func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        setIcon(mounted: false)
        statusItem.button?.toolTip = "FTP 挂载"

        menu = NSMenu()
        menu.delegate = self

        statusLabelItem = NSMenuItem(title: "未配置", action: nil, keyEquivalent: "")
        statusLabelItem.isEnabled = false
        menu.addItem(statusLabelItem)

        mountToggleItem = NSMenuItem(title: "立即挂载", action: #selector(actionToggleMount), keyEquivalent: "")
        mountToggleItem.target = self
        menu.addItem(mountToggleItem)

        openItem = NSMenuItem(title: "打开挂载点", action: #selector(actionOpenMountPoint), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        menu.addItem(NSMenuItem.separator())

        autoItem = NSMenuItem(title: "自动登录（登录后自动挂载）", action: #selector(actionToggleAuto), keyEquivalent: "")
        autoItem.target = self
        menu.addItem(autoItem)

        settingsItem = NSMenuItem(title: "修改设置（地址/端口/账号/密码）…", action: #selector(actionOpenSettings), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)

        // 菜单栏图标子菜单
        let iconParent = NSMenuItem(title: "菜单栏图标", action: nil, keyEquivalent: "")
        let iconSub = NSMenu()
        showTitleItem = NSMenuItem(title: "显示 “FTP” 文字", action: #selector(actionToggleTitle), keyEquivalent: "")
        showTitleItem.target = self
        iconSub.addItem(showTitleItem)
        showDiskItem = NSMenuItem(title: "显示硬盘图标", action: #selector(actionToggleDisk), keyEquivalent: "")
        showDiskItem.target = self
        iconSub.addItem(showDiskItem)
        iconParent.submenu = iconSub
        menu.addItem(iconParent)

        menu.addItem(NSMenuItem.separator())

        let quit = NSMenuItem(title: "退出（保持挂载）", action: #selector(actionQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
        refreshMenu()
        ensureStatusItemVisible()

        if ProcessInfo.processInfo.environment["FTPMOUNT_DEBUG"] == "2" {
            if let w = statusItem.button?.window {
                debugLog("statusWindow frame=\(w.frame)")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.debugLog("popUpMenu begin")
                self.menu.popUp(positioning: nil, at: NSPoint(x: 0, y: 0), in: self.statusItem.button)
            }
        }
    }

    func menuWillOpen(_ menu: NSMenu) {
        debugLog("menuWillOpen")
        refreshMenu()
    }

    func debugLog(_ s: String) {
        guard ProcessInfo.processInfo.environment["FTPMOUNT_DEBUG"] != nil else { return }
        let line = "\(Date()) \(s)\n"
        let url = URL(fileURLWithPath: "/tmp/ftpmount_debug.log")
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile()
            h.write(line.data(using: .utf8)!)
            try? h.close()
        } else {
            try? line.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    func refreshMenu() {
        guard mountToggleItem != nil else { return }
        showTitleItem?.state = (cfg?.showTitle ?? titleFallback) ? .on : .off
        showDiskItem?.state = (cfg?.showDiskIcon ?? diskFallback) ? .on : .off
        if let c = cfg {
            let mp = mountPoint(for: c)
            let mounted = isMounted(mp)
            statusLabelItem.title = mounted
                ? "已挂载 \(c.user)@\(c.host):\(c.port)"
                : "未挂载 \(c.user)@\(c.host):\(c.port)"
            mountToggleItem.title = mounted ? "卸载" : "立即挂载"
            openItem.isHidden = !mounted
            autoItem.state = c.autoLogin ? .on : .off
            setIcon(mounted: mounted)
            statusItem.button?.appearsDisabled = false
            statusItem.button?.toolTip = mounted
                ? "FTP 已挂载：\(c.host):\(c.port)"
                : "FTP 未挂载：\(c.host):\(c.port)"
        } else {
            statusLabelItem.title = "尚未配置"
            mountToggleItem.title = "立即挂载"
            mountToggleItem.isEnabled = false
            openItem.isHidden = true
            autoItem.state = .off
            statusItem.button?.appearsDisabled = true
        }
    }

    // MARK: 动作

    @objc func actionToggleMount() {
        guard let c = cfg else { showLogin(prefill: nil); return }
        if isMounted(mountPoint(for: c)) { doUnmount(c) } else { doMount(c) }
    }

    @objc func actionOpenMountPoint() {
        guard let c = cfg else { return }
        let mp = mountPoint(for: c)
        if !isMounted(mp) { notify("尚未挂载"); return }
        NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: mp)
    }

    @objc func actionToggleAuto() {
        guard var c = cfg else { showLogin(prefill: nil); return }
        c.autoLogin.toggle()
        cfg = c
        saveConfig(c)
        if c.autoLogin {
            installAgent()
            notify(c.autoLogin ? "已开启自动登录：登录 Mac 后自动挂载" : "")
        } else {
            removeAgent()
            notify("已关闭自动登录")
        }
        refreshMenu()
    }

    @objc func actionOpenSettings() { showLogin(prefill: cfg) }

    // MARK: 菜单栏图标

    @objc func actionToggleTitle() {
        let cur = cfg?.showTitle ?? titleFallback
        let next = !cur
        let showDisk = cfg?.showDiskIcon ?? diskFallback
        if !next && !showDisk {
            notify("文字与硬盘图标不能同时关闭，已保留 “FTP” 文字")
            refreshMenu()
            return
        }
        titleFallback = next
        if var c = cfg { c.showTitle = next; cfg = c; saveConfig(c) }
        refreshMenu()
        notify(next ? "菜单栏显示 “FTP” 文字" : "菜单栏隐藏 “FTP” 文字")
    }

    @objc func actionToggleDisk() {
        let cur = cfg?.showDiskIcon ?? diskFallback
        let next = !cur
        let showTitle = cfg?.showTitle ?? titleFallback
        if !next && !showTitle {
            notify("文字与硬盘图标不能同时关闭，已保留硬盘图标")
            refreshMenu()
            return
        }
        diskFallback = next
        if var c = cfg { c.showDiskIcon = next; cfg = c; saveConfig(c) }
        refreshMenu()
        notify(next ? "菜单栏显示硬盘图标" : "菜单栏隐藏硬盘图标")
    }

    @objc func actionQuit() { NSApp.terminate(nil) }

    // MARK: 挂载 / 卸载

    func doMount(_ c: FTPConfig, silent: Bool = false) {
        if busy { return }
        if rclonePath() == nil {
            if !silent {
                notify("未检测到 rclone，请先安装：brew install rclone")
                showDependencyAlert(["rclone"])
            }
            return
        }
        if !hasMacFUSE() {
            if !silent {
                notify("未检测到 macFUSE，请先安装并批准系统扩展")
                showDependencyAlert(["macFUSE"])
            }
            return
        }
        busy = true
        let mp = mountPoint(for: c)
        let log = logFile().path
        let bin = rcloneBin()

        try? FileManager.default.createDirectory(
            at: URL(fileURLWithPath: mp), withIntermediateDirectories: true)
        // 新版 macOS 默认没有 ~/.cache，日志目录不存在会导致重定向失败、rclone 起不来
        try? FileManager.default.createDirectory(
            at: logFile().deletingLastPathComponent(), withIntermediateDirectories: true)

        let cmd = "nohup \(hq(bin)) mount :ftp: \(hq(mp))"
            + " --ftp-host \(hq(c.host))"
            + " --ftp-port \(c.port)"
            + " --ftp-user \(hq(c.user))"
            + " --ftp-pass \(hq(c.passObscured))"
            + " --vfs-cache-mode minimal"
            + " --buffer-size 256M"
            + " --vfs-read-chunk-size 128M"
            + " --vfs-read-chunk-size-limit 1G"
            + " --option iosize=1M"
            + " --timeout 15s"
            + " --contimeout 5s"
            + " --daemon-timeout 20s"
            + " -v >> \(hq(log)) 2>&1 &"

        let script = "export PATH=\"/opt/homebrew/bin:/usr/local/bin:$PATH\"\n: > \(hq(log))\n" + cmd
        run("/bin/zsh", ["-c", script])

        DispatchQueue.global().async {
            var ok = false
            for _ in 0..<30 {
                if isMounted(mp) { ok = true; break }
                Thread.sleep(forTimeInterval: 0.5)
            }
            DispatchQueue.main.async {
                self.busy = false
                self.refreshMenu()
                if ok {
                    notify("已挂载到 \(mp)")
                    NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: mp)
                } else {
                    notify("挂载失败，请检查地址/端口/账号/密码（日志 ~/.cache/rclone_ftp_mount.log）")
                }
            }
        }
    }

    func doUnmount(_ c: FTPConfig) {
        if busy { return }
        busy = true
        let mp = mountPoint(for: c)
        DispatchQueue.global().async {
            let (code, out) = run("/sbin/umount", [mp])
            Thread.sleep(forTimeInterval: 1.0)
            if code == 0 {
                clearLog()
                DispatchQueue.main.async {
                    self.busy = false
                    self.refreshMenu()
                    notify("已卸载 \(mp)")
                }
            } else {
                DispatchQueue.main.async {
                    self.busy = false
                    self.refreshMenu()
                    notify("卸载失败：\(out.trimmingCharacters(in: .whitespacesAndNewlines))")
                }
            }
        }
    }

    // MARK: 登录窗口

    func showLogin(prefill: FTPConfig?) {
        debugLog("showLogin called, loginShowing=\(loginShowing)")
        if loginShowing { return }
        loginShowing = true
        NSApp.activate(ignoringOtherApps: true)

        let alert = NSAlert()
        alert.messageText = prefill == nil ? "FTP 连接设置" : "修改 FTP 连接设置"
        alert.informativeText = (prefill == nil
            ? "首次使用：填写你自己的 FTP / NAS 服务器信息。\n"
            : "")
            + "勾选「记住当前选项」会保存到 ~/.config/ftp_mount/config.json（密码经 rclone obscure 处理）。"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "保存并挂载")
        alert.addButton(withTitle: "取消")

        let W: CGFloat = 400
        let accessory = NSView(frame: NSRect(x: 0, y: 0, width: W, height: 196))
        let labelW: CGFloat = 74
        let fieldX: CGFloat = 82
        let fieldW = W - fieldX

        func makeLabel(_ t: String, _ y: CGFloat) -> NSTextField {
            let l = NSTextField(labelWithString: t)
            l.alignment = .right
            l.frame = NSRect(x: 0, y: y + 3, width: labelW, height: 18)
            l.font = NSFont.systemFont(ofSize: 13)
            return l
        }
        func makeField(_ v: String, _ y: CGFloat, secure: Bool = false) -> NSTextField {
            let f: NSTextField = secure ? NSSecureTextField() : NSTextField()
            f.frame = NSRect(x: fieldX, y: y, width: fieldW, height: 24)
            f.stringValue = v
            f.font = NSFont.systemFont(ofSize: 13)
            f.isBezeled = true
            f.bezelStyle = .roundedBezel
            return f
        }

        let hostField = makeField(prefill?.host ?? defaultHost, 158)
        let portField = makeField(String(prefill?.port ?? defaultPort), 122)
        let userField = makeField(prefill?.user ?? defaultUser, 86)
        let passField = makeField(prefill.map { revealPassword($0.passObscured) } ?? "", 50, secure: true)

        hostField.placeholderString = "如 10.0.0.10 或 nas.local"
        portField.placeholderString = "21"
        userField.placeholderString = "如 ftpuser"
        passField.placeholderString = "没有密码可留空"

        accessory.addSubview(makeLabel("地址", 158))
        accessory.addSubview(makeLabel("端口", 122))
        accessory.addSubview(makeLabel("用户名", 86))
        accessory.addSubview(makeLabel("密码", 50))
        accessory.addSubview(hostField)
        accessory.addSubview(portField)
        accessory.addSubview(userField)
        accessory.addSubview(passField)

        let rememberBox = NSButton(checkboxWithTitle: "记住当前选项", target: nil, action: nil)
        rememberBox.frame = NSRect(x: fieldX, y: 22, width: 180, height: 20)
        rememberBox.state = (prefill?.remember ?? true) ? .on : .off
        rememberBox.font = NSFont.systemFont(ofSize: 13)

        let autoBox = NSButton(checkboxWithTitle: "自动登录（登录 Mac 后自动挂载）", target: nil, action: nil)
        autoBox.frame = NSRect(x: fieldX + 180, y: 22, width: 220, height: 20)
        autoBox.state = (prefill?.autoLogin ?? false) ? .on : .off
        autoBox.font = NSFont.systemFont(ofSize: 12)

        let hint = NSTextField(labelWithString: "挂载点：\(prefill.map { mountPoint(for: $0) } ?? "~/mnt/ftp_<地址>_<端口>")")
        hint.frame = NSRect(x: 0, y: 0, width: W, height: 16)
        hint.font = NSFont.systemFont(ofSize: 11)
        hint.textColor = .secondaryLabelColor

        accessory.addSubview(rememberBox)
        accessory.addSubview(autoBox)
        accessory.addSubview(hint)
        alert.accessoryView = accessory
        alert.window.level = .floating

        // 不再切换 activationPolicy：accessory → regular → accessory 会让系统菜单栏
        // 反复重排（并临时插入 Dock 图标），表现为顶部图标"跳动"。
        // 只激活应用并把窗口置顶，保持菜单栏布局稳定。
        NSApp.activate(ignoringOtherApps: true)
        alert.window.center()
        alert.window.orderFrontRegardless()
        alert.window.makeKey()
        let probe = Timer(timeInterval: 0.6, repeats: false) { [weak self] _ in
            self?.debugLog("loginWindow active=\(NSApp.isActive) key=\(alert.window.isKeyWindow) visible=\(alert.window.isVisible)")
        }
        RunLoop.main.add(probe, forMode: .common)

        let resp = alert.runModal()
        loginShowing = false

        if resp != .alertFirstButtonReturn { return }

        let host = hostField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let user = userField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let portText = portField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let port = Int(portText) ?? 0

        guard !host.isEmpty, !user.isEmpty, port > 0, port < 65536 else {
            notify("地址/用户名不能为空，端口必须是 1-65535 的数字")
            return
        }

        let plain = passField.stringValue
        var obscured: String = ""
        if let old = prefill, revealPassword(old.passObscured) == plain {
            obscured = old.passObscured
        } else {
            obscured = obscurePassword(plain)
        }

        let newCfg = FTPConfig(host: host, port: port, user: user,
                               passObscured: obscured,
                               autoLogin: autoBox.state == .on,
                               remember: rememberBox.state == .on,
                               showTitle: cfg?.showTitle ?? titleFallback,
                               showDiskIcon: cfg?.showDiskIcon ?? diskFallback)

        let oldCfg = cfg
        cfg = newCfg

        if newCfg.remember {
            saveConfig(newCfg)
        } else {
            try? FileManager.default.removeItem(at: configFile())
        }

        if newCfg.autoLogin {
            installAgent()
        } else {
            removeAgent()
        }

        if let old = oldCfg, isMounted(mountPoint(for: old)) {
            doUnmount(old, thenMount: newCfg)
        } else {
            doMount(newCfg)
        }

        refreshMenu()
    }

    func doUnmount(_ c: FTPConfig, thenMount next: FTPConfig) {
        let mp = mountPoint(for: c)
        run("/sbin/umount", [mp])
        Thread.sleep(forTimeInterval: 1.0)
        clearLog()
        doMount(next)
    }

    // MARK: LaunchAgent

    func installAgent() {
        let bin = Bundle.main.executablePath ?? ""
        let dict: [String: Any] = [
            "Label": agentLabel,
            "ProgramArguments": [bin, "--auto"],
            "RunAtLoad": true,
            "ProcessType": "Interactive",
            "StandardOutPath": "\(home())/.cache/ftp_mount_agent.log",
            "StandardErrorPath": "\(home())/.cache/ftp_mount_agent.log"
        ]
        let url = agentFile()
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0) {
            try? data.write(to: url)
        }
    }

    func removeAgent() {
        try? FileManager.default.removeItem(at: agentFile())
    }
}

// MARK: - 启动

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
