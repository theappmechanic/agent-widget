import Foundation

/// A permission prompt Claude Code is showing ("Allow this command?"), passed to the widget so it can be
/// answered from the panel. Claude Code runs `AgentWidget --ask` as a PermissionRequest hook; the hook runs
/// alongside the terminal prompt, and whichever answers first wins.
struct PendingAsk: Equatable {
    let id: String
    let sessionID: String
    let tool: String
    let summary: String
    let created: Date
    let pid: Int32
}

enum Asks {
    static let dir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Agent Widget/asks", isDirectory: true)
    }()

    /// Questions and plans already show as "Needs you" from the transcript and can't be answered with Allow / Deny.
    static let skipTools: Set<String> = ["AskUserQuestion", "ExitPlanMode"]

    /// `AgentWidget --ask`: the hook. Reads the request on stdin, waits for Allow / Deny from the panel,
    /// prints the decision. Prints nothing (Claude Code keeps its own prompt) if the request goes away.
    static func runHook() -> Never {
        let input = FileHandle.standardInput.readDataToEndOfFile()
        guard let obj = try? JSONSerialization.jsonObject(with: input) as? [String: Any],
              let session = obj["session_id"] as? String,
              let tool = obj["tool_name"] as? String, !skipTools.contains(tool) else { exit(0) }
        let toolInput = obj["tool_input"] as? [String: Any] ?? [:]
        let id = UUID().uuidString
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let askURL = dir.appendingPathComponent("\(id).json")
        let answerURL = dir.appendingPathComponent("\(id).answer")
        let record: [String: Any] = ["id": id, "session_id": session, "tool": tool,
                                     "summary": summary(tool: tool, input: toolInput),
                                     "created": Date().timeIntervalSince1970, "pid": Int(getpid())]
        guard let data = try? JSONSerialization.data(withJSONObject: record) else { exit(0) }
        try? data.write(to: askURL, options: .atomic)

        func cleanUp() { try? FileManager.default.removeItem(at: askURL); try? FileManager.default.removeItem(at: answerURL) }
        signal(SIGTERM) { _ in exit(0) }   // files are swept by the widget once this pid is gone
        let parent = getppid()
        let deadline = Date().addingTimeInterval(3500)
        while Date() < deadline {
            if let answer = try? String(contentsOf: answerURL, encoding: .utf8) {
                cleanUp()
                let allow = answer.trimmingCharacters(in: .whitespacesAndNewlines) == "allow"
                let decision: [String: Any] = allow
                    ? ["behavior": "allow"]
                    : ["behavior": "deny", "message": "Denied from Agent Widget"]
                let out: [String: Any] = ["hookSpecificOutput": ["hookEventName": "PermissionRequest", "decision": decision]]
                if let d = try? JSONSerialization.data(withJSONObject: out) { FileHandle.standardOutput.write(d) }
                exit(0)
            }
            // Answered in the terminal (Claude Code stops waiting for us), or the widget dropped it.
            if getppid() != parent || !FileManager.default.fileExists(atPath: askURL.path) { cleanUp(); exit(0) }
            usleep(200_000)
        }
        cleanUp()
        exit(0)
    }

    /// Open asks by session id. Removes the ones whose hook has gone.
    static func pending() -> [String: PendingAsk] {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return [:] }
        var out: [String: PendingAsk] = [:]
        for f in files where f.pathExtension == "json" {
            guard let data = try? Data(contentsOf: f),
                  let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let id = o["id"] as? String, let session = o["session_id"] as? String,
                  let pid = (o["pid"] as? NSNumber)?.int32Value else { try? fm.removeItem(at: f); continue }
            guard kill(pid, 0) == 0 || errno == EPERM else {
                try? fm.removeItem(at: f)
                try? fm.removeItem(at: dir.appendingPathComponent("\(id).answer"))
                continue
            }
            let ask = PendingAsk(id: id, sessionID: session, tool: o["tool"] as? String ?? "Tool",
                                 summary: o["summary"] as? String ?? "",
                                 created: Date(timeIntervalSince1970: (o["created"] as? Double) ?? 0), pid: pid)
            if let old = out[session], old.created > ask.created { continue }   // newest first
            out[session] = ask
        }
        return out
    }

    static func answer(_ ask: PendingAsk, allow: Bool) {
        try? (allow ? "allow" : "deny").write(to: dir.appendingPathComponent("\(ask.id).answer"), atomically: true, encoding: .utf8)
    }

    static func summary(tool: String, input: [String: Any]) -> String {
        func s(_ k: String) -> String? { (input[k] as? String).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) } }
        let short = tool.hasPrefix("mcp__") ? (tool.split(separator: "__").last.map(String.init) ?? tool) : tool
        let detail: String? = {
            switch tool {
            case "Bash": return s("description").flatMap { $0.isEmpty ? nil : $0 } ?? s("command")
            case "Edit", "Write", "Read", "NotebookEdit": return s("file_path").map { ($0 as NSString).lastPathComponent }
            case "WebFetch": return s("url")
            case "Artifact": return [s("action") ?? "publish", s("url") ?? s("file_path")].compactMap { $0 }.joined(separator: " ")
            default:
                return input.keys.sorted().lazy.compactMap { k in (input[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }.first
            }
        }()
        let line = detail.map { "\(short): \($0)" } ?? short
        return String(line.replacingOccurrences(of: "\n", with: " ").prefix(160))
    }
}
