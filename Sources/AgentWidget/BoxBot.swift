import SwiftUI

/// Mochi, the box robot: a little Mac terminal window that came alive. Character design © The App Mechanic,
/// reserved (see CHARACTERS.md); the code is MIT. Drawn entirely in code on a 100 × 100 grid
/// (feet at y 92): rounded body with a title bar and three traffic-light dots, a cream screen with a faint ">"
/// prompt, two block-cursor eyes, a springy antenna and two stubby feet. Same palettes, hats and face items as
/// the round robot; posed by BotMotion.
struct BoxBotView: View {
    var palette: BotPalette
    var provider: Provider
    var style: AvatarStyle
    var pose = BotPose.still

    static let eyeXs = [41.5, 58.5], eyeY = 63.0, eyeW = 7.8, eyeH = 11.6
    static let antennaBase = CGPoint(x: 61, y: 31), ball = CGPoint(x: 66.5, y: 13)

    /// Claude's box is a warmer, softer orange than the round robot.
    private var shell: Color {
        provider == .claude && palette.shell == BotPalette.variants(.claude)[0].shell
            ? Color(red: 0.851, green: 0.467, blue: 0.341) : palette.shell
    }

    var body: some View {
        Canvas { ctx, sz in
            let k = sz.width / 100
            ctx.scaleBy(x: k, y: k)
            let p = pose
            ctx.translateBy(x: 50, y: 92 - p.lift * 2.5)
            ctx.rotate(by: .radians(p.tilt))
            ctx.scaleBy(x: p.squashX * p.pop * p.spin, y: p.squashY * p.pop)
            ctx.translateBy(x: -50, y: -92)

            let line = palette.line, lw = 2.4
            // antenna, swinging about its base
            var a = ctx
            a.translateBy(x: Self.antennaBase.x, y: Self.antennaBase.y)
            a.rotate(by: .degrees(p.antenna))
            a.translateBy(x: -Self.antennaBase.x, y: -Self.antennaBase.y)
            if p.glow > 0.01 {
                let r = 7 + 4 * p.glow
                a.fill(Path(ellipseIn: CGRect(x: Self.ball.x - r, y: Self.ball.y - r, width: r * 2, height: r * 2)),
                       with: .radialGradient(Gradient(colors: [palette.accent.opacity(0.6 * p.glow), palette.accent.opacity(0)]),
                                             center: Self.ball, startRadius: 3, endRadius: r))
            }
            var stalk = Path()
            stalk.move(to: CGPoint(x: 61, y: 31)); stalk.addCurve(to: CGPoint(x: 65.5, y: 16), control1: CGPoint(x: 61, y: 24), control2: CGPoint(x: 63, y: 19))
            a.stroke(stalk, with: .color(line), style: StrokeStyle(lineWidth: 4.6, lineCap: .round))
            a.stroke(stalk, with: .color(shell), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
            let ballR = CGRect(x: Self.ball.x - 4.6, y: Self.ball.y - 4.6, width: 9.2, height: 9.2)
            a.fill(Path(ellipseIn: ballR), with: .color(palette.accent))
            a.stroke(Path(ellipseIn: ballR), with: .color(line), lineWidth: 2.2)
            a.fill(Path(ellipseIn: CGRect(x: 63.7, y: 10.2, width: 2.6, height: 2.6)), with: .color(.white.opacity(0.7 + 0.3 * p.glow)))

            // feet
            for x in [27.5, 55.5] {
                let f = Path(roundedRect: CGRect(x: x, y: 81, width: 17, height: 11), cornerRadius: 5.5)
                ctx.fill(f, with: .color(palette.earcaps)); ctx.stroke(f, with: .color(line), lineWidth: lw)
            }
            // body, title bar, dots
            let bodyR = CGRect(x: 13, y: 29, width: 74, height: 59)
            let bodyP = Path(roundedRect: bodyR, cornerRadius: 19)
            ctx.fill(bodyP, with: .color(shell))
            var bar = ctx
            bar.clip(to: bodyP)
            bar.fill(Path(CGRect(x: 13, y: 29, width: 74, height: 12.5)), with: .color(palette.ears.mix(with: line, by: 0.2)))
            var bl = Path(); bl.move(to: CGPoint(x: 13, y: 41.5)); bl.addLine(to: CGPoint(x: 87, y: 41.5))
            bar.stroke(bl, with: .color(line), lineWidth: 1.6)
            for (x, c) in [(23.5, Color(red: 1, green: 0.416, blue: 0.361)), (30.2, Color(red: 1, green: 0.745, blue: 0.184)), (36.9, Color(red: 0.173, green: 0.784, blue: 0.29))] {
                let d = Path(ellipseIn: CGRect(x: x - 2.1, y: 33.2, width: 4.2, height: 4.2))
                ctx.fill(d, with: .color(c)); ctx.stroke(d, with: .color(.black.opacity(0.25)), lineWidth: 0.6)
            }
            // screen, shine, prompt
            let scr = Path(roundedRect: CGRect(x: 20.5, y: 46.5, width: 59, height: 34), cornerRadius: 9.5)
            ctx.fill(scr, with: .color(palette.screen)); ctx.stroke(scr, with: .color(line), lineWidth: 2)
            var shine = Path(); shine.move(to: CGPoint(x: 25, y: 51.5)); shine.addQuadCurve(to: CGPoint(x: 28, y: 49.5), control: CGPoint(x: 25.5, y: 49.5)); shine.addLine(to: CGPoint(x: 39, y: 49.5))
            ctx.stroke(shine, with: .color(.white.opacity(0.55)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            var prompt = Path(); prompt.move(to: CGPoint(x: 25.6, y: 54.6)); prompt.addLine(to: CGPoint(x: 27.9, y: 56.4)); prompt.addLine(to: CGPoint(x: 25.6, y: 58.2))
            ctx.stroke(prompt, with: .color(palette.eyes.opacity(0.32)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round))

            drawEyes(&ctx)

            ctx.stroke(bodyP, with: .color(line), lineWidth: lw)

            // hats, headphones and face items: hats were drawn for a 40-unit head topped at y≈13
            let painter = AvatarPainter(style: style, color: shell, blink: false, state: .done, faceInk: palette.faceInk, faceGlint: palette.faceGlint)
            var h = ctx
            h.translateBy(x: 50, y: 30.5); h.scaleBy(x: 2.05, y: 2.05); h.translateBy(x: -20, y: -14.5)
            painter.drawHat(&h)
            if style.head == .headphones {
                var band = Path()
                band.move(to: CGPoint(x: 11.5, y: 56)); band.addCurve(to: CGPoint(x: 88.5, y: 56), control1: CGPoint(x: 9, y: 12), control2: CGPoint(x: 91, y: 12))
                AvatarPainter.headphones(&ctx, band: band, cups: [CGRect(x: 6, y: 46, width: 10, height: 21), CGRect(x: 84, y: 46, width: 10, height: 21)],
                                         radius: 4.5, width: 4.6)
            }
            if style.face != .none {
                var f = ctx
                switch style.face {   // the box has a big screen: glasses, sunglasses and monocle are drawn larger
                case .monocle:   // centred on the right eye
                    f.translateBy(x: Self.eyeXs[1], y: Self.eyeY); f.scaleBy(x: 2.1, y: 2.1); f.translateBy(x: -25, y: -24)
                default:
                    let k = style.face == .glasses ? 2.02 : style.face == .sunglasses ? 2.15 : 1.7
                    f.translateBy(x: 50, y: Self.eyeY); f.scaleBy(x: k, y: k); f.translateBy(x: -20, y: -24)
                }
                painter.face(&f)
            }
            if let n = p.dots {   // thinking …
                for i in 0..<3 {
                    let on = i < n
                    ctx.fill(Path(ellipseIn: CGRect(x: 80 + Double(i) * 5.5, y: 14 - (on ? 1.4 : 0), width: 4, height: 4)),
                             with: .color(line.opacity(on ? 0.85 : 0.25)))
                }
            }
        }
        .overlay(alignment: .topLeading) {
            if let z = pose.zzz {
                GeometryReader { g in
                    let k = g.size.width / 100
                    Text("z").font(.system(size: (10 + 8 * z) * k, weight: .heavy, design: .rounded))
                        .foregroundStyle(palette.line.opacity(sin(.pi * z) * 0.8))
                        .position(x: (14 - 5 * z) * k, y: (30 - 24 * z) * k)
                }
            }
        }
    }

    private func drawEyes(_ ctx: inout GraphicsContext) {
        let p = pose
        let ink = GraphicsContext.Shading.color(palette.eyes)
        let lookX = p.eyeShiftX * 4.6 / 0.9
        switch p.eyes {
        case .happy:
            for x in Self.eyeXs {
                var a = Path()
                a.move(to: CGPoint(x: x - 4.3, y: Self.eyeY + 1.4))
                a.addQuadCurve(to: CGPoint(x: x + 4.3, y: Self.eyeY + 1.4), control: CGPoint(x: x, y: Self.eyeY - 5.8))
                ctx.stroke(a, with: ink, style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            }
            for x in [31.5, 68.5] {   // blush
                ctx.fill(Path(ellipseIn: CGRect(x: x - 4.5, y: 71 - 2.6, width: 9, height: 5.2)), with: .color(Color(red: 1, green: 0.5, blue: 0.6).opacity(0.55)))
            }
        case .closed:
            for x in Self.eyeXs {
                var a = Path()
                a.move(to: CGPoint(x: x - 4.3, y: Self.eyeY))
                a.addQuadCurve(to: CGPoint(x: x + 4.3, y: Self.eyeY), control: CGPoint(x: x, y: Self.eyeY + 3.5))
                ctx.stroke(a, with: ink, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
        case .normal, .wide, .squint, .worried:
            let grow = p.eyes == .wide ? 1.0 : 0.0
            let shape = p.eyes == .squint ? 0.4 : p.eyes == .worried ? 0.8 : 1.0
            let w = Self.eyeW * (1 + 0.22 * grow), h = max(1.4, Self.eyeH * (1 + 0.16 * grow) * shape * p.eyeScaleY)
            let lookY = p.eyeShiftY * 3.4 / 0.9
            for (i, x) in Self.eyeXs.enumerated() {
                let r = CGRect(x: x + lookX - w / 2, y: Self.eyeY + lookY - h / 2, width: w, height: h)
                ctx.fill(Path(roundedRect: r, cornerRadius: min(2.4, h / 2)), with: .color(palette.eyes.opacity(p.cursor)))
                if p.eyes == .worried {   // brows, inner ends raised
                    let s = i == 0 ? 1.0 : -1.0, cx = x + lookX, cy = Self.eyeY + lookY
                    var b = Path()
                    b.move(to: CGPoint(x: cx - s * w * 0.62, y: cy - Self.eyeH * 0.62))
                    b.addLine(to: CGPoint(x: cx + s * w * 0.48, y: cy - Self.eyeH * 0.86))
                    ctx.stroke(b, with: .color(palette.eyes), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
            }
        }
    }
}

extension Color {
    /// Mix toward another colour (0 = self, 1 = other), in sRGB.
    func mix(with other: Color, by t: Double) -> Color {
        let a = NSColor(self).usingColorSpace(.sRGB) ?? .black, b = NSColor(other).usingColorSpace(.sRGB) ?? .black
        return Color(red: a.redComponent + (b.redComponent - a.redComponent) * t,
                     green: a.greenComponent + (b.greenComponent - a.greenComponent) * t,
                     blue: a.blueComponent + (b.blueComponent - a.blueComponent) * t)
    }
}
