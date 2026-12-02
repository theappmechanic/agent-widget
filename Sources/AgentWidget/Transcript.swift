import Foundation

/// Follows one Claude Code transcript (.jsonl) and keeps a running summary.
/// Reads only the bytes added since the last call.
final class Transcript {
    let url: URL
    private var offset: UInt64 = 0
    private var carry = Data()

    private(set) var modelID: String?
    private(set) var cwd: String?
    private(set) var prompt: String?
    private(set) var todos: [TodoItem] = []
    // Newer Claude Code keeps its task list with TaskCreate / TaskUpdate instead of TodoWrite.
    private var taskList: [(id: String, item: TodoItem)] = []
    private var pendingCreates: [String: TodoItem] = [:]   // TaskCreate tool_use id -> the task, until its id comes back
    private(set) var steps: [Step] = []
    private(set) var turn = 0
    private(set) var lastTimestamp: Date?
    private(set) var spawned: [String: String] = [:]   // Agent tool_use id -> description

    private enum Last { case none, prompt, toolResult, toolCall, reply }
    private var last: Last = .none

    /// First read starts this many bytes from the end of big files.
    static let initialWindow: UInt64 = 3_000_000

    init(url: URL) { self.url = url }

    func update() {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return }
        defer { try? handle.close() }
        let size = (try? handle.seekToEnd()) ?? 0
        if size < offset { offset = 0; carry = Data() }   // file was replaced
        if offset == 0 && size > Self.initialWindow {
            offset = size - Self.initialWindow
            try? handle.seek(toOffset: offset)
            _ = handle.readLine()   // skip the partial line
            offset = (try? handle.offset()) ?? offset
        }
        guard size > offset else { return }
        try? handle.seek(toOffset: offset)
        guard let data = try? handle.readToEnd() else { return }
        offset += UInt64(data.count)
        var buffer = carry + data
        carry = Data()
        while let nl = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<nl]
            buffer = buffer[(nl + 1)...]
            if !line.isEmpty { parse(Data(line)) }
        }
        carry = Data(buffer)
    }

    // MARK: - State

    var pendingSteps: [Step] { steps.filter { $0.finished == nil && $0.turn == turn } }

    var state: AgentState {
        let pending = pendingSteps
        if pending.contains(where: { $0.tool == "AskUserQuestion" || $0.tool == "ExitPlanMode" }) { return .needsYou }
        if !pending.isEmpty { return .running }
        switch last {
        case .prompt, .toolResult, .toolCall: return .thinking
        case .reply: return .done
        case .none: return .idle
        }
    }

    var currentTurnSteps: [Step] { steps.filter { $0.turn == turn } }

    // MARK: - Parsing

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private func parse(_ data: Data) {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let type = obj["type"] as? String
        guard type == "assistant" || type == "user" else { return }
        let when = (obj["timestamp"] as? String).flatMap { Self.iso.date(from: $0) } ?? Date()
        lastTimestamp = when
        if let c = obj["cwd"] as? String { cwd = c }
        guard let message = obj["message"] as? [String: Any] else { return }

        if type == "assistant" {
            if let m = message["model"] as? String, !m.hasPrefix("<") { modelID = m }
            let content = message["content"] as? [[String: Any]] ?? []
            var sawTool = false
            for block in content where block["type"] as? String == "tool_use" {
                sawTool = true
                addStep(block, when: when)
            }
            if sawTool { last = .toolCall }
            else if content.contains(where: { $0["type"] as? String == "text" }) {
                last = (message["stop_reason"] as? String) == "tool_use" ? .toolCall : .reply
            }
            return
        }

        // user line: a real prompt, or tool results
        if obj["isMeta"] as? Bool == true { return }
        // Claude Code compacted the conversation: its summary is not the person's prompt, and work carries on.
        if obj["isCompactSummary"] as? Bool == true {
            if prompt == nil { prompt = "Continued from an earlier conversation" }
            last = .prompt
            return
        }
        if let text = message["content"] as? String {
            takePrompt(text, when: when)
            return
        }
        let content = message["content"] as? [[String: Any]] ?? []
        var sawResult = false
        for block in content where block["type"] as? String == "tool_result" {
            sawResult = true
            if let id = block["tool_use_id"] as? String, let task = pendingCreates.removeValue(forKey: id) {
                let result = obj["toolUseResult"] as? [String: Any]
                let made = (result?["task"] as? [String: Any])?["id"]
                let taskID = made.map { "\($0)" } ?? Self.matches(#"#(\d+)"#, in: Self.text(of: block)).first
                if let taskID, !taskID.isEmpty, block["is_error"] as? Bool != true {
                    taskList.removeAll { $0.id == taskID }
                    taskList.append((taskID, task))
                    todos = taskList.map(\.item)
                }
            }
            if let id = block["tool_use_id"] as? String, let i = steps.lastIndex(where: { $0.id == id }) {
                steps[i].finished = when
                steps[i].failed = block["is_error"] as? Bool == true
            }
        }
        if sawResult { last = .toolResult; return }
        if let text = content.first(where: { $0["type"] as? String == "text" })?["text"] as? String {
            takePrompt(text, when: when)
        }
    }

    /// The text of a tool result, whether stored as a string or as text blocks.
    private static func text(of block: [String: Any]) -> String {
        if let s = block["content"] as? String { return s }
        let parts = block["content"] as? [[String: Any]] ?? []
        return parts.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    private static func matches(_ pattern: String, in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range(at: 1), in: text).map { String(text[$0]) }
        }
    }

    private func takePrompt(_ raw: String, when: Date) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        // A background task (subagent, shell) finishing wakes the session up: it works again,
        // so this starts a new turn, but the prompt shown stays the one the person typed.
        let wake = text.hasPrefix("<task-notification>")
        // Skip other system-injected lines (command output, reminders, interrupts).
        if !wake && (text.isEmpty || text.hasPrefix("<") || text.hasPrefix("[Request interrupted")) { return }
        if !wake { prompt = text }
        turn += 1
        last = .prompt
        // Unfinished steps from an earlier turn will never finish now.
        for i in steps.indices where steps[i].finished == nil { steps[i].finished = when }
    }

    private func addStep(_ block: [String: Any], when: Date) {
        let id = block["id"] as? String ?? UUID().uuidString
        let name = block["name"] as? String ?? "Tool"
        let input = block["input"] as? [String: Any] ?? [:]
        if name == "TodoWrite", let list = input["todos"] as? [[String: Any]] {
            todos = list.compactMap { t in
                guard let c = t["content"] as? String else { return nil }
                return TodoItem(content: c, activeForm: t["activeForm"] as? String,
                                status: TodoItem.Status(rawValue: t["status"] as? String ?? "") ?? .pending)
            }
        }
        if name == "TaskCreate" {
            let subject = (input["subject"] as? String) ?? (input["description"] as? String) ?? "Task"
            pendingCreates[id] = TodoItem(content: subject, activeForm: (input["activeForm"] ?? input["active_form"]) as? String, status: .pending)
        }
        if name == "TaskUpdate" {
            let raw = input["taskId"] ?? input["id"] ?? input["task_id"]
            if let raw, let i = taskList.firstIndex(where: { $0.id == "\(raw)" }) {
                let status = input["status"] as? String
                if status == "deleted" { taskList.remove(at: i) }
                else {
                    if let status, let st = TodoItem.Status(rawValue: status) { taskList[i].item.status = st }
                    if let subj = input["subject"] as? String { taskList[i].item.content = subj }
                    if let af = (input["activeForm"] ?? input["active_form"]) as? String { taskList[i].item.activeForm = af }
                }
                todos = taskList.map(\.item)
            }
        }
        if name == "Agent" || name == "Task" {
            spawned[id] = input["description"] as? String ?? "Subagent"
        }
        let (title, command) = Self.describe(name, input)
        steps.append(Step(id: id, tool: name, title: title, command: command, started: when, turn: max(turn, 1)))
        if turn == 0 { turn = 1 }
        if steps.count > 60 { steps.removeFirst(steps.count - 60) }
    }

    static func describe(_ name: String, _ input: [String: Any]) -> (String, String?) {
        func file(_ k: String) -> String { ((input[k] as? String) ?? "").split(separator: "/").last.map(String.init) ?? "" }
        func clip(_ s: String, _ n: Int = 80) -> String {
            let one = s.replacingOccurrences(of: "\n", with: " ")
            return one.count > n ? String(one.prefix(n - 1)) + "…" : one
        }
        switch name {
        case "Bash":
            let cmd = input["command"] as? String ?? ""
            let desc = input["description"] as? String
            return (desc.map { clip($0) } ?? clip(cmd), cmd)
        case "Read": return ("Read \(file("file_path"))", nil)
        case "Edit", "MultiEdit": return ("Edit \(file("file_path"))", nil)
        case "Write": return ("Write \(file("file_path"))", nil)
        case "NotebookEdit": return ("Edit \(file("notebook_path"))", nil)
        case "Grep": return ("Search “\(clip(input["pattern"] as? String ?? "", 40))”", nil)
        case "Glob": return ("Find \(clip(input["pattern"] as? String ?? "", 40))", nil)
        case "Agent", "Task": return ("Agent: \(clip(input["description"] as? String ?? "subagent", 60))", nil)
        case "WebSearch": return ("Search web “\(clip(input["query"] as? String ?? "", 50))”", nil)
        case "WebFetch": return ("Fetch \(URL(string: input["url"] as? String ?? "")?.host ?? "page")", nil)
        case "TodoWrite", "TaskUpdate": return ("Update task list", nil)
        case "TaskCreate": return ("Add task: \(clip(input["subject"] as? String ?? "task", 50))", nil)
        case "TaskList", "TaskGet": return ("Check task list", nil)
        case "AskUserQuestion": return ("Asking you a question", nil)
        case "Skill": return ("Skill \(input["skill"] as? String ?? "")", nil)
        case "ToolSearch": return ("Load tools", nil)
        case "Artifact":
            let action = input["action"] as? String ?? "publish"
            return ("Artifact \(action) \(file("file_path"))".trimmingCharacters(in: .whitespaces), nil)
        default:
            if name.hasPrefix("mcp__") {
                let parts = name.split(separator: "_", omittingEmptySubsequences: true)
                let tool = name.components(separatedBy: "__").last ?? name
                _ = parts
                return (tool.replacingOccurrences(of: "_", with: " ").capitalizedFirst, nil)
            }
            return (name, nil)
        }
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

private extension FileHandle {
    /// Reads up to and including the next newline. Used once to align to a line start.
    func readLine() -> Data? {
        var out = Data()
        while let chunk = try? read(upToCount: 4096), !chunk.isEmpty {
            if let nl = chunk.firstIndex(of: 0x0A) {
                out.append(chunk[chunk.startIndex...nl])
                let back = UInt64(chunk.distance(from: nl, to: chunk.endIndex) - 1)
                if let pos = try? offset() { try? seek(toOffset: pos - back) }
                return out
            }
            out.append(chunk)
        }
        return out
    }
}
