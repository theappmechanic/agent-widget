import SwiftUI

/// Who made the model. Decides the robot's colours: Claude orange, GPT blue, Grok black and white.
enum Provider: String { case claude, gpt, grok }

/// Which model family an agent runs on.
enum ModelFamily: String {
    case opus, sonnet, haiku, fable, gpt, grok, other

    init(modelID: String?) {
        let id = (modelID ?? "").lowercased()
        if id.contains("grok") || id.hasPrefix("x-ai/") || id.hasPrefix("xai/") { self = .grok }
        else if id.contains("gpt") || id.contains("codex") || id.hasPrefix("openai/")
                    || ["o1", "o3", "o4"].contains(where: { id == $0 || id.hasPrefix($0 + "-") }) { self = .gpt }
        else if id.contains("opus") { self = .opus }
        else if id.contains("sonnet") { self = .sonnet }
        else if id.contains("haiku") { self = .haiku }
        else if id.contains("fable") { self = .fable }
        else { self = .other }
    }

    /// Anything unknown runs inside Claude Code, so it counts as Claude.
    var provider: Provider {
        switch self {
        case .gpt: return .gpt
        case .grok: return .grok
        default: return .claude
        }
    }

    var color: Color { provider.color }

    var title: String {
        switch self {
        case .opus: return "Opus"
        case .sonnet: return "Sonnet"
        case .haiku: return "Haiku"
        case .fable: return "Fable"
        case .gpt: return "GPT"
        case .grok: return "Grok"
        case .other: return "Agent"
        }
    }
}

extension Provider {
    var color: Color {
        switch self {
        case .claude: return Color(red: 0.84, green: 0.38, blue: 0.20)   // Claude orange
        case .gpt: return Color(red: 0.357, green: 0.498, blue: 0.820)   // calm blue (#5B7FD1)
        case .grok: return Color.primary                                 // black / white
        }
    }
}

/// "claude-opus-5-5" -> "Opus 5.5"
func modelDisplayName(_ id: String?) -> String {
    let family = ModelFamily(modelID: id)
    guard let id else { return family.title }
    if family == .gpt || family == .grok {
        // "openai/gpt-5.1-codex" -> "GPT-5.1 Codex", "x-ai/grok-4" -> "Grok 4"
        let bare = id.split(separator: "/").last.map(String.init) ?? id
        let words = bare.split(separator: "-").map { w -> String in
            let s = String(w)
            if s.lowercased() == "gpt" { return "GPT" }
            return s.first.map { String($0).uppercased() + s.dropFirst() } ?? s
        }
        return words.joined(separator: " ").replacingOccurrences(of: "GPT ", with: "GPT-")
    }
    let parts = id.lowercased().split(separator: "-")
    if let i = parts.firstIndex(where: { ["opus", "sonnet", "haiku", "fable"].contains(String($0)) }),
       i + 2 < parts.count + 1 {
        let rest = parts.dropFirst(i + 1).prefix(2).filter { $0.allSatisfy(\.isNumber) && $0.count <= 2 }
        if !rest.isEmpty { return family.title + " " + rest.joined(separator: ".") }
    }
    return family.title
}

enum AgentState: Equatable {
    case running        // a tool / command is executing
    case thinking       // model is working on a reply
    case needsYou       // waiting on a question for the user
    case done           // turn finished, waiting for the next prompt
    case idle           // nothing happened for a while

    var label: String {
        switch self {
        case .running: return "Running"
        case .thinking: return "Thinking"
        case .needsYou: return "Needs you"
        case .done: return "Done"
        case .idle: return "Idle"
        }
    }

    var isActive: Bool { self == .running || self == .thinking || self == .needsYou }
}

struct TodoItem: Identifiable, Equatable {
    enum Status: String { case pending, inProgress = "in_progress", completed }
    var id: String { content }
    var content: String
    var activeForm: String?
    var status: Status
}

struct Step: Identifiable, Equatable {
    let id: String
    var tool: String
    var title: String
    var command: String?
    var started: Date
    var finished: Date?
    var failed = false
    var turn: Int
}

/// One row in the widget: a main session or a subagent.
struct Agent: Identifiable, Equatable {
    let id: String
    var parentID: String?
    var modelID: String?
    var project: String
    var title: String          // the prompt / subagent description
    var state: AgentState
    var todos: [TodoItem]
    var steps: [Step]          // current turn, oldest first
    var lastActivity: Date
    var children: [String] = []   // subagent ids
    var childrenFinished = 0
    /// Set by the store: when it entered its current state and when it first showed up. They drive the robot's motion.
    var stateSince: Date? = nil
    var appeared: Date? = nil
    /// A permission prompt waiting on you, answerable from the panel.
    var ask: PendingAsk? = nil

    var family: ModelFamily { ModelFamily(modelID: modelID) }
    var name: String { modelDisplayName(modelID) }
    var isSubagent: Bool { parentID != nil }

    var runningStep: Step? { steps.last(where: { $0.finished == nil }) }

    /// 0...1, or nil when there is nothing to measure (shows a moving bar).
    var progress: Double? {
        if state == .done { return 1 }
        if !todos.isEmpty {
            let done = Double(todos.filter { $0.status == .completed }.count)
            let half = Double(todos.filter { $0.status == .inProgress }.count) * 0.5
            return (done + half) / Double(todos.count)
        }
        if !children.isEmpty { return Double(childrenFinished) / Double(children.count) }
        return nil
    }

    var currentActivity: String {
        switch state {
        case .needsYou: return ask != nil ? "Asks your OK · Allow or Deny below" : "Waiting for your answer"
        case .done: return isSubagent ? "Finished" : "Done · waiting for you"
        case .idle: return "Idle"
        case .running, .thinking:
            if let t = todos.first(where: { $0.status == .inProgress }) { return t.activeForm ?? t.content }
            if let s = runningStep { return s.title }
            return "Thinking…"
        }
    }
}
