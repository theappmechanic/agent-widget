# Changelog

## Unreleased

- **Allow or Deny from the panel.** With the optional `PermissionRequest` hook (see README), a permission prompt turns the agent's robot to **Needs you** and shows Allow and Deny buttons. The terminal prompt still works; whichever you answer first wins.
- An agent waiting on a permission prompt or a confirm now shows **Needs you** instead of Running, even without the hook.

## 1.0.3

- The app has its own icon: Mochi. Before, Finder, Launchpad and Spotlight showed a blank app icon.
- `AgentWidget --app-icon <dir>` redraws the icon set from the code.

## 1.0.2

- Task lists from Claude Code's current task tools (`TaskCreate`, `TaskUpdate`) now show, with their percentage, as well as the older `TodoWrite` lists.
- README: how to turn task lists on for the newest models.

## 1.0.1

- `build.sh` now works on Macs without an Apple Development certificate: it signs the app ad hoc instead of stopping.

## 1.0.0 — first public release

- Floating panel listing every Claude Code agent running on your Mac, read live from `~/.claude/projects`.
- Each agent is a little robot: **Mochi** (Classic: a terminal window that came alive) or **Nori** (Modern: round and bouncy). Colour shows the model (Claude, GPT, Grok); hats, headphones and glasses keep agents on screen apart.
- Spring-based motion: hops when an agent changes state, squash and stretch, antenna wiggle, blinks. Eyes follow the work: look up while thinking, scan while reading, squint while a command runs, wide when it needs you, worried when a step fails, happy when done, asleep after 10 quiet minutes.
- States: Thinking, Running, Needs you, Done, Idle. Progress from the agent's task list or its subagents. Subagents show under their parent.
- Click a row for the prompt, task list, the command running now, and the last steps.
- Menu bar robot with the running count; choose the character there.

Coming later: permission prompts as "Needs you", and more characters.
