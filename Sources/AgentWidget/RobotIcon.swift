import AppKit
import SwiftUI

/// Fallback menu bar icon, only used if the coloured robot cannot be drawn: a little robot head (template image).
/// When agents are working, two robots stand together.
enum RobotIcon {
    /// `bounce` lifts the front robot (points), `eyes` is how open they are (1 open, 0 shut),
    /// `glow` grows the antenna ball (0...1). All zero / open = the still icon.
    static func image(crowd: Bool, bounce: CGFloat = 0, eyes: CGFloat = 1, glow: CGFloat = 0) -> NSImage {
        let w: CGFloat = crowd ? 24 : 18
        let img = NSImage(size: NSSize(width: w, height: 20), flipped: true) { _ in
            if crowd {
                robot(at: CGPoint(x: 9, y: 3.5 - bounce * 0.5), scale: 0.72, alpha: 0.55, eyes: eyes, glow: glow)
                robot(at: CGPoint(x: 0, y: 1.5 - bounce), scale: 1, alpha: 1, eyes: eyes, glow: glow)
            } else {
                robot(at: CGPoint(x: 0, y: 1.5 - bounce), scale: 1, alpha: 1, eyes: eyes, glow: glow)
            }
            return true
        }
        img.isTemplate = true
        img.accessibilityDescription = "Agents"
        return img
    }

    /// Draws an 18 × 18 robot head with its top-left at `o`.
    private static func robot(at o: CGPoint, scale s: CGFloat, alpha: CGFloat, eyes: CGFloat = 1, glow: CGFloat = 0) {
        func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
            NSRect(x: o.x + x * s, y: o.y + y * s, width: w * s, height: h * s)
        }
        NSColor.black.withAlphaComponent(alpha).setFill()
        NSColor.black.withAlphaComponent(alpha).setStroke()

        // Antenna
        let g = glow * 0.7
        NSBezierPath(ovalIn: r(7.6 - g / 2, 0.6 - g / 2, 2.8 + g, 2.8 + g)).fill()
        NSBezierPath(rect: r(8.4, 3, 1.2, 2.6)).fill()

        // Ears
        NSBezierPath(roundedRect: r(0.6, 8.2, 2, 4.6), xRadius: 0.8 * s, yRadius: 0.8 * s).fill()
        NSBezierPath(roundedRect: r(15.4, 8.2, 2, 4.6), xRadius: 0.8 * s, yRadius: 0.8 * s).fill()

        // Head with eyes and mouth cut out
        let head = NSBezierPath(roundedRect: r(2.6, 5.4, 12.8, 11.4), xRadius: 3 * s, yRadius: 3 * s)
        let eh = max(0.6, 3 * eyes)   // blink squeezes the eye holes to a slit
        head.append(NSBezierPath(roundedRect: r(5.2, 10.1 - eh / 2, 2.6, eh), xRadius: min(1.2, eh / 2) * s, yRadius: min(1.2, eh / 2) * s))
        head.append(NSBezierPath(roundedRect: r(10.2, 10.1 - eh / 2, 2.6, eh), xRadius: min(1.2, eh / 2) * s, yRadius: min(1.2, eh / 2) * s))
        head.append(NSBezierPath(roundedRect: r(6.4, 13.2, 5.2, 1.4), xRadius: 0.7 * s, yRadius: 0.7 * s))
        head.windingRule = .evenOdd
        head.fill()
    }
}

/// The default menu bar icon: the chosen robot (box by default) in Claude orange (palette 0), drawn from the same layers as the panel
/// and posed by BotMotion, so it blinks, bobs and lights its antenna while agents work.
/// Two robots stand together when more than one agent is working.
enum ColourIcon {
    @MainActor
    static func image(crowd: Bool, t: Double, working: Bool) -> NSImage? {
        let claude = BotPalette.variants(.claude)
        let plain = AvatarStyle(head: .none, face: .none, eyes: .round)
        func pose(_ seed: Int) -> BotPose {
            working ? BotMotion.pose(t: t, state: .running, since: -1e6, born: -1e6, seed: seed) : .still
        }
        let box = CharacterKind.current != .robot
        @ViewBuilder func bot(_ pal: BotPalette, _ seed: Int, _ size: CGFloat) -> some View {
            if box { BoxBotView(palette: pal, provider: .claude, style: plain, pose: pose(seed)).frame(width: size, height: size) }
            else { BotView(palette: pal, style: plain, pose: pose(seed)).frame(width: size, height: size) }
        }
        let view = ZStack(alignment: .bottomLeading) {
            if crowd { bot(claude[4], 11, 17).offset(x: 11, y: 0) }
            bot(claude[0], 7, 21)
        }
        .frame(width: crowd ? 28 : 21, height: 21, alignment: .bottomLeading)
        let r = ImageRenderer(content: view)
        r.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let img = r.nsImage else { return nil }
        img.isTemplate = false
        img.accessibilityDescription = "Agents"
        return img
    }
}
