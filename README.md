<p align="center"><img src="docs/logo.png" width="128" alt="Mochi, the Agent Widget robot"></p>

# Agent Widget

**Every Claude Code agent on your Mac, alive.**

A small floating panel for macOS that shows each Claude Code agent running on your Mac as a little robot. It thinks, works, waits for you and hops when it's done.

![Agent Widget: agents arriving, working, asking for you and finishing](docs/demo.gif)

[Demo page](https://theappmechanic.com/agent-widget/) · [Changelog](CHANGELOG.md) · MIT licensed code · Made by [The App Mechanic](https://theappmechanic.com)

## What it shows

- **One robot per agent.** Colour shows the model: Claude orange, GPT blue, Grok black and white. Hats, headphones and glasses keep agents on screen apart, and a session keeps its look, even after a restart.
- **What each one is doing:** Thinking, Running (with the command), **Needs you** (when Claude asks you something, shows a plan or asks permission), Done.
- **Allow or Deny from the panel** when Claude Code asks permission to run something (optional, one hook; see below).
- **Progress** as a percentage from the agent's task list, or from its finished subagents; otherwise a moving bar while it works.
- **Subagents** sit under the agent that started them.
- **Click a row** for the prompt, the task list, the command running now with a timer, and the last steps.
- **Finished agents** move to Completed until you clear them, and doze off after 10 minutes with nothing new.
- **Menu bar robot** with the number of agents running. Its menu has Show/Hide, Keep on top, Open at login, Characters, Clear completed and Quit.

Pick a character from the menu bar under **Characters**:

| **Mochi** · Classic (default) | **Nori** · Modern |
|---|---|
| A tiny terminal window that came alive | Round, soft and bouncy |

The robots move on springs: they squash and stretch when they hop and the antenna wiggles. The eyes react to what the agent is doing: they look up while it thinks, scan while it reads files, squint while a command runs, go wide when it needs you, look worried when a step fails, smile when it's done and close when it dozes off.

### Task lists

Claude Code only keeps a task list on some models. On the newest ones it's off unless you turn it on:

    export CLAUDE_CODE_ENABLE_TODO_TOOLS=1   # Claude Code 2.1.233 or later

Agent Widget reads both the current task tools (`TaskCreate`, `TaskUpdate`) and the older `TodoWrite`.

## Install

Requires macOS 14 or later and the Xcode command line tools (`xcode-select --install`).

    git clone https://github.com/theappmechanic/agent-widget
    cd agent-widget && ./build.sh
    open ~/Applications/"Agent Widget.app"

`build.sh` builds a release app, signs it with your Apple Development identity if you have one (ad hoc otherwise) and copies it to `~/Applications`. Start a Claude Code session and watch it arrive. **Open at login** is in the menu bar menu.

Want to see it without Claude Code running?

    swift run AgentWidget --demo-live

## How it works

No server, and nothing to set up for watching. Once a second the app reads the new lines of Claude Code's session transcripts in `~/.claude/projects` (including subagents) and works out each agent's state from them.

### Answer permission prompts from the panel (optional)

Add this hook to `~/.claude/settings.json` and the panel shows **Allow** and **Deny** whenever Claude Code asks permission to run something:

```json
{
  "hooks": {
    "PermissionRequest": [
      { "matcher": "*", "hooks": [ { "type": "command", "timeout": 3600,
        "command": "\"$HOME/Applications/Agent Widget.app/Contents/MacOS/AgentWidget\" --ask" } ] }
    ]
  }
}
```

The terminal prompt still shows as usual, and whichever you answer first wins. If the app isn't running, the hook does nothing. The request goes to the app through files in `~/Library/Application Support/Agent Widget/asks`, which are removed when the prompt is answered.

**Privacy:** everything stays on your Mac. The app makes no network connections and only reads the transcripts; it never writes to them. The optional permission hook only passes your Allow or Deny back to Claude Code. See [SECURITY.md](SECURITY.md).

## Coming next

- Permission prompts shown as "Needs you".
- More characters and outfits.
- Other agent CLIs.

## Contributing

Pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for building, the demo modes and where things live.

## Licence

The code is [MIT](LICENSE) © 2026 [The App Mechanic](https://theappmechanic.com). Mochi and Nori are not: the characters and their artwork are reserved. You can build, run and share screenshots of Agent Widget with them; see [CHARACTERS.md](CHARACTERS.md) for what needs asking first.

Agent Widget is an independent project. It is not affiliated with or endorsed by Anthropic, OpenAI or xAI. Claude, GPT and Grok are trademarks of their owners and are named only to show which model an agent uses.

---

Made by [The App Mechanic](https://theappmechanic.com): small, careful apps, built by hand.
