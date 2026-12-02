import SwiftUI

/// Everything the robot drawing needs for one moment of its little life.
/// Robot space is 40 × 40 with the feet at y = 40.
struct BotPose {
    enum Eyes { case normal, happy, wide, closed, squint, worried }
    var lift = 0.0                 // up, in robot units
    var squashX = 1.0, squashY = 1.0
    var tilt = 0.0                 // radians, pivoting on the feet
    var spin = 1.0                 // horizontal flip during a spin (cos of the turn)
    var eyeScaleY = 1.0            // blink
    var eyeShiftX = 0.0            // glance (about ±0.9)
    var eyeShiftY = 0.0            // look up (−) or down (+), about ±0.9
    var eyes = Eyes.normal
    var glow = 0.0                 // antenna glow, 0...1
    var pop = 1.0                  // grows in when an agent first appears
    var zzz: Double? = nil         // 0...1 phase of a rising "z" while asleep
    var dots: Int? = nil           // thinking "…" (1–3 dots)
    var antenna = 0.0              // degrees the antenna swings about its base (secondary motion)
    var cursor = 1.0               // box robot: eye opacity, blinking like a terminal cursor while thinking

    static let still = BotPose()
}

/// The robot's motion as plain functions of time, so the live panel and the rendered demo film
/// draw exactly the same frames. Hops are ballistic with a damped-spring landing (squash and stretch);
/// blinks come every 2–4 s; the antenna breathes slowly, pulses fast while working.
/// What the agent is doing right now, beyond its state: it changes the eyes.
enum BotActivity: Equatable {
    case none
    case reading                  // Read, Grep, Glob, web fetch: eyes scan across
    case command                  // a shell command (tests, builds): a focused squint
    case failed(at: Double)       // a step just failed: worried brows and a little shake

    /// From the agent's steps: the step running now, or one that failed in the last few seconds.
    static func of(_ agent: Agent, now: Double) -> BotActivity {
        if let last = agent.steps.last(where: { $0.finished != nil }), last.failed,
           let end = last.finished?.timeIntervalSinceReferenceDate, now - end < 3 {
            return .failed(at: end)
        }
        guard agent.state == .running, let step = agent.runningStep else { return .none }
        switch step.tool {
        case "Read", "Grep", "Glob", "WebFetch", "WebSearch", "NotebookRead", "LS": return .reading
        case "Bash": return .command
        default: return .none
        }
    }
}

enum BotMotion {
    /// `t` = now, `since` = when the agent entered `state`, `born` = when it appeared.
    static func pose(t: Double, state: AgentState, since: Double, born: Double, seed: Int,
                     activity: BotActivity = .none) -> BotPose {
        var p = BotPose()
        let ts = max(0, t - since)
        let phase = Double(seed % 97) * 0.37           // so robots side by side never move in step

        // Grow in with a springy overshoot.
        let tb = t - born
        if tb < 1.6 { p.pop = tb <= 0 ? 0.001 : 1 - exp(-8 * tb) * cos(2 * .pi * 1.1 * tb) }

        // Breathing: a slow squash that keeps the volume.
        let breathRate = state == .idle ? 0.22 : 0.33
        let breath = sin(2 * .pi * breathRate * t + phase) * (state == .idle ? 0.03 : 0.018)
        p.squashY = 1 + breath
        p.squashX = 1 - breath * 0.6

        switch state {
        case .running:
            hop(&p, ts, height: 5)
            if ts > 0.9 {   // little trot: bounce off the ground, squashing a touch on each touch-down
                let s = abs(sin(.pi * 2.2 * (t + phase)))
                p.lift += 1.1 * s
                let contact = pow(1 - s, 6)
                p.squashY *= 1 - 0.05 * contact
                p.squashX *= 1 + 0.04 * contact
            }
            p.glow = 0.55 + 0.45 * sin(2 * .pi * 1.6 * t + phase)
        case .thinking:
            hop(&p, ts, height: 3)
            let g = sin(2 * .pi * (t + phase) / 3.0)
            p.eyeShiftX = 0.9 * tanh(3 * g) / tanh(3)            // look, hold, look the other way
            p.eyeShiftY = -0.6                                    // …while looking up
            p.tilt = -0.05 * tanh(3 * g) / tanh(3)
            p.glow = 0.35 + 0.25 * sin(2 * .pi * 0.6 * t + phase)
            p.dots = 1 + Int((t * 2.5).truncatingRemainder(dividingBy: 3))
            p.cursor = 0.35 + 0.65 * (0.5 + 0.5 * tanh(6 * sin(2 * .pi * 1.1 * (t + phase))))
        case .needsYou:
            p.eyes = .wide
            let tw = ts.truncatingRemainder(dividingBy: 3.2)    // a wiggle every few seconds
            p.tilt = 0.24 * spring(tw, freq: 2.4, damping: 0.16)
            p.lift = max(0, 2.2 * spring(tw, freq: 1.2, damping: 0.5))
            p.glow = (t * 2).truncatingRemainder(dividingBy: 1) < 0.5 ? 1 : 0.15
        case .done:
            hop(&p, ts, height: 7, spin: true)
            if ts < 4.5 { p.eyes = .happy }
            p.glow = 0.25 * exp(-ts / 3)
        case .idle:
            p.eyes = .closed
            p.zzz = ((t + phase) / 2.4).truncatingRemainder(dividingBy: 1)
        }

        // What it is doing right now changes the eyes.
        switch activity {
        case .reading where state == .running:   // scan along a line, then back to the start of the next
            let r = ((t + phase) * 0.8).truncatingRemainder(dividingBy: 1)
            let k = r < 0.8 ? r / 0.8 : 1 - (r - 0.8) / 0.2
            p.eyeShiftX = -0.8 + 1.6 * (k * k * (3 - 2 * k))
            p.eyeShiftY = 0.35
        case .command where state == .running:
            p.eyes = .squint
        case .failed(let at):
            let tf = max(0, t - at)
            p.eyes = .worried
            p.tilt += 0.14 * spring(tf, freq: 4.5, damping: 0.18)   // a little shake
        default: break
        }

        // Antenna wiggle: a perk-up when work starts, and now and then while idle or done.
        if state.isActive { p.antenna += antennaWiggle(ts) }
        else if state != .idle {
            let every = 7.0 + Double(seed % 5)
            p.antenna += antennaWiggle((t + phase * 3).truncatingRemainder(dividingBy: every))
        }

        // The antenna lags behind the body: it leans against a tilt and swings on each little bounce.
        p.antenna += -p.tilt * 180 / .pi * 0.8
        if state == .running && ts > 0.9 { p.antenna += 5 * sin(2 * .pi * 2.2 * (t + phase) - 1.2) }

        // Blinks, at a random-looking 2–4 s apart, never while the eyes are already shut or smiling.
        if p.eyes == .normal || p.eyes == .wide || p.eyes == .squint || p.eyes == .worried {
            p.eyeScaleY = blink(t, seed: seed)
        }
        return p
    }

    /// Three quick waggles of the antenna that die away (degrees), `t` seconds after it started.
    static func antennaWiggle(_ t: Double) -> Double {
        guard t >= 0, t < 1.2 else { return 0 }
        return 22 * spring(t, freq: 3.2, damping: 0.14)
    }

    /// 0 at rest, swings to ±1 and settles: the response of a spring after a kick.
    static func spring(_ t: Double, freq: Double, damping: Double) -> Double {
        guard t >= 0 else { return 0 }
        let w = 2 * .pi * freq
        return exp(-damping * w * t) * sin(w * sqrt(1 - damping * damping) * t)
    }

    /// Crouch, leap, land with a squash that springs back. `t` = time since the hop started.
    static func hop(_ p: inout BotPose, _ t: Double, height: Double, spin: Bool = false) {
        let crouch = 0.09, air = 0.24 + height * 0.025
        if t < crouch {
            let k = sin(.pi / 2 * t / crouch)
            p.squashY *= 1 - 0.14 * k; p.squashX *= 1 + 0.10 * k
        } else if t < crouch + air {
            let u = (t - crouch) / air
            p.lift += height * 4 * u * (1 - u)
            let stretch = 0.12 * abs(1 - 2 * u)            // longest when moving fastest
            p.squashY *= 1 + stretch; p.squashX *= 1 - stretch * 0.7
            if spin { p.spin = cos(2 * .pi * (u * u * (3 - 2 * u))) }
        } else {
            let tl = t - crouch - air
            let w = 2 * .pi * 2.5, z = 0.5           // land squashed, one small overshoot, settled in ~0.35 s
            let s = 0.18 * exp(-z * w * tl) * cos(w * sqrt(1 - z * z) * tl)
            p.squashY *= 1 - s; p.squashX *= 1 + s * 0.8
            p.antenna += 16 * spring(tl, freq: 2.2, damping: 0.22)
        }
        if t >= crouch && t < crouch + air { p.antenna -= 8 * sin(.pi * (t - crouch) / air) }   // trails while it rises
    }

    /// Eye openness: 1 open, 0 shut. A 0.16 s blink somewhere in every 3 s window.
    static func blink(_ t: Double, seed: Int) -> Double {
        let tt = t + Double(seed % 1000) * 0.731
        let block = floor(tt / 3)
        let r = abs(sin(block * 12.9898 + Double(seed % 977) * 78.233) * 43758.5453)
        let local = tt - block * 3 - (r - floor(r)) * 2.6
        guard local >= 0, local < 0.16 else { return 1 }
        return 1 - sin(.pi * local / 0.16)
    }
}

/// A fixed clock for rendering frames (the demo film); live views use the screen's clock.
private struct BotClockKey: EnvironmentKey { static let defaultValue: Double? = nil }
extension EnvironmentValues {
    var botClock: Double? {
        get { self[BotClockKey.self] }
        set { self[BotClockKey.self] = newValue }
    }
}
