import Foundation
import SwiftUI

/// Scans ~/.claude/projects once a second and turns recent transcripts into agents.
final class AgentStore: ObservableObject {
    @Published private(set) var agents: [Agent] = []
    @Published var expandedID: String?
    private(set) var styles: [String: AvatarStyle] = [:]

    /// Looks given out before, so an agent wears the same hat and colours after a restart.
    /// Stored as id -> [head, face, eyes, look, last seen]; kept for a week.
    private var savedStyles: [String: (style: AvatarStyle, seen: Double)] = {
        let raw = UserDefaults.standard.dictionary(forKey: "styles") as? [String: [Double]] ?? [:]
        let cutoff = Date().timeIntervalSince1970 - 7 * 24 * 3600
        var out: [String: (style: AvatarStyle, seen: Double)] = [:]
        for (id, v) in raw where v.count == 5 && v[4] > cutoff {
            guard let h = AvatarStyle.Head(rawValue: Int(v[0])), let f = AvatarStyle.Face(rawValue: Int(v[1])),
                  let e = AvatarStyle.Eyes(rawValue: Int(v[2])) else { continue }
            var st = AvatarStyle(head: h, face: f, eyes: e); st.look = Int(v[3])
            out[id] = (st, v[4])
        }
        return out
    }()

    private func saveStyles(_ ids: [String]) {
        let now = Date().timeIntervalSince1970
        for id in ids { if let st = styles[id] { savedStyles[id] = (st, now) } }
        let raw = savedStyles.mapValues { [Double($0.style.head.rawValue), Double($0.style.face.rawValue),
                                           Double($0.style.eyes.rawValue), Double($0.style.look), $0.seen] }
        UserDefaults.standard.set(raw, forKey: "styles")
    }

    private let root: URL
    private let queue = DispatchQueue(label: "agent-widget.scan", qos: .utility)
    private var transcripts: [String: Transcript] = [:]
    private var firstSeen: [String: Date] = [:]
    /// Agents seen working while the app runs. They stay on the widget after finishing until cleared.
    /// Touched only on the scan queue.
    private var seenActive = Set<String>()
    private var timer: Timer?
    private let demo: Bool

    /// How long a finished main session stays on the widget.
    static let keepDone: TimeInterval = 20 * 60
    /// How long a finished subagent stays on the widget.
    static let keepFinishedSubagent: TimeInterval = 3 * 60

    init(demo: Bool = false) {
        self.demo = demo
        root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
        if demo { apply(DemoData.agents()) }
    }

    func start() {
        guard !demo else { return }
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in self?.refresh() }
    }

    // MARK: - Scripted demo (--demo-live, --film)

    private var scriptTimer: Timer?

    /// Shows the scripted demo as it is `t` seconds in.
    func showScript(at t: Double, start: Date) {
        apply(DemoScript.agents(at: t, start: start), now: start.addingTimeInterval(t))
    }

    /// Plays the scripted demo in the real panel, over and over.
    func playScript() {
        var start = Date()
        agents = []
        scriptTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self else { return }
            var t = Date().timeIntervalSince(start)
            if t > DemoScript.length + 2 { start = Date(); t = 0; self.agents = [] }
            self.showScript(at: t, start: start)
        }
    }

    func refreshNow() { queue.sync { let a = self.scan(); DispatchQueue.main.async { self.apply(a) } } }

    private func refresh() {
        queue.async { [weak self] in
            guard let self else { return }
            let found = self.scan()
            DispatchQueue.main.async { self.apply(found) }
        }
    }

    var activeCount: Int { agents.filter { $0.state.isActive }.count }

    func style(for id: String) -> AvatarStyle { styles[id] ?? AvatarStyle.from(seed: id) }

    // MARK: - Clearing finished agents

    /// Agent id -> time it was cleared. A cleared agent comes back if it gets new activity.
    private var dismissed: [String: Date] = {
        let raw = UserDefaults.standard.dictionary(forKey: "dismissed") as? [String: Double] ?? [:]
        let cutoff = Date().addingTimeInterval(-24 * 3600)
        return raw.mapValues { Date(timeIntervalSince1970: $0) }.filter { $0.value > cutoff }
    }()
    private var lastRaw: [Agent] = []

    /// Top-level agents with their subagents, finished groups first.
    var groups: (completed: [[Agent]], running: [[Agent]]) {
        var groups: [[Agent]] = []
        for a in agents {
            if a.parentID == nil || !groups.contains(where: { $0.first?.id == a.parentID }) { groups.append([a]) }
            else if let i = groups.firstIndex(where: { $0.first?.id == a.parentID }) { groups[i].append(a) }
        }
        let isDone: ([Agent]) -> Bool = { $0.allSatisfy { !$0.state.isActive } }
        return (groups.filter(isDone), groups.filter { !isDone($0) })
    }

    var completedCount: Int { groups.completed.reduce(0) { $0 + $1.count } }

    func dismiss(_ ids: [String]) {
        let now = Date()
        for id in ids { dismissed[id] = now }
        queue.async { [weak self] in self?.seenActive.subtract(ids) }
        UserDefaults.standard.set(dismissed.mapValues { $0.timeIntervalSince1970 }, forKey: "dismissed")
        apply(lastRaw)
    }

    /// Clears every finished agent, including finished subagents under agents still working.
    func clearCompleted() {
        dismiss(agents.filter { !$0.state.isActive }.map(\.id))
    }

    private func apply(_ raw: [Agent], now: Date = Date()) {
        lastRaw = raw
        var list = raw.filter { a in
            guard let when = dismissed[a.id] else { return true }
            return a.state.isActive || a.lastActivity > when.addingTimeInterval(1)
        }
        // Remember when each agent appeared and when its state last changed; the robot hops on a change.
        let before = Dictionary(agents.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for i in list.indices {
            let old = before[list[i].id]
            list[i].appeared = list[i].appeared ?? old?.appeared ?? now
            list[i].stateSince = list[i].stateSince ?? (old?.state == list[i].state ? old?.stateSince : nil) ?? now
        }
        // Give each new agent a look nobody on screen is wearing.
        // Hats first, then face items: no two agents on screen share either while there are enough to go round.
        // Each provider has its own sheet pictures; agents of the same provider wear different ones.
        var usedLooks: [Provider: Set<Int>] = [:]
        for a in list { if let s = styles[a.id] { usedLooks[a.family.provider, default: []].insert(s.look) } }
        var usedHeads = Set(list.compactMap { styles[$0.id]?.head })
        var usedFaces = Set(list.compactMap { styles[$0.id]?.face })
        var changed = false
        for a in list where styles[a.id] == nil {
            if let saved = savedStyles[a.id] {   // the look it had before the app was restarted
                styles[a.id] = saved.style
                continue
            }
            var s = AvatarStyle.from(seed: a.id)
            s.head = AvatarStyle.pick(from: AvatarStyle.Head.allCases.filter { $0 != .none }, start: s.head.rawValue, avoiding: usedHeads)
            s.face = AvatarStyle.pick(from: AvatarStyle.Face.allCases.filter { $0 != .none }, start: s.face.rawValue, avoiding: usedFaces)
            let p = a.family.provider
            let n = BotPalette.variants(p).count
            s.look = AvatarStyle.pick(from: Array(0..<n), start: s.look % n, avoiding: usedLooks[p] ?? [])
            usedLooks[p, default: []].insert(s.look)
            styles[a.id] = s
            usedHeads.insert(s.head)
            usedFaces.insert(s.face)
            changed = true
        }
        if changed { saveStyles(list.map(\.id)) }
        if agents != list { agents = list }
        if let e = expandedID, !list.contains(where: { $0.id == e }) { expandedID = nil }
    }

    // MARK: - Scan (background queue)

    private func scan() -> [Agent] {
        let fm = FileManager.default
        let now = Date()
        guard let projects = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return [] }
        var mains: [Agent] = []
        var subs: [String: [Agent]] = [:]
        let live = liveSessionIDs()
        let asks = Asks.pending()

        for project in projects where !project.lastPathComponent.contains("claude-mem-observer") {
            guard let files = try? fm.contentsOfDirectory(at: project, includingPropertiesForKeys: [.contentModificationDateKey]) else { continue }
            for file in files where file.pathExtension == "jsonl" {
                let sessionID = file.deletingPathExtension().lastPathComponent
                guard let mtime = modified(file),
                      now.timeIntervalSince(mtime) < 60 * 60 || seenActive.contains(sessionID) else { continue }
                let t = transcript(file)
                t.update()
                let quiet = now.timeIntervalSince(mtime)
                // A session whose Claude Code process has gone can't be working, whatever its transcript ends on.
                // A just-written transcript counts as alive: a new session may not have registered yet.
                let alive = live == nil || live!.contains(sessionID) || quiet < 20
                var subagents = subagentList(dir: project.appendingPathComponent(sessionID), parent: sessionID,
                                             parentAlive: alive, now: now)
                let anyChildActive = subagents.contains { $0.state.isActive }

                var state = t.state
                if !alive && state.isActive { state = .idle }
                if state == .thinking && quiet > 5 * 60 && !anyChildActive { state = .idle }
                if state == .running && quiet > 45 * 60 { state = .idle }
                // Finished and nothing new for 10 minutes: it dozes off.
                if state == .done && quiet > 10 * 60 && !anyChildActive { state = .idle }
                if state == .idle && t.state == .idle && quiet > 2 * 60 { continue }
                if (state == .done || state == .idle) && quiet > Self.keepDone && !anyChildActive
                    && !seenActive.contains(sessionID) { continue }
                if state.isActive { seenActive.insert(sessionID) }
                if anyChildActive && state != .needsYou && state != .running { state = .thinking }
                // Claude Code says a prompt is waiting on you (e.g. "allow this command?").
                if alive && state.isActive && waitingSessions.contains(sessionID) { state = .needsYou }
                let ask = alive ? asks[sessionID] : nil
                if ask != nil { state = .needsYou; seenActive.insert(sessionID) }

                let all = allSubagentCount(dir: project.appendingPathComponent(sessionID), turnStart: t.currentTurnSteps.first?.started)
                var agent = Agent(
                    id: sessionID, parentID: nil, modelID: t.modelID,
                    project: projectName(t.cwd), title: t.prompt ?? "New session",
                    state: state, todos: t.todos, steps: t.currentTurnSteps, lastActivity: mtime)
                agent.ask = ask
                agent.children = all.ids
                agent.childrenFinished = all.finished
                subagents.sort { (firstSeen[$0.id] ?? .distantPast) < (firstSeen[$1.id] ?? .distantPast) }
                subs[sessionID] = subagents
                mains.append(agent)
                if firstSeen[sessionID] == nil { firstSeen[sessionID] = t.currentTurnSteps.first?.started ?? mtime }
            }
        }
        mains.sort { (firstSeen[$0.id] ?? .distantPast) < (firstSeen[$1.id] ?? .distantPast) }
        var out: [Agent] = []
        for m in mains {
            out.append(m)
            out.append(contentsOf: subs[m.id] ?? [])
        }
        return out
    }

    private func transcript(_ url: URL) -> Transcript {
        if let t = transcripts[url.path] { return t }
        let t = Transcript(url: url)
        transcripts[url.path] = t
        return t
    }

    private func modified(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    private func projectName(_ cwd: String?) -> String {
        guard let cwd else { return "" }
        if cwd == FileManager.default.homeDirectoryForCurrentUser.path { return "~" }
        return URL(fileURLWithPath: cwd).lastPathComponent
    }

    private struct Meta { var description: String?; var model: String?; var finished: Bool }

    private func meta(_ jsonl: URL) -> Meta? {
        let metaURL = jsonl.deletingPathExtension().appendingPathExtension("meta.json")
        guard let data = try? Data(contentsOf: metaURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return Meta(description: obj["description"] as? String, model: obj["model"] as? String,
                    finished: obj["finished"] as? Bool ?? false)
    }

    private func subagentFiles(_ dir: URL) -> [URL] {
        let fm = FileManager.default
        let subDir = dir.appendingPathComponent("subagents")
        return ((try? fm.contentsOfDirectory(at: subDir, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "jsonl" }
    }

    private func allSubagentCount(dir: URL, turnStart: Date?) -> (ids: [String], finished: Int) {
        guard let turnStart else { return ([], 0) }
        var ids: [String] = []; var finished = 0
        for f in subagentFiles(dir) {
            guard let m = modified(f), m >= turnStart else { continue }
            ids.append(f.deletingPathExtension().lastPathComponent)
            if meta(f)?.finished == true { finished += 1 }
        }
        return (ids, finished)
    }

    /// Session ids with a running Claude Code process, from ~/.claude/sessions/<pid>.json.
    /// nil when that folder can't be read, so nothing is judged closed by mistake.
    /// Also fills `waitingSessions`: sessions Claude Code marks "waiting" (a permission prompt,
    /// a yes/no confirm or a dialog is on screen), which the transcript alone can't show.
    private var waitingSessions = Set<String>()

    private func liveSessionIDs() -> Set<String>? {
        let dir = root.deletingLastPathComponent().appendingPathComponent("sessions")
        waitingSessions = []
        guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return nil }
        var ids = Set<String>()
        for f in files where f.pathExtension == "json" {
            guard let data = try? Data(contentsOf: f),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let id = obj["sessionId"] as? String,
                  let pid = (obj["pid"] as? NSNumber)?.int32Value else { continue }
            if kill(pid, 0) == 0 || errno == EPERM {
                ids.insert(id)
                if obj["status"] as? String == "waiting" { waitingSessions.insert(id) }
            }
        }
        return ids
    }

    private func subagentList(dir: URL, parent: String, parentAlive: Bool, now: Date) -> [Agent] {
        var out: [Agent] = []
        for f in subagentFiles(dir) {
            guard let mtime = modified(f) else { continue }
            let info = meta(f)
            let finished = info?.finished ?? false
            let quiet = now.timeIntervalSince(mtime)
            let subID = f.deletingPathExtension().lastPathComponent
            if finished && quiet > Self.keepFinishedSubagent && !seenActive.contains(subID) { continue }
            if !finished { seenActive.insert(subID) }
            if !finished && quiet > 30 * 60 { continue }
            let t = transcript(f)
            t.update()
            var state = finished ? AgentState.done : t.state
            if state == .done && !finished { state = .thinking }   // background agent between turns
            if !parentAlive && state.isActive { state = .idle }     // its session was closed
            let id = f.deletingPathExtension().lastPathComponent
            if firstSeen[id] == nil { firstSeen[id] = mtime }
            out.append(Agent(
                id: id, parentID: parent, modelID: info?.model ?? t.modelID,
                project: projectName(t.cwd), title: info?.description ?? "Subagent",
                state: state, todos: t.todos, steps: t.currentTurnSteps, lastActivity: mtime))
        }
        return out
    }
}
