import SwiftUI

/// Which character set the widget draws. Chosen from the menu bar; the box robot is the default.
enum CharacterKind: String, CaseIterable {
    case box, robot   // menu order: Mochi (Classic, the box), Nori (Modern, round)
    static let key = "character"
    static var current: CharacterKind {
        UserDefaults.standard.string(forKey: key).flatMap(CharacterKind.init(rawValue:)) ?? .box
    }
    var title: String {
        switch self {
        case .box: return "Mochi (Classic)"
        case .robot: return "Nori (Modern)"
        }
    }
}

/// Colours for one robot. The layers come from art/bot-icon.png (cut by tools/cut_bot.py).
struct BotPalette {
    var shell: Color, line: Color, screen: Color, eyes: Color, accent: Color, ears: Color, earcaps: Color

    static let layers = ["shell", "ears", "earcaps", "accent", "screen", "eyes", "line"]

    /// Glasses and sunglasses: dark ink on a light screen, the (light) eye colour on a dark one.
    var faceInk: Color { screen.isDark ? eyes : Color(red: 0.13, green: 0.13, blue: 0.17) }
    var faceGlint: Color { screen.isDark ? screen : .white }

    func color(_ layer: String) -> Color {
        switch layer {
        case "shell": return shell
        case "line": return line
        case "screen": return screen
        case "eyes": return eyes
        case "accent": return accent
        case "ears": return ears
        default: return earcaps
        }
    }

    /// Eight looks per provider. The shell keeps the provider colour (Claude orange, GPT blue,
    /// Grok black and white); borders, visor and trims change.
    static func variants(_ p: Provider) -> [BotPalette] {
        let ink = Color(red: 0.12, green: 0.12, blue: 0.16)
        let cream = Color(red: 1.0, green: 0.95, blue: 0.90)
        let white = Color.white
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        let blue = c(0.18, 0.36, 0.90), navy = c(0.10, 0.17, 0.42), teal = c(0.10, 0.62, 0.60)
        let yellow = c(0.98, 0.76, 0.18), pink = c(0.95, 0.40, 0.62), purple = c(0.50, 0.33, 0.85)
        let green = c(0.25, 0.68, 0.38), orange = c(0.91, 0.46, 0.22)
        switch p {
        case .claude:
            let o = orange, deep = c(0.62, 0.25, 0.08), light = c(1.0, 0.80, 0.64)
            return [
                BotPalette(shell: o, line: ink, screen: cream, eyes: ink, accent: blue, ears: o, earcaps: blue),
                BotPalette(shell: o, line: blue, screen: cream, eyes: navy, accent: blue, ears: o, earcaps: blue),
                BotPalette(shell: white, line: o, screen: light, eyes: deep, accent: o, ears: white, earcaps: o),
                BotPalette(shell: o, line: ink, screen: ink, eyes: light, accent: o, ears: ink, earcaps: o),
                BotPalette(shell: o, line: navy, screen: cream, eyes: navy, accent: teal, ears: teal, earcaps: o),
                BotPalette(shell: o, line: deep, screen: cream, eyes: deep, accent: yellow, ears: o, earcaps: yellow),
                BotPalette(shell: light, line: o, screen: white, eyes: deep, accent: purple, ears: o, earcaps: purple),
                BotPalette(shell: o, line: ink, screen: cream, eyes: ink, accent: green, ears: green, earcaps: o),
            ]
        case .gpt:   // a calmer blue than the old (0.18, 0.36, 0.90), easier on the eyes
            let b = c(0.357, 0.498, 0.820), deep = c(0.247, 0.373, 0.659), light = c(0.788, 0.839, 0.949), ice = c(0.933, 0.949, 0.984)
            return [
                BotPalette(shell: b, line: ink, screen: ice, eyes: ink, accent: orange, ears: b, earcaps: orange),
                BotPalette(shell: b, line: orange, screen: ice, eyes: deep, accent: orange, ears: b, earcaps: orange),
                BotPalette(shell: white, line: b, screen: light, eyes: deep, accent: b, ears: white, earcaps: b),
                BotPalette(shell: b, line: ink, screen: ink, eyes: light, accent: b, ears: ink, earcaps: b),
                BotPalette(shell: b, line: deep, screen: ice, eyes: deep, accent: yellow, ears: yellow, earcaps: b),
                BotPalette(shell: b, line: deep, screen: ice, eyes: deep, accent: teal, ears: b, earcaps: teal),
                BotPalette(shell: light, line: b, screen: white, eyes: deep, accent: pink, ears: b, earcaps: pink),
                BotPalette(shell: b, line: ink, screen: ice, eyes: ink, accent: green, ears: green, earcaps: b),
            ]
        case .grok:
            let g1 = c(0.82, 0.82, 0.84), g2 = c(0.45, 0.45, 0.48), black = c(0.08, 0.08, 0.09)
            return [
                BotPalette(shell: white, line: black, screen: g1, eyes: black, accent: black, ears: white, earcaps: black),
                BotPalette(shell: black, line: white, screen: g2, eyes: white, accent: white, ears: black, earcaps: white),
                BotPalette(shell: white, line: black, screen: black, eyes: white, accent: black, ears: black, earcaps: white),
                BotPalette(shell: g1, line: black, screen: white, eyes: black, accent: g2, ears: g1, earcaps: g2),
                BotPalette(shell: black, line: g1, screen: white, eyes: black, accent: g1, ears: g2, earcaps: white),
                BotPalette(shell: white, line: g2, screen: g1, eyes: black, accent: g2, ears: white, earcaps: g2),
                BotPalette(shell: g2, line: black, screen: white, eyes: black, accent: white, ears: g2, earcaps: white),
                BotPalette(shell: white, line: black, screen: white, eyes: black, accent: g2, ears: g1, earcaps: black),
            ]
        }
    }
}

/// The robot: tinted layers, with a hat drawn on top, posed by BotMotion.
struct BotView: View {
    var palette: BotPalette
    var style: AvatarStyle
    var pose = BotPose.still

    // Where things sit in robot space: art/bot-icon.png points mapped through cut_bot.py's crop (bbox 78–1166 × 108–1186, side 1096) into the 34-unit layer rect at x 3, y 6.
    static let eyeY = 28.06, eyeXs = [14.66, 25.21], eyeW = 4.0, eyeH = 5.7
    static let antenna = CGPoint(x: 30.95, y: 9.75)
    static let antennaPivot = CGPoint(x: 26.92, y: 15.44)

    /// The antenna's outline in layer space (1254 units across the layer images); a deeper copy is
    /// drawn than the hole cut in the body, so a tilt never opens a gap at its base.
    static func antennaShape(bottom: Double) -> Path {
        let pts: [(Double, Double)] = [(806, bottom), (806, 258.6), (876.4, 167), (876.4, -16), (1185.4, -16),
                                       (1185.4, 292.9), (1019.4, 292.9), (985.1, 287.2), (973.7, 333), (960, bottom)]
        var p = Path()
        for (i, q) in pts.enumerated() {
            let pt = CGPoint(x: 3 + q.0 * 34 / 1254, y: 6 + q.1 * 34 / 1254)
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }

    var body: some View {
        Canvas { ctx, sz in
            let k = sz.width / 40
            ctx.scaleBy(x: k, y: k)
            let p = pose
            // Pivot on the feet: lift, tilt, squash and stretch, spin, grow in.
            ctx.translateBy(x: 20, y: 40 - p.lift)
            ctx.rotate(by: .radians(p.tilt))
            ctx.scaleBy(x: p.squashX * p.pop * p.spin, y: p.squashY * p.pop)
            ctx.translateBy(x: -20, y: -40)

            let rect = CGRect(x: 3, y: 6, width: 34, height: 34)
            func layers(_ c: GraphicsContext) {
                for layer in BotPalette.layers where layer != "eyes" {
                    guard let img = AvatarIcons.layer("bot-\(layer)") else { continue }
                    var g = c
                    g.addFilter(.colorMultiply(palette.color(layer)))
                    g.draw(Image(nsImage: img), in: rect)
                }
            }
            // The antenna is cut out of the art so it can swing about its base.
            var ant = ctx
            ant.translateBy(x: Self.antennaPivot.x, y: Self.antennaPivot.y)
            ant.rotate(by: .degrees(p.antenna * 0.7))
            ant.translateBy(x: -Self.antennaPivot.x, y: -Self.antennaPivot.y)
            if p.glow > 0.01 {   // halo behind the antenna ball
                let a = Self.antenna, r = 3.2 + 2.6 * p.glow
                ant.fill(Path(ellipseIn: CGRect(x: a.x - r, y: a.y - r, width: r * 2, height: r * 2)),
                         with: .radialGradient(Gradient(colors: [palette.accent.opacity(0.55 * p.glow), palette.accent.opacity(0)]),
                                               center: a, startRadius: 1.5, endRadius: r))
            }
            var body = ctx
            var hole = Path(rect.insetBy(dx: -4, dy: -6)); hole.addPath(Self.antennaShape(bottom: 348))
            body.clip(to: hole, style: FillStyle(eoFill: true))
            layers(body)
            var stalk = ant
            stalk.clip(to: Self.antennaShape(bottom: 366))
            layers(stalk)
            if p.glow > 0.01 {   // the ball lights up
                let a = Self.antenna
                ant.fill(Path(ellipseIn: CGRect(x: a.x - 1.3, y: a.y - 1.6, width: 2, height: 1.6)),
                         with: .color(.white.opacity(0.6 * p.glow)))
            }
            // The art has outlines around its eyes; cover them so the eyes can move, then draw them live.
            for x in Self.eyeXs {
                ctx.fill(Path(roundedRect: CGRect(x: x - 2.9, y: Self.eyeY - 3.93, width: 5.8, height: 7.86), cornerRadius: 2.9),
                         with: .color(palette.screen))
            }
            drawEyes(&ctx)
            // Hats were drawn for a head whose top is at y≈13; the robot's dome is a little lower.
            var h = ctx
            h.translateBy(x: 20, y: 15.5)
            h.scaleBy(x: 0.95, y: 0.95)
            h.translateBy(x: -20, y: -13)
            let painter = AvatarPainter(style: style, color: palette.shell, blink: false, state: .done, faceInk: palette.faceInk, faceGlint: palette.faceGlint)
            painter.drawHat(&h)
            if style.head == .headphones {
                var band = Path()
                band.move(to: CGPoint(x: 5.8, y: 26)); band.addCurve(to: CGPoint(x: 34.2, y: 26), control1: CGPoint(x: 5, y: 7), control2: CGPoint(x: 35, y: 7))
                AvatarPainter.headphones(&ctx, band: band, cups: [CGRect(x: 2.8, y: 22.5, width: 5.6, height: 11), CGRect(x: 31.6, y: 22.5, width: 5.6, height: 11)],
                                         radius: 2.4, width: 2.4)
            }
            // Face items (glasses, monocle, moustache, bow tie) were drawn for eyes at (15, 24) and (25, 24).
            if style.face != .none {
                var f = ctx
                if style.face == .bowtie {
                    f.translateBy(x: 20, y: 38.6); f.scaleBy(x: 0.8, y: 0.8); f.translateBy(x: -20, y: -36.5)
                } else {
                    f.translateBy(x: 19.94, y: Self.eyeY); f.scaleBy(x: 1.055, y: 1.055); f.translateBy(x: -20, y: -24)
                }
                painter.face(&f)
            }

            if let n = p.dots {   // thinking …
                for i in 0..<3 {
                    let on = i < n
                    ctx.fill(Path(ellipseIn: CGRect(x: 33 + Double(i) * 2.4, y: 4.5 - (on ? 0.6 : 0), width: 1.7, height: 1.7)),
                             with: .color(palette.line.opacity(on ? 0.85 : 0.25)))
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if let z = pose.zzz {   // sleeping z, drifting up and fading
                GeometryReader { g in
                    let k = g.size.width / 40
                    Text("z").font(.system(size: (4 + 3 * z) * k, weight: .heavy, design: .rounded))
                        .foregroundStyle(palette.line.opacity(sin(.pi * z) * 0.8))
                        .position(x: (5 - 2 * z) * k, y: (14 - 10 * z) * k)
                }
            }
        }
    }

    private func drawEyes(_ ctx: inout GraphicsContext) {
        let p = pose
        let ink = GraphicsContext.Shading.color(palette.eyes)
        let dx = p.eyeShiftX * 1.3, dy = p.eyeShiftY * 0.95
        switch p.eyes {
        case .happy:     // ^ ^
            for x in Self.eyeXs {
                var a = Path()
                a.move(to: CGPoint(x: x - 2, y: Self.eyeY + 1))
                a.addQuadCurve(to: CGPoint(x: x + 2, y: Self.eyeY + 1), control: CGPoint(x: x, y: Self.eyeY - 2.6))
                ctx.stroke(a, with: ink, style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            }
        case .closed:    // sleepy, curved down
            for x in Self.eyeXs {
                var a = Path()
                a.move(to: CGPoint(x: x - 1.8, y: Self.eyeY))
                a.addQuadCurve(to: CGPoint(x: x + 1.8, y: Self.eyeY), control: CGPoint(x: x, y: Self.eyeY + 1.6))
                ctx.stroke(a, with: ink, style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            }
        case .normal, .wide, .squint, .worried:
            let w = 4.04 * (p.eyes == .wide ? 1.14 : 1)
            let full = 5.75 * (p.eyes == .wide ? 1.14 : p.eyes == .squint ? 0.42 : p.eyes == .worried ? 0.8 : 1)
            let h = max(0.7, full * p.eyeScaleY)
            for (i, x) in Self.eyeXs.enumerated() {
                let r = CGRect(x: x + dx - w / 2, y: Self.eyeY + dy - h / 2, width: w, height: h)
                ctx.fill(Path(roundedRect: r, cornerRadius: min(w, h) / 2), with: ink)
                if p.eyes == .worried {   // brows, inner ends raised
                    let s = i == 0 ? 1.0 : -1.0, cx = x + dx, cy = Self.eyeY + dy
                    var b = Path()
                    b.move(to: CGPoint(x: cx - s * w * 0.62, y: cy - 5.75 * 0.62))
                    b.addLine(to: CGPoint(x: cx + s * w * 0.48, y: cy - 5.75 * 0.86))
                    ctx.stroke(b, with: ink, style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
                }
            }
        }
    }
}

extension Color {
    /// Perceived brightness below the middle: text and marks on it should be light.
    var isDark: Bool {
        guard let c = NSColor(self).usingColorSpace(.sRGB) else { return false }
        return 0.2126 * c.redComponent + 0.7152 * c.greenComponent + 0.0722 * c.blueComponent < 0.43
    }
}
