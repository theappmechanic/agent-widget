import Foundation

/// A 36-second made-up session for `--demo-live` (loops in the real panel) and `--film` (rendered frames):
/// agents show up, think, work through their task lists, ask you something, finish, fall asleep.
/// Projects and prompts are generic so it can be shown anywhere.
enum DemoScript {
    static let length = 36.0

    /// (time, state) cues. Before the first cue the agent is not on the panel.
    private struct Part {
        let id: String, parent: String?, model: String, project: String, title: String
        let cues: [(Double, AgentState)]
        let todos: [String]
        let todoTimes: [Double]           // when each todo is finished
        let steps: [(Double, String, String, String?)]   // time, tool, title, command
    }

    private static let parts: [Part] = [
        Part(id: "live-opus", parent: nil, model: "claude-opus-5-5", project: "website",
             title: "Add a dark mode toggle to the settings page and make sure every page follows it",
             cues: [(1.0, .thinking), (2.6, .running), (25.5, .done), (33.5, .idle)],
             todos: ["Find the colour tokens", "Add the toggle", "Theme every page", "Run the tests"],
             todoTimes: [6, 11, 17, 24.5],
             steps: [(2.6, "Grep", "Search for colour tokens", nil), (6.5, "Edit", "Edit settings.tsx", nil),
                     (11.5, "Task", "Check every page", nil), (18, "Bash", "Run the test suite", "npm test"),
                     (24, "Bash", "Build", "npm run build")]),
        Part(id: "live-haiku", parent: "live-opus", model: "claude-haiku-5-5", project: "website",
             title: "Check every page for hard-coded colours",
             cues: [(11.6, .thinking), (13, .running), (17.2, .done)],
             todos: [], todoTimes: [],
             steps: [(11.6, "Glob", "Find src/pages/*.tsx", nil), (13, "Read", "Read checkout.tsx", nil)]),
        Part(id: "live-sonnet", parent: nil, model: "claude-sonnet-5-5", project: "api",
             title: "Why is /orders slow? Find it and fix it",
             cues: [(4.0, .thinking), (6.0, .running), (18.5, .done), (29, .idle)],
             todos: ["Profile the endpoint", "Add the missing index", "Measure again"],
             todoTimes: [9, 14, 18.3],
             steps: [(6, "Bash", "Profile /orders", "py-spy record -- python app.py"),
                     (10, "Edit", "Edit migrations/0042_orders_idx.py", nil),
                     (14.5, "Bash", "Benchmark /orders", "hey -n 500 http://localhost:8000/orders")]),
        Part(id: "live-gpt", parent: nil, model: "gpt-5.1-codex", project: "mobile-app",
             title: "Add pull to refresh on the feed",
             cues: [(8.0, .thinking), (9.6, .running), (27.5, .done)],
             todos: ["Wire the refresh control", "Show the spinner", "Write the test"],
             todoTimes: [15, 22, 27.3],
             steps: [(9.6, "Edit", "Edit FeedView.swift", nil), (22.5, "Bash", "Run the tests", "swift test")]),
        Part(id: "live-grok", parent: nil, model: "x-ai/grok-4", project: "data-pipeline",
             title: "Re-run last night's import and tell me what failed",
             cues: [(12.5, .thinking), (14.2, .needsYou), (20.0, .running), (30.0, .done)],
             todos: [], todoTimes: [],
             steps: [(14.2, "AskUserQuestion", "Asking you a question", nil),
                     (20, "Bash", "Re-run the import", "make import DATE=yesterday")]),
    ]

    static func agents(at t: Double, start: Date) -> [Agent] {
        func d(_ s: Double) -> Date { start.addingTimeInterval(s) }
        var out: [Agent] = []
        for p in parts {
            guard let first = p.cues.first, t >= first.0 else { continue }
            let cue = p.cues.last(where: { $0.0 <= t })!
            let todos: [TodoItem] = p.todos.enumerated().map { i, name in
                let doneAt = p.todoTimes[i]
                let startAt = i == 0 ? (p.cues.count > 1 ? p.cues[1].0 : first.0) : p.todoTimes[i - 1]
                let status: TodoItem.Status = t >= doneAt ? .completed : (t >= startAt && cue.1.isActive ? .inProgress : .pending)
                return TodoItem(content: name, activeForm: name.replacingOccurrences(of: "Find", with: "Finding")
                    .replacingOccurrences(of: "Add", with: "Adding").replacingOccurrences(of: "Run", with: "Running"),
                                status: status)
            }
            let shown = p.steps.filter { $0.0 <= t }
            let steps: [Step] = shown.enumerated().map { i, s in
                let next = i + 1 < shown.count ? shown[i + 1].0 : (cue.1.isActive ? nil : cue.0)
                return Step(id: "\(p.id)-\(i)", tool: s.1, title: s.2, command: s.3, started: d(s.0),
                            finished: next.map { d($0) }, turn: 1)
            }
            var a = Agent(id: p.id, parentID: p.parent, modelID: p.model, project: p.project, title: p.title,
                          state: cue.1, todos: todos, steps: steps, lastActivity: d(cue.0))
            a.stateSince = d(cue.0)
            a.appeared = d(first.0)
            let kids = parts.filter { $0.parent == p.id && t >= $0.cues[0].0 }
            a.children = kids.map(\.id)
            a.childrenFinished = kids.filter { k in k.cues.last(where: { $0.0 <= t })?.1 == .done }.count
            out.append(a)
        }
        return out
    }
}
