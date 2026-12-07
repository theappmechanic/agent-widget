import AppKit
import SwiftUI
import ServiceManagement

final class WidgetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    let demoLive = CommandLine.arguments.contains("--demo-live")
    lazy var demo = demoLive || CommandLine.arguments.contains("--demo")
    lazy var store = AgentStore(demo: demo)
    let settings = WidgetSettings()
    var panel: WidgetPanel!
    var statusItem: NSStatusItem!
    private var anchor: NSPoint?
    private var countObserver: Any?
    private var wasActive = false
    private var wasListed = false
    /// True once you drag the panel somewhere yourself; until then it follows the screen your mouse is on.
    private var userPlaced: Bool {
        get { UserDefaults.standard.bool(forKey: "userPlaced") }
        set { UserDefaults.standard.set(newValue, forKey: "userPlaced") }
    }
    private var hideWork: DispatchWorkItem?
    private var autoHide: Bool {
        get { UserDefaults.standard.object(forKey: "autoHide") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "autoHide") }
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.setActivationPolicy(.accessory)
        buildPanel()
        buildStatusItem()
        settings.onChange = { [weak self] in self?.applyLevel(); self?.rebuildMenu() }
        settings.onQuit = { NSApp.terminate(nil) }
        store.start()
        countObserver = store.$agents.sink { [weak self] _ in
            DispatchQueue.main.async { self?.updateStatusTitle(); self?.autoShowHide() }
        }
    }

    // MARK: panel

    private func buildPanel() {
        let host = NSHostingController(rootView: WidgetView(store: store, settings: settings))
        host.sizingOptions = [.preferredContentSize]
        panel = WidgetPanel(contentRect: NSRect(x: 0, y: 0, width: 344, height: 200),
                            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
                            backing: .buffered, defer: false)
        panel.contentViewController = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        applyLevel()

        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let saved = UserDefaults.standard.string(forKey: "topLeft").map(NSPointFromString)
        let start = (userPlaced ? saved : nil).flatMap { p in NSScreen.screens.contains { $0.frame.contains(p) } ? p : nil }
            ?? topRight(of: mouseScreen())
        _ = screen
        anchor = start
        panel.setFrameTopLeftPoint(start)
        if !autoHide || demo { panel.orderFrontRegardless() }
        if demoLive { store.playScript() }

        // Grow and shrink downward from a fixed top edge; remember where it was dragged.
        NotificationCenter.default.addObserver(forName: NSWindow.didResizeNotification, object: panel, queue: .main) { [weak self] _ in
            guard let self, let a = self.anchor else { return }
            let tl = NSPoint(x: self.panel.frame.minX, y: self.panel.frame.maxY)
            if tl != a { self.panel.setFrameTopLeftPoint(a) }
        }
        NotificationCenter.default.addObserver(forName: NSWindow.didMoveNotification, object: panel, queue: .main) { [weak self] _ in
            guard let self else { return }
            let tl = NSPoint(x: self.panel.frame.minX, y: self.panel.frame.maxY)
            self.anchor = tl
            UserDefaults.standard.set(NSStringFromPoint(tl), forKey: "topLeft")
            if NSEvent.pressedMouseButtons & 1 != 0 { self.userPlaced = true }
        }
    }

    private func mouseScreen() -> NSScreen? {
        let m = NSEvent.mouseLocation
        return NSScreen.screens.first { $0.frame.contains(m) } ?? NSScreen.main
    }

    private func topRight(of screen: NSScreen?) -> NSPoint {
        let f = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSPoint(x: f.maxX - 344 - 24, y: f.maxY - 24)
    }

    /// Before appearing: follow the mouse's screen unless you placed it, and never open off-screen.
    private func placeForShow() {
        if let a = anchor, userPlaced, NSScreen.screens.contains(where: { $0.frame.contains(a) }) { return }
        let p = topRight(of: mouseScreen())
        anchor = p
        panel.setFrameTopLeftPoint(p)
    }

    private func applyLevel() {
        if settings.keepOnTop {
            panel.level = .floating
        } else {
            panel.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        }
    }

    // MARK: menu bar

    private func buildStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        drawStatusIcon()
        statusItem.button?.imagePosition = .imageLeading
        rebuildMenu()
        updateStatusTitle()
    }

    /// Shows the panel when an agent starts working. It stays while anything is listed, running or done,
    /// and hides 8 seconds after the list is empty (everything cleared).
    private func autoShowHide() {
        let active = store.activeCount > 0
        let listed = !store.agents.isEmpty
        defer { wasActive = active; wasListed = listed }
        guard autoHide, !demo else { return }
        if listed {
            hideWork?.cancel(); hideWork = nil
            if (active && !wasActive) || !wasListed {
                if !panel.isVisible { placeForShow(); panel.orderFrontRegardless(); rebuildMenu() }
            }
        } else if hideWork == nil && panel.isVisible {
            let work = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.hideWork = nil
                if self.store.agents.isEmpty { self.panel.orderOut(nil); self.rebuildMenu() }
            }
            hideWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 8, execute: work)
        }
    }

    private var iconTimer: Timer?

    /// Menu bar robot: still when nothing runs; while agents work it bobs, blinks and its antenna pulses.
    private func updateStatusTitle() {
        let n = store.activeCount
        statusItem.button?.title = n > 0 ? " \(n)" : ""
        drawStatusIcon()
        if n > 0, iconTimer == nil {
            iconTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 15, repeats: true) { [weak self] _ in self?.drawStatusIcon() }
        } else if n == 0 {
            iconTimer?.invalidate(); iconTimer = nil
        }
    }

    private func drawStatusIcon() {
        let n = store.activeCount
        let t = Date().timeIntervalSinceReferenceDate
        let live = n > 0
        if let img = MainActor.assumeIsolated({ ColourIcon.image(crowd: n > 1, t: t, working: live) }) {
            statusItem.button?.image = img
            return
        }
        statusItem.button?.image = RobotIcon.image(crowd: n > 1,
                                                   bounce: live ? abs(sin(.pi * 1.6 * t)) * 1.4 : 0,
                                                   eyes: live ? BotMotion.blink(t, seed: 7) : 1,
                                                   glow: live ? 0.5 + 0.5 * sin(2 * .pi * 1.6 * t) : 0)
    }


    private func rebuildMenu() {
        let menu = NSMenu()
        let show = NSMenuItem(title: panel.isVisible ? "Hide widget" : "Show widget", action: #selector(toggleWidget), keyEquivalent: "")
        show.target = self
        menu.addItem(show)
        let auto = NSMenuItem(title: "Hide when the list is empty", action: #selector(toggleAutoHide), keyEquivalent: "")
        auto.target = self
        auto.state = autoHide ? .on : .off
        menu.addItem(auto)
        let top = NSMenuItem(title: "Keep on top", action: #selector(toggleTop), keyEquivalent: "")
        top.target = self
        top.state = settings.keepOnTop ? .on : .off
        menu.addItem(top)
        let login = NSMenuItem(title: "Open at login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        let charItem = NSMenuItem(title: "Characters", action: nil, keyEquivalent: "")
        let charMenu = NSMenu()
        let current = CharacterKind.current.rawValue
        for kind in CharacterKind.allCases {
            let item = NSMenuItem(title: kind.title, action: #selector(chooseCharacter(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = kind.rawValue
            item.state = current == kind.rawValue ? .on : .off
            charMenu.addItem(item)
        }
        charItem.submenu = charMenu
        menu.addItem(charItem)
        menu.addItem(.separator())
        let clear = NSMenuItem(title: "Clear completed", action: #selector(clearCompleted), keyEquivalent: "")
        clear.target = self
        menu.addItem(clear)
        let reset = NSMenuItem(title: "Move here (top right of this screen)", action: #selector(resetPosition), keyEquivalent: "")
        reset.target = self
        menu.addItem(reset)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Agent Widget", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        statusItem.menu = menu
    }

    @objc private func toggleWidget() {
        if panel.isVisible { panel.orderOut(nil) } else { placeForShow(); panel.orderFrontRegardless() }
        rebuildMenu()
    }

    @objc private func clearCompleted() { store.clearCompleted() }

    @objc private func chooseCharacter(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String else { return }
        UserDefaults.standard.set(raw, forKey: CharacterKind.key)
        drawStatusIcon()
        rebuildMenu()
    }

    @objc private func toggleAutoHide() {
        autoHide.toggle()
        if autoHide && store.agents.isEmpty { panel.orderOut(nil) }
        if !autoHide { panel.orderFrontRegardless() }
        rebuildMenu()
    }

    @objc private func toggleTop() { settings.keepOnTop.toggle() }

    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            NSLog("Agent Widget: login item change failed: \(error)")
        }
        rebuildMenu()
    }

    @objc private func resetPosition() {
        userPlaced = false
        let p = topRight(of: mouseScreen())
        anchor = p
        panel.setFrameTopLeftPoint(p)
        panel.orderFrontRegardless()
        rebuildMenu()
    }
}

// MARK: - Snapshot mode: AgentWidget --snapshot <dir> [--demo]

@MainActor
func snapshot(to dir: String, demo: Bool) {
    let store = AgentStore(demo: demo)
    if !demo { store.refreshNow(); RunLoop.main.run(until: Date().addingTimeInterval(0.3)) }
    let settings = WidgetSettings()
    let expandTargets: [(String, String?)] = [("collapsed", nil)]
        + store.agents.prefix(4).enumerated().map { ("expanded-\($0.offset + 1)", $0.element.id) }
    for crowd in [false, true] {
        let icon = RobotIcon.image(crowd: crowd)
        let big = NSImage(size: NSSize(width: icon.size.width * 6, height: icon.size.height * 6), flipped: false) { r in
            icon.draw(in: r); return true
        }
        if let t = big.tiffRepresentation, let rep = NSBitmapImageRep(data: t),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: "\(dir)/menubar-\(crowd ? "crowd" : "one").png"))
        }
    }
    for (crowd, working) in [(false, false), (false, true), (true, true)] {
        if let icon = ColourIcon.image(crowd: crowd, t: 1000.3, working: working),
           let t = icon.tiffRepresentation, let rep = NSBitmapImageRep(data: t),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: "\(dir)/menubar-colour-\(crowd ? "crowd" : "one")\(working ? "-working" : "").png"))
        }
    }
    for scheme in [ColorScheme.light, .dark] {
        for (name, id) in expandTargets {
            store.expandedID = id
            let view = WidgetView(store: store, settings: settings, solidBackground: true)
                .environment(\.colorScheme, scheme)
                .padding(20)
                .background(scheme == .dark ? Color(white: 0.05) : Color(white: 0.82))
            let r = ImageRenderer(content: view)
            r.scale = 2
            guard let img = r.nsImage, let tiff = img.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { continue }
            let path = "\(dir)/\(scheme == .dark ? "dark" : "light")-\(name).png"
            try? png.write(to: URL(fileURLWithPath: path))
            print(path)
        }
    }
}

// MARK: - Demo film: AgentWidget --film <dir> [--dark] [--fps N] [--scale S]
// Renders the scripted demo (DemoScript) as numbered PNG frames: a menu bar with the robot icon
// over a desktop, the panel below it. ffmpeg turns them into the README video / GIF.

@MainActor
func film(to dir: String, dark: Bool, fps: Double, scale: CGFloat) {
    let store = AgentStore(demo: true)
    let settings = WidgetSettings()
    let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
    let frames = Int((DemoScript.length) * fps)
    for f in 0..<frames {
        let t = Double(f) / fps
        store.showScript(at: t, start: start)
        let clock = start.timeIntervalSinceReferenceDate + t
        let n = store.activeCount
        let icon = ColourIcon.image(crowd: n > 1, t: clock, working: n > 0) ?? RobotIcon.image(crowd: n > 1)
        let ink: Color = dark ? .white : .black
        let view = ZStack(alignment: .topTrailing) {
            LinearGradient(colors: dark ? [Color(red: 0.10, green: 0.11, blue: 0.20), Color(red: 0.23, green: 0.13, blue: 0.24)]
                                        : [Color(red: 0.80, green: 0.86, blue: 0.97), Color(red: 0.98, green: 0.86, blue: 0.80)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(alignment: .trailing, spacing: 10) {
                HStack(spacing: 14) {
                    Text("Agent Widget").font(.system(size: 13, weight: .bold))
                    Spacer()
                    HStack(spacing: 2) {
                        Image(nsImage: icon)
                        if n > 0 { Text("\(n)").font(.system(size: 13, weight: .medium)).monospacedDigit() }
                    }
                    Image(systemName: "wifi").font(.system(size: 13, weight: .medium))
                    Text("Tue 9:41").font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(ink)
                .padding(.horizontal, 14)
                .frame(height: 26)
                .background(dark ? Color.black.opacity(0.35) : Color.white.opacity(0.45))
                WidgetView(store: store, settings: settings, solidBackground: true)
                    .padding(.trailing, 14)
            }
        }
        .frame(width: 520, height: 760, alignment: .top)
        .environment(\.colorScheme, dark ? .dark : .light)
        .environment(\.botClock, clock)
        let r = ImageRenderer(content: view)
        r.scale = scale
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { continue }
        try? png.write(to: URL(fileURLWithPath: String(format: "%@/f%05d.png", dir, f)))
    }
    print("\(frames) frames in \(dir)")
}

// MARK: - Variations sheet: AgentWidget --variations <dir>

@MainActor
func variations(to dir: String) {
    struct Sheet: View {
        var dark: Bool
        func cell(_ p: Provider, _ v: Int, _ head: AvatarStyle.Head, _ face: AvatarStyle.Face = .none, box: Bool) -> some View {
            var s = AvatarStyle(head: head, face: face, eyes: .round); s.look = v
            let pal = BotPalette.variants(p)[v % 8]
            return Group {
                if box { BoxBotView(palette: pal, provider: p, style: s) } else { BotView(palette: pal, style: s) }
            }.frame(width: 84, height: 84)
        }
        func name(_ p: Provider) -> some View {
            Text(p == .claude ? "Claude" : p == .gpt ? "GPT" : "Grok").font(.system(size: 13, weight: .semibold)).frame(width: 60, alignment: .leading)
        }
        var body: some View {
            VStack(alignment: .leading, spacing: 14) {
                ForEach([true, false], id: \.self) { box in
                    Text(box ? "Mochi (Classic): 8 colours per provider" : "Nori (Modern): 8 colours per provider").font(.system(size: 18, weight: .bold))
                    ForEach([Provider.claude, .gpt, .grok], id: \.self) { p in
                        HStack(spacing: 6) { name(p); ForEach(0..<8, id: \.self) { v in cell(p, v, .none, box: box) } }
                    }
                    Text("Hats and headphones").font(.system(size: 15, weight: .bold)).padding(.top, 4)
                    HStack(spacing: 6) { name(.claude); ForEach(Array(AvatarStyle.Head.allCases.dropFirst().enumerated()), id: \.offset) { i, h in cell(.claude, i % 8, h, box: box) } }
                    Text("Face items").font(.system(size: 15, weight: .bold)).padding(.top, 4)
                    HStack(spacing: 6) { name(.gpt); ForEach(Array(AvatarStyle.Face.allCases.dropFirst().enumerated()), id: \.offset) { i, f in cell(.gpt, i, .none, f, box: box) } }
                    HStack(spacing: 6) {   // the same items on dark screens
                        name(.claude)
                        ForEach(Array(AvatarStyle.Face.allCases.dropFirst().enumerated()), id: \.offset) { _, f in cell(.claude, 3, .none, f, box: box) }
                        ForEach(Array(AvatarStyle.Face.allCases.dropFirst().enumerated()), id: \.offset) { _, f in cell(.grok, 2, .none, f, box: box) }
                    }
                }
            }
            .padding(24)
            .foregroundStyle(dark ? Color.white : Color.black)
            .background(dark ? Color(white: 0.11) : Color(white: 0.96))
            .environment(\.colorScheme, dark ? .dark : .light)
        }
    }
    for dark in [false, true] {
        let r = ImageRenderer(content: Sheet(dark: dark))
        r.scale = 2
        if let img = r.nsImage, let t = img.tiffRepresentation, let rep = NSBitmapImageRep(data: t),
           let png = rep.representation(using: .png, properties: [:]) {
            let path = "\(dir)/robot-variations-\(dark ? "dark" : "light").png"
            try? png.write(to: URL(fileURLWithPath: path)); print(path)
        }
    }
}

// MARK: - App icon: AgentWidget --app-icon <dir>
// Draws Mochi on a rounded tile at every size macOS wants, into <dir>/AppIcon.iconset (run iconutil on it).
@MainActor
func appIcon(to dir: String) {
    struct Tile: View {
        var body: some View {
            let pal = BotPalette.variants(.claude)[0]
            var st = AvatarStyle(head: .none, face: .none, eyes: .round); st.look = 0
            return ZStack {
                RoundedRectangle(cornerRadius: 185, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.99, green: 0.96, blue: 0.91), Color(red: 0.95, green: 0.89, blue: 0.80)],
                                         startPoint: .top, endPoint: .bottom))
                    .frame(width: 824, height: 824)
                    .shadow(color: .black.opacity(0.28), radius: 14, y: 10)
                BoxBotView(palette: pal, provider: .claude, style: st)
                    .frame(width: 700, height: 700).offset(y: -18)
            }
            .frame(width: 1024, height: 1024)
        }
    }
    let set = "\(dir)/AppIcon.iconset"
    try? FileManager.default.createDirectory(atPath: set, withIntermediateDirectories: true)
    for (pt, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
        let r = ImageRenderer(content: Tile())
        r.scale = CGFloat(pt * scale) / 1024
        guard let img = r.nsImage, let tiff = img.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) else { continue }
        let path = "\(set)/icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"
        try? png.write(to: URL(fileURLWithPath: path)); print(path)
    }
}
if let i = CommandLine.arguments.firstIndex(of: "--app-icon"), i + 1 < CommandLine.arguments.count {
    _ = NSApplication.shared
    MainActor.assumeIsolated { appIcon(to: CommandLine.arguments[i + 1]) }
    exit(0)
}

let args = CommandLine.arguments
// AgentWidget --ask: Claude Code's PermissionRequest hook (see Asks.swift).
if args.contains("--ask") { Asks.runHook() }
if let i = args.firstIndex(of: "--variations"), i + 1 < args.count {
    _ = NSApplication.shared
    MainActor.assumeIsolated { variations(to: args[i + 1]) }
    exit(0)
}
if let i = args.firstIndex(of: "--film"), i + 1 < args.count {
    _ = NSApplication.shared
    func opt(_ k: String) -> Double? { args.firstIndex(of: k).flatMap { $0 + 1 < args.count ? Double(args[$0 + 1]) : nil } }
    MainActor.assumeIsolated { film(to: args[i + 1], dark: args.contains("--dark"), fps: opt("--fps") ?? 30, scale: CGFloat(opt("--scale") ?? 2)) }
    exit(0)
}
if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
    _ = NSApplication.shared
    MainActor.assumeIsolated { snapshot(to: args[i + 1], demo: args.contains("--demo")) }
    exit(0)
}

// AgentWidget --trace-state <transcript.jsonl>: feeds the transcript in one line at a time and prints the
// state after each line, to check how a session is read (a quick test without the panel).
if let i = args.firstIndex(of: "--trace-state"), i + 1 < args.count {
    let lines = (try? String(contentsOfFile: args[i + 1], encoding: .utf8))?.split(separator: "\n") ?? []
    let tmp = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("trace-\(getpid()).jsonl")
    FileManager.default.createFile(atPath: tmp.path, contents: nil)
    let t = Transcript(url: tmp)
    let h = try! FileHandle(forWritingTo: tmp)
    for (n, line) in lines.enumerated() {
        h.seekToEndOfFile(); h.write(Data((line + "\n").utf8))
        t.update()
        let done = t.todos.filter { $0.status == .completed }.count
        print("\(n + 1)\t\(t.state.label)" + (t.todos.isEmpty ? "" : "\ttasks \(done)/\(t.todos.count)"))
    }
    try? FileManager.default.removeItem(at: tmp)
    exit(0)
}
// AgentWidget --reactions <dir>: every reaction on both robots, as a PNG to check by eye.
if let i = args.firstIndex(of: "--reactions"), i + 1 < args.count {
    _ = NSApplication.shared
    MainActor.assumeIsolated {
        struct Sheet: View {
            let t0 = 1000.0
            typealias Case = (String, AgentState, BotActivity, Double)   // label, state, activity, seconds in
            var cases: [Case] { [
                ("New prompt", .thinking, .none, 0.35), ("Reads a file", .running, .reading, 3.2),
                ("Thinks", .thinking, .none, 2.0), ("Runs a command", .running, .command, 2.0),
                ("Asks you", .needsYou, .none, 2.0), ("Step failed", .running, .failed(at: 1000 + 1.9), 2.0),
                ("Finishes", .done, .none, 0.45), ("Asleep", .idle, .none, 2.0),
            ] }
            func bot(_ box: Bool, _ c: Case) -> some View {
                let t = t0 + c.3
                var st = AvatarStyle(head: .none, face: .none, eyes: .round); st.look = 0
                let pose = BotMotion.pose(t: t, state: c.1, since: t0, born: 0, seed: 3, activity: c.2)
                let pal = BotPalette.variants(.claude)[0]
                return Group {
                    if box { BoxBotView(palette: pal, provider: .claude, style: st, pose: pose) }
                    else { BotView(palette: pal, style: st, pose: pose) }
                }.frame(width: 110, height: 110)
            }
            var body: some View {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach([true, false], id: \.self) { box in
                        HStack(spacing: 10) {
                            ForEach(Array(cases.enumerated()), id: \.offset) { _, c in
                                VStack(spacing: 4) { bot(box, c); Text(c.0).font(.system(size: 11)) }
                            }
                        }
                    }
                }.padding(20).background(Color(white: 0.96)).foregroundStyle(.black)
            }
        }
        let r = ImageRenderer(content: Sheet()); r.scale = 2
        if let img = r.nsImage, let t = img.tiffRepresentation, let rep = NSBitmapImageRep(data: t),
           let png = rep.representation(using: .png, properties: [:]) {
            let path = "\(args[i + 1])/reactions.png"; try? png.write(to: URL(fileURLWithPath: path)); print(path)
        }
    }
    exit(0)
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
