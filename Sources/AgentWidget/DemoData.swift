import Foundation

/// Made-up agents for `--demo` (screenshots and trying the look without real sessions).
enum DemoData {
    static func agents() -> [Agent] {
        let now = Date()
        func step(_ id: String, _ tool: String, _ title: String, _ cmd: String? = nil, ago: Double, took: Double?, failed: Bool = false) -> Step {
            let start = now.addingTimeInterval(-ago)
            return Step(id: id, tool: tool, title: title, command: cmd, started: start,
                        finished: took.map { start.addingTimeInterval($0) }, failed: failed, turn: 1)
        }
        var opus = Agent(
            id: "demo-opus", parentID: nil, modelID: "claude-opus-5-5", project: "weather-app",
            title: "Add a wind layer to the map and retake the store screenshots",
            state: .running,
            todos: [
                TodoItem(content: "Fetch the wind data", activeForm: nil, status: .completed),
                TodoItem(content: "Draw the wind layer", activeForm: nil, status: .completed),
                TodoItem(content: "Retake screenshots", activeForm: "Retaking screenshots", status: .inProgress),
                TodoItem(content: "Update the store listing", activeForm: nil, status: .pending),
            ],
            steps: [
                step("o1", "Read", "Read MapView.swift", ago: 210, took: 1),
                step("o2", "Edit", "Edit WindLayer.swift", ago: 190, took: 2),
                step("o3", "Bash", "Run the test suite", "swift test", ago: 150, took: 38),
                step("o4", "Bash", "Install on the simulator", "xcrun simctl install booted App.app", ago: 95, took: 60, failed: true),
                step("o5", "Bash", "Retake the screenshot set", "./tools/screenshots.sh --wind", ago: 23, took: nil),
            ],
            lastActivity: now)
        opus.children = ["demo-haiku"]
        opus.childrenFinished = 0
        return [
            opus,
            Agent(id: "demo-haiku", parentID: "demo-opus", modelID: "claude-haiku-5-5", project: "weather-app",
                  title: "Check icon sizes", state: .thinking, todos: [],
                  steps: [step("h1", "Glob", "Find Assets/*.png", ago: 12, took: 1),
                          step("h2", "Read", "Read icon-sheet.png", ago: 6, took: nil)],
                  lastActivity: now),
            Agent(id: "demo-sonnet", parentID: nil, modelID: "gpt-5.1-codex", project: "landing-page",
                  title: "Add a pricing section with three plans and a FAQ",
                  state: .thinking,
                  todos: [
                    TodoItem(content: "Write the plan copy", activeForm: nil, status: .completed),
                    TodoItem(content: "Plan cards", activeForm: "Building the plan cards", status: .inProgress),
                    TodoItem(content: "FAQ accordion", activeForm: nil, status: .pending),
                  ],
                  steps: [step("s1", "Write", "Write Pricing.tsx", ago: 40, took: 1)],
                  lastActivity: now),
            Agent(id: "demo-fable", parentID: nil, modelID: "x-ai/grok-4", project: "data-pipeline",
                  title: "Re-run last night's import and report what failed", state: .needsYou, todos: [],
                  steps: [step("f1", "AskUserQuestion", "Asking you a question", ago: 30, took: nil)],
                  lastActivity: now.addingTimeInterval(-30)),
            Agent(id: "demo-opus-2", parentID: nil, modelID: "claude-opus-5-5", project: "~",
                  title: "Check the disk space on the build server", state: .done, todos: [],
                  steps: [step("d1", "Bash", "Check disk usage", "df -h /", ago: 400, took: 3)],
                  lastActivity: now.addingTimeInterval(-380)),
        ]
    }
}
