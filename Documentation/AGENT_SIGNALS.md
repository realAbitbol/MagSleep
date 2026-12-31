# Agent notifications

MagSleep can drive the MagSafe LED as a small external status light for AI agents running on the same Mac. The helper is agent-agnostic: it exposes three authenticated socket commands, and the bundled CLI maps them to the lamp.

## Signals

| CLI command | LED | Meaning | Lifetime |
|---|---|---|---|
| `"$AGENT" needs-input` | Amber blink | The agent needs a choice, permission, approval, or reply from you | Auto-clears after 5 minutes; cleared earlier by `clear`, replacement, or MagSleep quitting |
| `"$AGENT" done` | Green blink | The agent finished a task or turn and is waiting for you | Overlays for **5 seconds**, then resumes an unexpired waiting `needs-input` or the selected mode |
| `"$AGENT" clear` | Off / selected mode | The agent resumed work, was answered, or was cancelled | Immediate |

Both blink at the same cadence: **0.5 s on / 0.5 s off**.

There is one global signal. A signal overrides Sleep Mode, Night Schedule, Always Off, and display-sleep LED-off while active. Clearing it restores the selected mode. `needs-input` persists for up to 5 minutes and auto-clears if not manually cleared; `done` is a 5-second green overlay, after which any waiting `needs-input` resumes in amber. A new `needs-input` cancels an active `done`; `clear` clears both. Signals are ignored while MagSleep is quit/suspended (the CLI exits 0). With the cable unplugged or the Mac asleep, the signal cannot be shown; it remains in helper state and applies when the LED is controllable again unless the signal's lifetime has expired.

## CLI location

The CLI is bundled inside the app:

```sh
AGENT=/Applications/MagSleep.app/Contents/Resources/magsleep-agent
if [ ! -x "$AGENT" ]; then
  APP="$(mdfind 'kMDItemCFBundleIdentifier == "com.magsleep.MagSleep"' | head -1)"
  AGENT="$APP/Contents/Resources/magsleep-agent"
fi
```

The CLI talks to the privileged helper over the same authenticated Unix socket as the app; it does not need root. Run it as your normal user. Exit status is non-zero if the helper is not installed/running or rejects the command. Error output goes to stderr.

```sh
"$AGENT" needs-input
"$AGENT" done
"$AGENT" clear
```

There are no `source` or `session` flags and no `working` command. One LED means one signal.

## Giving the instructions to an agent

Use **Set agent notifications** in the MagSleep menu: it opens a small window with a short copy-paste prompt and a **Copy** button. The prompt points the agent at the hosted `agent_notifications.txt` instructions.

The canonical copy-paste file is [`agent_notifications.txt`](../agent_notifications.txt). It contains the same CLI contract and the researched setup below. You can also paste this prompt directly into any agent:

> Set up magsafe led notifications for agent work using https://raw.githubusercontent.com/realAbitbol/MagSleep/refs/heads/master/agent_notifications.txt

## Agent integrations

The helper only knows the three commands above. The agent boundary maps its lifecycle events to them. Every path below uses the default `/Applications/MagSleep.app`; replace it if MagSleep lives elsewhere.

| Agent | Native automatic integration | Instruction file / fallback |
|---|---|---|
| **omp** | TypeScript extension in `~/.omp/agent/extensions/` (or `omp --extension`) | `AGENTS.md` |
| **OpenCode** | V2 plugin in `.opencode/plugins/` or `~/.config/opencode/plugins/` | `AGENTS.md` |
| **Hermes Agent** | Shell hooks in `~/.hermes/config.yaml` | `AGENTS.md` / persistent instructions |
| **Claude Code** | Hooks in `.claude/settings.json` or `~/.claude/settings.json` | `CLAUDE.md` |
| **Codex CLI** | Hooks in `~/.codex/hooks.json` or `.codex/hooks.json` | `AGENTS.md` |
| **Cursor** | Hooks in `.cursor/hooks.json` or `~/.cursor/hooks.json` (no permission-request event) | `.cursor/rules/magsleep.mdc` |
| **GitHub Copilot CLI** | Hooks in `~/.copilot/hooks/*.json` or `.github/hooks/*.json` | `.github/copilot-instructions.md` |
| **Gemini CLI** | Hooks in `~/.gemini/settings.json` or `.gemini/settings.json` | `GEMINI.md` |
| **Windsurf / Cascade** | No permission-prompt hook event | `.windsurf/rules/magsleep.md`, `.devin/rules/magsleep.md`, `~/.devin/global_rules.md` |
| **Cline** | No lifecycle hook API | `.clinerules` or `.clinerules/magsleep.md` |
| **Roo Code** | No lifecycle hook API | `.roo/rules/magsleep.md` |
| **Continue** | No lifecycle hook API | `.continue/rules/magsleep.md` |
| **Zed** | No lifecycle hook API | project `.rules` (first file Zed reads) or `~/.config/zed/AGENTS.md` |
| **Aider** | No lifecycle hook API | `CONVENTIONS.md` loaded via `.aider.conf.yml` |
| **Any other agent** | Hook/plugin lifecycle module when the client documents one | Persistent instructions with the universal block below |

### omp

Create `~/.omp/agent/extensions/magsleep.ts` (or load it with `omp --extension /path/to/magsleep.ts`):

```ts
import type { ExtensionAPI } from "@oh-my-pi/pi-coding-agent";
import { execFile } from "node:child_process";

const AGENT = "/Applications/MagSleep.app/Contents/Resources/magsleep-agent";
function signal(state: string) {
  execFile(AGENT, [state], () => {});
}

export default function (pi: ExtensionAPI) {
  pi.on("input", () => { signal("clear"); });
  pi.on("tool_approval_requested", () => { signal("needs-input"); });
  pi.on("tool_approval_resolved", () => { signal("clear"); });
  pi.on("agent_end", () => { signal("done"); });
  pi.on("session_shutdown", () => { signal("clear"); });
}
```

omp also reads `AGENTS.md`; putting the universal rules there covers instruction-only operation.

### OpenCode

Create `.opencode/plugins/magsleep.js` in the project or `~/.config/opencode/plugins/magsleep.js` globally. OpenCode 2.5.x uses the server-plugin shape below (`@opencode-ai/plugin` 1.18.x):

```js
import { execFile } from "node:child_process";

const AGENT = "/Applications/MagSleep.app/Contents/Resources/magsleep-agent";
const signal = (state) =>
  new Promise((resolve) => execFile(AGENT, [state], () => resolve()));

export default {
  id: "magsleep",
  server: async () => ({
    "chat.message": async () => { await signal("clear"); },
    event: async ({ event }) => {
      if (event.type === "permission.asked" || event.type === "question.asked") {
        await signal("needs-input");
      } else if (
        event.type === "permission.replied" ||
        event.type === "question.replied" ||
        event.type === "question.rejected"
      ) {
        await signal("clear");
      } else if (event.type === "session.idle") {
        await signal("done");
      } else if (event.type === "session.error" || event.type === "session.deleted") {
        await signal("clear");
      }
    },
  }),
  setup: async () => {},
};
```

### Hermes Agent

Add shell hooks to `~/.hermes/config.yaml`:

```yaml
hooks:
  pre_llm_call:
    - command: "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear"
  on_human_input_request:
    - command: "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input"
  on_human_input_resolved:
    - command: "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear"
  post_llm_call:
    - command: "/Applications/MagSleep.app/Contents/Resources/magsleep-agent done"
  agent_loop_stopped:
    - command: "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear"
```

`command` runs via `shlex.split` with `shell=False`; the absolute path plus one argument is valid. Verify with `hermes hooks list` and `hermes hooks test`. Leave `fail_closed` unset so notifications never block the agent.

### Claude Code

Add to `.claude/settings.json` (project) or `~/.claude/settings.json` (user):

```json
{
  "hooks": {
    "UserPromptSubmit": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }] }
    ],
    "PreToolUse": [
      {
        "matcher": "AskUserQuestion|ExitPlanMode",
        "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input" }]
      }
    ],
    "PermissionRequest": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input" }] }
    ],
    "Notification": [
      {
        "matcher": "permission_prompt|elicitation_dialog",
        "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input" }]
      }
    ],
    "Stop": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent done" }] }
    ],
    "Interrupt": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }] }
    ],
    "SessionEnd": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }] }
    ]
  }
}
```

`PreToolUse` with `AskUserQuestion|ExitPlanMode` covers Claude Code's question and plan-approval prompts, which do not pass through `PermissionRequest`.

### Codex CLI

Create `~/.codex/hooks.json`:

```json
{
  "hooks": {
    "UserPromptSubmit": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }] }
    ],
    "PreToolUse": [
      {
        "matcher": "request_user_input|request_user_input_async",
        "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input" }]
      }
    ],
    "PermissionRequest": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input" }] }
    ],
    "Stop": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent done" }] }
    ],
    "Interrupt": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }] }
    ],
    "SessionEnd": [
      { "hooks": [{ "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }] }
    ]
  }
}
```

`PreToolUse` with the `request_user_input|request_user_input_async` matcher covers Codex's ask-user prompts. Project-local `.codex/hooks.json` loads only for trusted projects; `~/.codex/hooks.json` always applies. Codex also reads `AGENTS.md`.

### Cursor

Create `~/.cursor/hooks.json` or `.cursor/hooks.json`:

```json
{
  "version": 1,
  "hooks": {
    "beforeSubmitPrompt": [
      { "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }
    ],
    "stop": [
      { "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent done" }
    ],
    "sessionEnd": [
      { "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }
    ]
  }
}
```

Cursor has no permission-request hook event, so `needs-input` is handled by an always-applied rule in `.cursor/rules/magsleep.mdc`:

```mdc
---
description: MagSleep agent notifications
alwaysApply: true
---
Before asking the user for a choice, approval, permission, or clarification, run:
`/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input`
When you finish and wait for the user, run:
`/Applications/MagSleep.app/Contents/Resources/magsleep-agent done`
When the user answers and you resume, or when the task is cancelled, run:
`/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear`
```

### GitHub Copilot CLI

Create `~/.copilot/hooks/magsleep.json` or `.github/hooks/magsleep.json`:

```json
{
  "version": 1,
  "hooks": {
    "userPromptSubmitted": [
      { "type": "command", "bash": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear", "timeoutSec": 5 }
    ],
    "preToolUse": [
      { "type": "command", "matcher": "ask_user", "bash": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input", "timeoutSec": 5 }
    ],
    "permissionRequest": [
      { "type": "command", "bash": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input", "timeoutSec": 5 }
    ],
    "agentStop": [
      { "type": "command", "bash": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent done", "timeoutSec": 5 }
    ],
    "errorOccurred": [
      { "type": "command", "bash": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear", "timeoutSec": 5 }
    ],
    "sessionEnd": [
      { "type": "command", "bash": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear", "timeoutSec": 5 }
    ]
  }
}
```

`preToolUse` with the `ask_user` matcher covers clarifying questions; `permissionRequest` runs before the permission prompt; exiting 0 without a decision leaves the normal prompt in place.

### Gemini CLI

Add to `~/.gemini/settings.json` or project `.gemini/settings.json`:

```json
{
  "hooks": {
    "BeforeAgent": [
      { "hooks": [{ "name": "magsleep-clear", "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }] }
    ],
    "BeforeTool": [
      { "matcher": "ask_user", "hooks": [{ "name": "magsleep-ask-user", "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input" }] }
    ],
    "Notification": [
      { "hooks": [{ "name": "magsleep-needs-input", "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent needs-input" }] }
    ],
    "AfterAgent": [
      { "hooks": [{ "name": "magsleep-done", "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent done" }] }
    ],
    "SessionEnd": [
      { "hooks": [{ "name": "magsleep-clear", "type": "command", "command": "/Applications/MagSleep.app/Contents/Resources/magsleep-agent clear" }] }
    ]
  }
}
```

`BeforeTool` with the `ask_user` matcher covers Gemini CLI's choice/text questions; `Notification` catches notification prompts.

### Instruction-file agents

These clients read instructions but do not expose a permission/question hook event that can automatically map `needs-input`. Add the universal block to the listed file; the model runs the CLI with its shell tool at the transitions.

```text
MagSleep agent notifications: use /Applications/MagSleep.app/Contents/Resources/magsleep-agent.
Run `needs-input` immediately before asking me for approval, permission, a choice, or clarification.
Run `done` when you finish a task or turn and wait for me.
Run `clear` when I answer and you resume, or when the task is cancelled, aborted, or exits.
One global signal: needs-input auto-clears after 5 minutes; done overlays green for 5 seconds; clear clears both.
```

| Agent | File | Notes |
|---|---|---|
| Windsurf / Cascade | `.windsurf/rules/magsleep.md`, `.devin/rules/magsleep.md`, or `~/.devin/global_rules.md` | No permission-prompt hook event; model calls the CLI |
| Cline | `.clinerules` or `.clinerules/magsleep.md` | No lifecycle hooks for these transitions |
| Roo Code | `.roo/rules/magsleep.md` (or `.roo/rules-{mode}/magsleep.md`) | No lifecycle hooks for these transitions |
| Continue | `.continue/rules/magsleep.md` | No lifecycle hooks for these transitions |
| Zed | project `.rules` (Zed reads the first matching instruction file) or `~/.config/zed/AGENTS.md` | No lifecycle hooks for these transitions |
| Aider | `CONVENTIONS.md`, loaded by `.aider.conf.yml` with `read: [CONVENTIONS.md]` | No lifecycle hooks; optional wrapper below for clear/done |

Aider wrapper:

```sh
#!/bin/sh
AGENT=/Applications/MagSleep.app/Contents/Resources/magsleep-agent
"$AGENT" clear
aider "$@"
status=$?
if [ "$status" -eq 0 ]; then
  "$AGENT" done
else
  "$AGENT" clear
fi
exit "$status"
```

## Recommended mappings

- Turn starts or user answers → `clear` (or nothing if no signal is active)
- Agent is about to ask for approval/permission/a choice/a reply → `needs-input`
- Agent finishes and hands control back → `done`
- Session exits, is cancelled, or errors before completion → `clear`

## Troubleshooting

```sh
"$AGENT" clear
```

The CLI exits non-zero if the helper is not installed/running or rejects the command. If MagSleep is quit/suspended, the signal is ignored and the CLI exits 0.

Check `make doctor` (or `/Applications/MagSleep.app/Contents/Resources/magsleep-helper --status`) for helper health. Signals are intentionally best-effort; an agent must never fail its task because a notification failed.
