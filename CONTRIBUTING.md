# Contributing

Thanks for wanting to help. Small, focused pull requests are easiest to review.

## Build and run

    swift build
    swift run AgentWidget --demo          # made-up agents, no Claude Code needed
    swift run AgentWidget --demo-live     # a 36-second scripted session that loops
    ./build.sh                            # release app in ~/Applications

Check a change without screen recording:

    .build/debug/AgentWidget --snapshot /tmp/shots --demo   # panel PNGs, light and dark
    .build/debug/AgentWidget --variations /tmp/shots        # every robot colour, hat and face item
    .build/debug/AgentWidget --reactions /tmp/shots         # every reaction on both robots
    .build/debug/AgentWidget --film /tmp/frames --fps 30    # the scripted session as frames
    .build/debug/AgentWidget --trace-state tests/fixtures/woken-by-notification.jsonl   # the state after each transcript line

## Where things live

- `Transcript.swift`, `Store.swift`: reading `~/.claude/projects` and turning sessions into agents.
- `Views.swift`: the panel. `main.swift`: app, menu bar, command-line modes.
- `Motion.swift`: all robot motion as plain functions of time (springs, hops, blinks).
- `BoxBot.swift` (Mochi, Classic), `Bot.swift` (Nori, Modern, from `art/bot-icon.png` via `tools/cut_bot.py`), `Avatar.swift` (hats and face items).
- `docs/`: the demo page.

## Ground rules

- Nothing leaves the Mac. No network calls, analytics or accounts.
- No Claude Code hooks are required; the app only reads transcript files.
- Keep motion calm: springs settle in under a second, nothing wobbles forever.

## Licence of contributions

Code you contribute is licensed under the MIT licence, like the rest of the code. The characters (Mochi and Nori) are reserved; see [CHARACTERS.md](CHARACTERS.md). Changes to how they move or what they wear are welcome.
