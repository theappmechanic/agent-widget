import SwiftUI

final class WidgetSettings: ObservableObject {
    @Published var keepOnTop: Bool {
        didSet { UserDefaults.standard.set(keepOnTop, forKey: "keepOnTop"); onChange?() }
    }
    var onChange: (() -> Void)?
    var onQuit: (() -> Void)?
    init() {
        keepOnTop = UserDefaults.standard.object(forKey: "keepOnTop") as? Bool ?? true
    }
}

struct WidgetView: View {
    @ObservedObject var store: AgentStore
    @ObservedObject var settings: WidgetSettings
    var solidBackground = false
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if store.agents.isEmpty {
                empty
            } else {
                let groups = store.groups
                VStack(spacing: 2) {
                    if !groups.completed.isEmpty {
                        sectionHeader("Completed", count: store.completedCount) {
                            clearButton(help: "Clear all completed agents") {
                                store.dismiss(store.agents.filter { !$0.state.isActive }.map(\.id))
                            }
                        }
                        rows(groups.completed.flatMap { $0 })
                    }
                    if !groups.running.isEmpty {
                        if !groups.completed.isEmpty { sectionHeader("Running", count: groups.running.reduce(0) { $0 + $1.count }) { EmptyView() } }
                        rows(groups.running.flatMap { $0 })
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 8)
            }
        }
        .frame(width: 344)
        .background(background)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
            .strokeBorder(Color.primary.opacity(scheme == .dark ? 0.14 : 0.08), lineWidth: 1))
        .contextMenu {
            Toggle("Keep on top", isOn: $settings.keepOnTop)
            Divider()
            Button("Quit Agent Widget") { settings.onQuit?() }
        }
    }

    private func rows(_ list: [Agent]) -> some View {
        ForEach(list) { agent in
            AgentRow(agent: agent, style: store.style(for: agent.id),
                     expanded: store.expandedID == agent.id,
                     onTap: {
                         withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                             store.expandedID = store.expandedID == agent.id ? nil : agent.id
                         }
                     },
                     onClear: agent.state.isActive ? nil : {
                         withAnimation(.easeOut(duration: 0.25)) { store.dismiss([agent.id]) }
                     })
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
        }
    }

    private func clearButton(help: String, _ action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.25)) { action() }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold))
                Text("Clear").font(.system(size: 10.5, weight: .semibold))
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(Capsule().fill(Color.primary.opacity(0.08)))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .help(help)
    }

    private func sectionHeader<Trailing: View>(_ title: String, count: Int,
                                               @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack {
            Text("\(title.uppercased()) · \(count)")
                .font(.system(size: 9.5, weight: .bold)).kerning(0.6)
                .foregroundStyle(.secondary)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .frame(minHeight: 22)
    }

    @ViewBuilder private var background: some View {
        if solidBackground {
            scheme == .dark ? Color(red: 0.12, green: 0.12, blue: 0.14) : Color(red: 0.96, green: 0.96, blue: 0.97)
        } else {
            VisualEffect()
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            ZStack {
                ForEach(Array(store.agents.filter { !$0.isSubagent }.prefix(3).enumerated()), id: \.element.id) { i, a in
                    AvatarView(style: store.style(for: a.id), color: a.family.color, provider: a.family.provider, size: 22, state: .done, animate: false)
                        .offset(x: CGFloat(i) * 11)
                }
            }
            .frame(width: store.agents.isEmpty ? 0 : 22 + CGFloat(max(0, min(3, store.agents.filter { !$0.isSubagent }.count) - 1)) * 11,
                   alignment: .leading)
            VStack(alignment: .leading, spacing: 0) {
                Text("Agents").font(.system(size: 14, weight: .semibold))
                Text(summary).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button { settings.keepOnTop.toggle() } label: {
                Image(systemName: settings.keepOnTop ? "pin.fill" : "pin")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(settings.keepOnTop ? Color.primary : Color.secondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.primary.opacity(0.07)))
            }
            .buttonStyle(.plain)
            .help(settings.keepOnTop ? "Keeping on top of windows" : "Sitting on the desktop")
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    private var summary: String {
        let active = store.activeCount
        let total = store.agents.count
        return total > 0 ? agentSummary(active: active, total: total) : "Nothing running"
    }

    private func agentSummary(active: Int, total: Int) -> String {
        if active == 0 { return "\(total) done" }
        return active == total ? "\(active) running" : "\(active) running · \(total - active) done"
    }

    private var empty: some View {
        HStack(spacing: 10) {
            AvatarView(style: AvatarStyle(head: .none, face: .none, eyes: .happy), color: ModelFamily.other.color,
                       size: 30, state: .done, animate: false)
                .opacity(0.6)
            Text("No agents right now. Start Claude Code and they show up here.")
                .font(.system(size: 11.5)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 14)
    }
}

struct AgentRow: View {
    var agent: Agent
    var style: AvatarStyle
    var expanded: Bool
    var onTap: () -> Void
    var onClear: (() -> Void)? = nil
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                AvatarView(style: style, color: agent.family.color, provider: agent.family.provider, size: agent.isSubagent ? 28 : 36, state: agent.state,
                           since: agent.stateSince, born: agent.appeared, agent: agent)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text(agent.isSubagent ? "↳ \(agent.name)" : agent.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(agent.family.color)
                        Text("· " + (agent.isSubagent ? agent.title : agent.project))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        StatusTag(agent: agent)
                    }
                    Text(agent.currentActivity)
                        .font(.system(size: 11))
                        .foregroundStyle(.primary.opacity(0.75))
                        .lineLimit(1)
                    ProgressBar(value: agent.progress, color: agent.family.color, active: agent.state.isActive)
                        .frame(height: 5)
                        .padding(.top, 1)
                }
                ZStack {
                    if let onClear, hover {
                        Button(action: onClear) {
                            Image(systemName: "xmark")
                                .font(.system(size: 8.5, weight: .bold))
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(Color.primary.opacity(0.09)))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Clear this agent")
                    } else {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.tertiary)
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                }
                .frame(width: 18)
            }
            .padding(.leading, agent.isSubagent ? 18 : 0)
            .padding(8)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)

            if let ask = agent.ask {
                AskBar(ask: ask)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            }

            if expanded {
                AgentDetail(agent: agent)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.primary.opacity(expanded ? 0.06 : (hover ? 0.04 : 0))))
        .onHover { hover = $0 }
        .opacity(agent.state == .idle ? 0.55 : 1)
    }
}

/// Allow / Deny for a permission prompt, the same choice the terminal is offering.
struct AskBar: View {
    var ask: PendingAsk
    @State private var sent = false

    var body: some View {
        HStack(spacing: 8) {
            Text(ask.summary)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.primary.opacity(0.8))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            button("Deny", tint: .secondary, filled: false) { Asks.answer(ask, allow: false) }
            button("Allow", tint: .orange, filled: true) { Asks.answer(ask, allow: true) }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.orange.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.orange.opacity(0.35), lineWidth: 1))
        .disabled(sent)
        .opacity(sent ? 0.5 : 1)
        .onChange(of: ask.id) { _ in sent = false }
    }

    private func button(_ title: String, tint: Color, filled: Bool, action: @escaping () -> Void) -> some View {
        Button { sent = true; action() } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background(Capsule().fill(filled ? tint : Color.primary.opacity(0.08)))
                .foregroundStyle(filled ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

struct StatusTag: View {
    var agent: Agent
    var body: some View {
        let text: String = {
            if let p = agent.progress, agent.state != .done, !agent.todos.isEmpty || !agent.children.isEmpty {
                return "\(Int((p * 100).rounded()))%"
            }
            return agent.state.label
        }()
        Text(text)
            .font(.system(size: 10, weight: .semibold).monospacedDigit())
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Capsule().fill(tint.opacity(0.16)))
            .foregroundStyle(tint)
    }
    private var tint: Color {
        switch agent.state {
        case .needsYou: return .orange
        case .done: return .green
        case .idle: return .secondary
        default: return agent.family.color
        }
    }
}

struct ProgressBar: View {
    @Environment(\.botClock) private var clock
    var value: Double?
    var color: Color
    var active: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.09))
                if let value {
                    Capsule().fill(color.gradient)
                        .frame(width: max(5, w * value))
                        .animation(.easeOut(duration: 0.4), value: value)
                }
                if value == nil || active {
                    TimelineView(.animation(minimumInterval: 1 / 30, paused: !active)) { tl in
                        let t = clock ?? tl.date.timeIntervalSinceReferenceDate
                        let phase = (t * 0.55).truncatingRemainder(dividingBy: 1)
                        let seg = w * 0.32
                        Capsule()
                            .fill(LinearGradient(colors: [color.opacity(0), color.opacity(value == nil ? 0.95 : 0.5), color.opacity(0)],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: seg)
                            .offset(x: -seg + (w + seg) * phase)
                    }
                    .clipShape(Capsule())
                }
            }
        }
    }
}

struct AgentDetail: View {
    var agent: Agent

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            VStack(alignment: .leading, spacing: 10) {
                Text(agent.title)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.primary.opacity(0.85))
                    .lineLimit(4)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(agent.family.color.opacity(0.10)))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(agent.family.color).frame(width: 2.5).clipShape(Capsule()).padding(.vertical, 6)
                    }

                if !agent.todos.isEmpty { tasks }

                if let running = agent.runningStep, let cmd = running.command {
                    command(cmd, since: running.started, now: tl.date)
                }

                if !agent.steps.isEmpty { steps(now: tl.date) }

                HStack(spacing: 6) {
                    if !agent.children.isEmpty {
                        Label("\(agent.childrenFinished)/\(agent.children.count) subagents done", systemImage: "person.2")
                    }
                    Spacer()
                    Text(agent.state.isActive ? "live" : "last active \(ago(agent.lastActivity, now: tl.date))")
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
            }
        }
    }

    private var tasks: some View {
        let done = agent.todos.filter { $0.status == .completed }.count
        return VStack(alignment: .leading, spacing: 5) {
            sectionTitle("Tasks", "\(done)/\(agent.todos.count)")
            ForEach(agent.todos) { t in
                HStack(alignment: .top, spacing: 7) {
                    switch t.status {
                    case .completed:
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    case .inProgress:
                        Spinner(color: agent.family.color).frame(width: 11, height: 11).padding(.top, 1)
                    case .pending:
                        Image(systemName: "circle").foregroundStyle(.tertiary)
                    }
                    Text(t.status == .inProgress ? (t.activeForm ?? t.content) : t.content)
                        .foregroundStyle(t.status == .completed ? .secondary : .primary)
                        .strikethrough(t.status == .completed, color: .secondary)
                        .lineLimit(2)
                }
                .font(.system(size: 11))
            }
        }
    }

    private func command(_ cmd: String, since: Date, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            sectionTitle("Running now", duration(now.timeIntervalSince(since)))
            HStack(alignment: .top, spacing: 6) {
                Spinner(color: agent.family.color).frame(width: 10, height: 10).padding(.top, 2)
                Text("$ " + cmd)
                    .font(.system(size: 10.5, design: .monospaced))
                    .lineLimit(4)
                    .textSelection(.enabled)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.78)))
            .foregroundStyle(Color(red: 0.85, green: 0.95, blue: 0.85))
        }
    }

    private func steps(now: Date) -> some View {
        let recent = Array(agent.steps.suffix(7))
        let hidden = agent.steps.count - recent.count
        return VStack(alignment: .leading, spacing: 4) {
            sectionTitle("Steps", "\(agent.steps.count)" + (hidden > 0 ? " · last \(recent.count)" : ""))
            ForEach(recent) { s in
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Group {
                        if s.finished == nil {
                            Spinner(color: agent.family.color).frame(width: 9, height: 9)
                        } else if s.failed {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                        } else {
                            Image(systemName: icon(s.tool)).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: 12)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(s.title).lineLimit(1)
                        if let c = s.command, s.finished != nil {
                            Text("$ " + c.replacingOccurrences(of: "\n", with: " "))
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 4)
                    Text(duration((s.finished ?? now).timeIntervalSince(s.started)))
                        .font(.system(size: 9.5).monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
                .font(.system(size: 11))
            }
        }
    }

    private func sectionTitle(_ a: String, _ b: String) -> some View {
        HStack {
            Text(a.uppercased()).font(.system(size: 9.5, weight: .bold)).kerning(0.6)
            Spacer()
            Text(b).font(.system(size: 9.5).monospacedDigit())
        }
        .foregroundStyle(.secondary)
    }

    private func icon(_ tool: String) -> String {
        switch tool {
        case "Bash": return "terminal"
        case "Read": return "doc.text"
        case "Edit", "MultiEdit", "Write", "NotebookEdit": return "pencil"
        case "Grep", "Glob", "ToolSearch": return "magnifyingglass"
        case "Agent", "Task": return "person.2"
        case "WebSearch", "WebFetch": return "globe"
        case "TodoWrite": return "checklist"
        case "Artifact": return "doc.richtext"
        default: return "checkmark"
        }
    }
}

struct Spinner: View {
    var color: Color
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let angle = (tl.date.timeIntervalSinceReferenceDate * 360).truncatingRemainder(dividingBy: 360)
            Circle().trim(from: 0, to: 0.72)
                .stroke(color, style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .rotationEffect(.degrees(angle))
        }
    }
}

func duration(_ s: TimeInterval) -> String {
    let s = max(0, Int(s))
    if s < 60 { return "\(s)s" }
    if s < 3600 { return "\(s / 60)m \(s % 60)s" }
    return "\(s / 3600)h \(s % 3600 / 60)m"
}

func ago(_ d: Date, now: Date) -> String {
    let s = Int(now.timeIntervalSince(d))
    if s < 60 { return "just now" }
    if s < 3600 { return "\(s / 60)m ago" }
    if s < 86400 { return "\(s / 3600)h ago" }
    let d = s / 86400
    return d == 1 ? "1 day ago" : "\(d) days ago"
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
