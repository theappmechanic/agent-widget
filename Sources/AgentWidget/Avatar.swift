import SwiftUI

/// What an agent wears. Body colour comes from its model; the rest is unique per agent.
struct AvatarStyle: Hashable {
    enum Head: Int, CaseIterable { case none, topHat, cap, beanie, crown, partyHat, wizardHat, headphones, flower, bow, sprout }
    enum Face: Int, CaseIterable { case none, glasses, sunglasses, monocle, bowtie }
    enum Eyes: Int, CaseIterable { case round, happy, wide }

    var head: Head
    /// Which of its provider's 8 colour sets it wears (see BotPalette.variants).
    var look = 0
    var face: Face
    var eyes: Eyes

    static var combinations: Int { Head.allCases.count * Face.allCases.count * Eyes.allCases.count }

    var index: Int { (head.rawValue * Face.allCases.count + face.rawValue) * Eyes.allCases.count + eyes.rawValue }

    init(head: Head, face: Face, eyes: Eyes) { self.head = head; self.face = face; self.eyes = eyes }

    init(index raw: Int) {
        let i = ((raw % Self.combinations) + Self.combinations) % Self.combinations
        eyes = Eyes(rawValue: i % Eyes.allCases.count)!
        let rest = i / Eyes.allCases.count
        face = Face(rawValue: rest % Face.allCases.count)!
        head = Head(rawValue: rest / Face.allCases.count)!
    }

    /// Stable across launches: the same session always gets the same look.
    static func from(seed: String) -> AvatarStyle {
        var h: UInt64 = 1469598103934665603
        for b in seed.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        // Spread neighbouring numbers across heads first so look-alikes are rare.
        let head = Int(h % UInt64(Head.allCases.count))
        let face = Int((h / 16) % UInt64(Face.allCases.count))
        let eyes = Int((h / 256) % UInt64(Eyes.allCases.count))
        var s = AvatarStyle(head: Head(rawValue: head)!, face: Face(rawValue: face)!, eyes: Eyes(rawValue: eyes)!)
        s.look = Int((h / 4096) % 1000)
        return s
    }

    /// First option at or after `start` that is not in use; wraps round. Falls back to the start one.
    static func pick<T: Hashable>(from options: [T], start: Int, avoiding used: Set<T>) -> T {
        let n = options.count
        for k in 0..<n {
            let o = options[(start + k) % n]
            if !used.contains(o) { return o }
        }
        return options[start % n]
    }
}

/// Loads the robot layer images. In the app they sit in Contents/Resources/Icons;
/// with `swift run` they are read from the source folder.
enum AvatarIcons {
    private static var cache: [String: NSImage] = [:]
    private static let dirs: [URL] = [
        Bundle.main.resourceURL?.appendingPathComponent("Icons"),
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Icons"),
    ].compactMap { $0 }

    /// A robot layer mask (white with alpha), tinted when drawn.
    static func layer(_ name: String) -> NSImage? {
        if let i = cache[name] { return i }
        for d in dirs {
            if let i = NSImage(contentsOf: d.appendingPathComponent(name + ".png")) { cache[name] = i; return i }
        }
        return nil
    }
}

/// A small character: Mochi or Nori in its provider's colours, alive via BotMotion.
struct AvatarView: View {
    var style: AvatarStyle
    var color: Color
    var provider: Provider = .claude
    @AppStorage(CharacterKind.key) private var character = CharacterKind.box.rawValue
    @Environment(\.botClock) private var clock
    var size: CGFloat = 36
    var state: AgentState = .done
    var animate = true
    /// When it entered `state` / first appeared. Nil = long ago (no hop, no grow-in).
    var since: Date? = nil
    var born: Date? = nil
    /// The agent itself, when there is one: what it is doing right now changes the eyes.
    var agent: Agent? = nil

    var body: some View {
        Group {
            if let clock { frame(at: clock) }
            else {
                TimelineView(.animation(minimumInterval: 1 / 60, paused: !animate)) { tl in
                    frame(at: tl.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if state == .needsYou {
                Circle().fill(Color.orange).frame(width: size * 0.28, height: size * 0.28)
                    .overlay(Text("!").font(.system(size: size * 0.2, weight: .heavy)).foregroundStyle(.white))
            }
        }
    }

    private func frame(at t: Double) -> some View {
        let pose = animate || clock != nil
            ? BotMotion.pose(t: t, state: state,
                             since: since?.timeIntervalSinceReferenceDate ?? -1e6,
                             born: born?.timeIntervalSinceReferenceDate ?? -1e6,
                             seed: style.index &+ style.look &* 31,
                             activity: agent.map { BotActivity.of($0, now: t) } ?? .none)
            : BotPose.still
        let v = BotPalette.variants(provider)
        let palette = v[((style.look % v.count) + v.count) % v.count]
        return Group {
            if character == CharacterKind.robot.rawValue {
                BotView(palette: palette, style: style, pose: pose)
            } else {   // Mochi, the default (also for any older saved choice)
                BoxBotView(palette: palette, provider: provider, style: style, pose: pose)
            }
        }
        .frame(width: size, height: size)
    }
}

struct AvatarPainter {
    var style: AvatarStyle
    var color: Color
    var blink: Bool
    var state: AgentState
    /// Ink for face items; robots pass their eye colour so items stay visible on dark screens.
    var faceInk: Color? = nil
    /// Shine on sunglasses; the screen colour when the lenses are light.
    var faceGlint: Color? = nil

    private let ink = Color(red: 0.13, green: 0.13, blue: 0.17)
    private let felt = Color(red: 0.19, green: 0.19, blue: 0.24)
    private let gold = Color(red: 0.98, green: 0.77, blue: 0.22)

    // MARK: face accessories

    func face(_ c: inout GraphicsContext) {
        switch style.face {
        case .none: break
        case .glasses:   // big round lenses, almost touching at the bridge
            for x in [14.0, 26.0] {
                c.stroke(Path(ellipseIn: CGRect(x: x - 5.3, y: 18.7, width: 10.6, height: 10.6)), with: .color(faceInk ?? ink), lineWidth: 1.5)
            }
            faceLine(&c, 19.3, 24, 20.7, 24, 1.5)
            faceLine(&c, 8.7, 23, 5.5, 21.5, 1.3)
            faceLine(&c, 31.3, 23, 34.5, 21.5, 1.3)
        case .sunglasses:   // wide dark lenses
            for x in [14.1, 25.9] {
                c.fill(Path(roundedRect: CGRect(x: x - 5.7, y: 20.5, width: 11.4, height: 7.4), cornerRadius: 3), with: .color(faceInk ?? ink))
                c.fill(Path(roundedRect: CGRect(x: x - 4.2, y: 21.6, width: 3.6, height: 1.6), cornerRadius: 0.8), with: .color((faceGlint ?? .white).opacity(0.5)))
            }
            faceLine(&c, 19.6, 22.4, 20.4, 22.4, 1.6)
            faceLine(&c, 8.4, 22.4, 5.5, 21.4, 1.3)
            faceLine(&c, 31.6, 22.4, 34.5, 21.4, 1.3)
        case .monocle:
            c.stroke(Path(ellipseIn: CGRect(x: 20.6, y: 19.6, width: 8.8, height: 8.8)), with: .color(gold), lineWidth: 1.5)
            var chain = Path()
            chain.move(to: CGPoint(x: 28.5, y: 27)); chain.addQuadCurve(to: CGPoint(x: 31, y: 36), control: CGPoint(x: 32, y: 31))
            c.stroke(chain, with: .color(gold), style: StrokeStyle(lineWidth: 0.8, dash: [1.2, 0.8]))
        case .bowtie:
            let red = Color(red: 0.86, green: 0.18, blue: 0.27)
            var b = Path()
            b.move(to: CGPoint(x: 20, y: 36.5)); b.addLine(to: CGPoint(x: 14.5, y: 33.5)); b.addLine(to: CGPoint(x: 14.5, y: 39.5)); b.closeSubpath()
            b.move(to: CGPoint(x: 20, y: 36.5)); b.addLine(to: CGPoint(x: 25.5, y: 33.5)); b.addLine(to: CGPoint(x: 25.5, y: 39.5)); b.closeSubpath()
            c.fill(b, with: .color(red))
            c.fill(Path(roundedRect: CGRect(x: 18.5, y: 35, width: 3, height: 3), cornerRadius: 1), with: .color(red.opacity(0.75)))
        }
    }

    // MARK: head accessories

    /// Just the hat (robots wear these). Headphones are drawn by each robot to fit its own head.
    func drawHat(_ c: inout GraphicsContext) {
        if style.head == .headphones { return }
        head(&c)
    }

    /// Headphones for a robot: a band over the head ending in two cups.
    static func headphones(_ c: inout GraphicsContext, band: Path, cups: [CGRect], radius: Double, width: Double) {
        let felt = Color(red: 0.19, green: 0.19, blue: 0.24)
        c.stroke(band, with: .color(felt), style: StrokeStyle(lineWidth: width, lineCap: .round))
        for r in cups {
            c.fill(Path(roundedRect: r, cornerRadius: radius), with: .color(felt))
            c.fill(Path(roundedRect: r.insetBy(dx: r.width * 0.28, dy: r.height * 0.2), cornerRadius: radius * 0.5),
                   with: .color(Color(red: 0.98, green: 0.45, blue: 0.5)))
        }
    }

    private func head(_ c: inout GraphicsContext) {
        switch style.head {
        case .none: break
        case .topHat:
            c.fill(Path(roundedRect: CGRect(x: 7.5, y: 11, width: 25, height: 3.2), cornerRadius: 1.6), with: .color(felt))
            c.fill(Path(roundedRect: CGRect(x: 12, y: 0.5, width: 16, height: 12), cornerRadius: 1.5), with: .color(felt))
            c.fill(Path(CGRect(x: 12, y: 8, width: 16, height: 2.4)), with: .color(Color(red: 0.86, green: 0.18, blue: 0.27)))
        case .cap:
            let capColor = Color(red: 0.12, green: 0.2, blue: 0.38)
            var dome = Path()
            dome.move(to: CGPoint(x: 8, y: 15))
            dome.addCurve(to: CGPoint(x: 32, y: 15), control1: CGPoint(x: 8, y: 3), control2: CGPoint(x: 32, y: 3))
            dome.closeSubpath()
            c.fill(dome, with: .color(capColor))
            var brim = Path()
            brim.move(to: CGPoint(x: 26, y: 13)); brim.addQuadCurve(to: CGPoint(x: 39, y: 15.5), control: CGPoint(x: 35, y: 11.5))
            brim.addLine(to: CGPoint(x: 26, y: 15.5)); brim.closeSubpath()
            c.fill(brim, with: .color(capColor.opacity(0.85)))
            c.fill(Path(ellipseIn: CGRect(x: 18.8, y: 5, width: 2.4, height: 2)), with: .color(.white.opacity(0.7)))
        case .beanie:
            let wool = Color(red: 0.93, green: 0.36, blue: 0.42)
            var dome = Path()
            dome.move(to: CGPoint(x: 7.5, y: 14))
            dome.addCurve(to: CGPoint(x: 32.5, y: 14), control1: CGPoint(x: 8, y: 2), control2: CGPoint(x: 32, y: 2))
            dome.closeSubpath()
            c.fill(dome, with: .color(wool))
            c.fill(Path(roundedRect: CGRect(x: 7, y: 11.5, width: 26, height: 4.5), cornerRadius: 2), with: .color(wool.opacity(0.75)))
            c.fill(Path(ellipseIn: CGRect(x: 17, y: 0.5, width: 6, height: 6)), with: .color(.white))
        case .crown:
            var p = Path()
            p.move(to: CGPoint(x: 9.5, y: 14.5))
            p.addLines([CGPoint(x: 9.5, y: 6), CGPoint(x: 14.5, y: 10), CGPoint(x: 20, y: 3),
                        CGPoint(x: 25.5, y: 10), CGPoint(x: 30.5, y: 6), CGPoint(x: 30.5, y: 14.5)])
            p.closeSubpath()
            c.fill(p, with: .color(gold))
            c.fill(Path(ellipseIn: CGRect(x: 18.6, y: 9.5, width: 2.8, height: 2.8)), with: .color(Color(red: 0.86, green: 0.18, blue: 0.27)))
        case .partyHat:
            var p = Path()
            p.move(to: CGPoint(x: 12, y: 14.5)); p.addLine(to: CGPoint(x: 20, y: 1.5)); p.addLine(to: CGPoint(x: 28, y: 14.5)); p.closeSubpath()
            c.fill(p, with: .color(Color(red: 0.98, green: 0.45, blue: 0.7)))
            for (y, w) in [(6.5, 4.0), (10.5, 9.0)] {
                c.fill(Path(CGRect(x: 20 - w / 2 - 1, y: y, width: w + 2, height: 1.8)), with: .color(gold))
            }
            c.fill(Path(ellipseIn: CGRect(x: 18, y: -0.5, width: 4, height: 4)), with: .color(gold))
        case .wizardHat:
            let cloth = Color(red: 0.27, green: 0.22, blue: 0.55)
            c.fill(Path(ellipseIn: CGRect(x: 6, y: 11, width: 28, height: 5)), with: .color(cloth))
            var p = Path()
            p.move(to: CGPoint(x: 11, y: 13.5))
            p.addQuadCurve(to: CGPoint(x: 27, y: 0), control: CGPoint(x: 17, y: 4))
            p.addQuadCurve(to: CGPoint(x: 29, y: 13.5), control: CGPoint(x: 25, y: 6))
            p.closeSubpath()
            c.fill(p, with: .color(cloth))
            star(&c, at: CGPoint(x: 20, y: 9), r: 2.2)
        case .headphones:
            c.fill(Path(roundedRect: CGRect(x: 2.5, y: 18, width: 6, height: 10), cornerRadius: 2.5), with: .color(felt))
            c.fill(Path(roundedRect: CGRect(x: 31.5, y: 18, width: 6, height: 10), cornerRadius: 2.5), with: .color(felt))
        case .flower:
            let petal = Color(red: 1.0, green: 0.55, blue: 0.75)
            let center = CGPoint(x: 29, y: 12)
            for i in 0..<5 {
                let a = Double(i) / 5 * 2 * .pi
                let p = CGPoint(x: center.x + cos(a) * 3, y: center.y + sin(a) * 3)
                c.fill(Path(ellipseIn: CGRect(x: p.x - 2.4, y: p.y - 2.4, width: 4.8, height: 4.8)), with: .color(petal))
            }
            c.fill(Path(ellipseIn: CGRect(x: center.x - 1.8, y: center.y - 1.8, width: 3.6, height: 3.6)), with: .color(gold))
        case .bow:
            let red = Color(red: 0.86, green: 0.18, blue: 0.27)
            var b = Path()
            b.move(to: CGPoint(x: 12, y: 12)); b.addLine(to: CGPoint(x: 6.5, y: 8)); b.addLine(to: CGPoint(x: 6.5, y: 16)); b.closeSubpath()
            b.move(to: CGPoint(x: 12, y: 12)); b.addLine(to: CGPoint(x: 17.5, y: 8)); b.addLine(to: CGPoint(x: 17.5, y: 16)); b.closeSubpath()
            c.fill(b, with: .color(red))
            c.fill(Path(ellipseIn: CGRect(x: 10.3, y: 10.3, width: 3.4, height: 3.4)), with: .color(red.opacity(0.8)))
        case .sprout:
            let leaf = Color(red: 0.3, green: 0.72, blue: 0.35)
            var stem = Path()
            stem.move(to: CGPoint(x: 20, y: 13.5)); stem.addQuadCurve(to: CGPoint(x: 20, y: 6), control: CGPoint(x: 21.5, y: 10))
            c.stroke(stem, with: .color(leaf), lineWidth: 1.4)
            var l1 = Path()
            l1.move(to: CGPoint(x: 20, y: 7)); l1.addQuadCurve(to: CGPoint(x: 13, y: 4), control: CGPoint(x: 15, y: 8.5))
            l1.addQuadCurve(to: CGPoint(x: 20, y: 7), control: CGPoint(x: 17, y: 2.5))
            var l2 = Path()
            l2.move(to: CGPoint(x: 20, y: 6.5)); l2.addQuadCurve(to: CGPoint(x: 26.5, y: 2.5), control: CGPoint(x: 25, y: 7))
            l2.addQuadCurve(to: CGPoint(x: 20, y: 6.5), control: CGPoint(x: 22, y: 1.5))
            c.fill(l1, with: .color(leaf)); c.fill(l2, with: .color(leaf))
        }
    }

    private func line(_ c: inout GraphicsContext, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ w: Double) {
        var p = Path(); p.move(to: CGPoint(x: x1, y: y1)); p.addLine(to: CGPoint(x: x2, y: y2))
        c.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: w, lineCap: .round))
    }

    private func faceLine(_ c: inout GraphicsContext, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ w: Double) {
        var p = Path(); p.move(to: CGPoint(x: x1, y: y1)); p.addLine(to: CGPoint(x: x2, y: y2))
        c.stroke(p, with: .color(faceInk ?? ink), style: StrokeStyle(lineWidth: w, lineCap: .round))
    }

    private func star(_ c: inout GraphicsContext, at p: CGPoint, r: Double) {
        var s = Path()
        for i in 0..<10 {
            let a = Double(i) * .pi / 5 - .pi / 2
            let rr = i.isMultiple(of: 2) ? r : r * 0.45
            let pt = CGPoint(x: p.x + cos(a) * rr, y: p.y + sin(a) * rr)
            if i == 0 { s.move(to: pt) } else { s.addLine(to: pt) }
        }
        s.closeSubpath()
        c.fill(s, with: .color(gold))
    }
}
