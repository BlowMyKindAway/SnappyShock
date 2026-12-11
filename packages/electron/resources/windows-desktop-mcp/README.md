# windows-desktop MCP server

Ship with SnapyShock Desktop as `Resources/windows-desktop-mcp`. Enable it per
user in Settings, MCP, with this entry (Windows path shown for the installed
app):

```json
{
  "mcp": {
    "windows-desktop": {
      "type": "local",
      "command": [
        "node",
        "C:/Users/<you>/AppData/Local/Programs/SnapyShock/resources/windows-desktop-mcp/server.mjs"
      ],
      "disabled": false
    }
  }
}
```

It is off by default: it can move the mouse and type, so each user turns it on
on purpose. `desktop.ps1` needs Windows PowerShell 5.1 and stays next to
`server.mjs`. `icon.jpg` is the plugin icon for this entry.

A Windows desktop-automation MCP server for OpenCode. It lets the assistant list
windows, take screenshots, move the mouse, type, press keys, launch programs, and
drive native and Electron/Chromium apps through UI Automation.

No npm dependencies. One Node.js stdio server and one Windows PowerShell 5.1
helper, both in this folder.

## Files

| File | Purpose |
| --- | --- |
| `server.mjs` | MCP stdio server. Implements JSON-RPC, tool schemas, and tool dispatch. Spawns the PowerShell helper for every call. |
| `desktop.ps1` | The actual automation engine. P/Invoke into `user32`/`dwmapi` for windows, input and capture; `UIAutomationClient` for the control tree. |
| `smoke-test.mjs` | Self-check client. `node smoke-test.mjs` lists windows and captures the frontmost app; `--full` also launches Notepad, types, walks the UI tree, and closes it. |
| `phase1-test.mjs` | Live Phase 1 check: DPI-accurate UI Automation and pixel clicks, human mouse motion, batched runner, user-input abort. Drives Calculator. |
| `phase2-test.mjs` | Live Phase 2 check: user-activity guard, persistent task queue with hard cancellation, launch-and-inspect with a verified batch. |
| `test-target.ps1` | Optional WinForms window with a text box and an Apply button, for manual UI Automation experiments. |

## Requirements

- Windows 10 or 11.
- Windows PowerShell 5.1 (the built-in `powershell.exe`, not PowerShell 7). The
  script is ASCII-only on purpose.
- Node.js 18 or newer.

## Registration

OpenCode config (`%USERPROFILE%\.config\opencode\opencode.json`):

```json
{
  "mcp": {
    "servers": {
      "windows-desktop": {
        "type": "local",
        "command": [
          "node",
          "C:/Users/Test/.config/opencode/mcp/windows-desktop/server.mjs"
        ],
        "disabled": false,
        "timeout": { "startup": 15000 }
      }
    }
  }
}
```

OpenCode watches this file; no restart needed. If the tools do not appear, open a
new session.

## Tools

All coordinates are **physical screen pixels**. Multiple monitors are supported;
window captures are clipped to the visible desktop and report `clipped: true`.

### Window discovery

- `windows_list_windows` — top-level windows: `hwnd`, `title`, `process`, `pid`,
  `className`, bounds, `visible`, `minimized`. Call this first when a target is
  ambiguous.
- `windows_wait_for_window` — poll until a window matching `title` and/or
  `process` appears. `titleMatch`: `contains` (default), `exact`, `regex`.
- `windows_focus_window` — restore and bring a window forward; confirms it really
  owns the foreground. Returns `cloaked` state. Focus goes through
  `AttachThreadInput` and `SetForegroundWindow`, so a popup that Windows would
  normally keep in the background still comes forward.
- `move_resize_window` — move and resize a window to exact physical pixels with
  `SetWindowPos`, restoring it first when it is maximized or minimized. No Snap
  Assist popup and no keyboard shortcut. Omit a value to keep the current one.
  Windows adds an invisible resize border to the window rectangle, so the call
  compensates for it and the pixels you ask for are the pixels the user sees;
  the reply carries the visible frame in `window` and the raw rectangle in
  `frame`.
- `windows_list_windows` leaves out hidden, cloaked (other virtual desktop) and
  zero-size windows by default, so a vanished Explorer window cannot be picked
  by mistake. `includeInvisible: true` brings them back.
- Every reply also carries `foreground`: the hwnd, title, process and bounds of
  the window in front after the action, so a click or a key does not need a
  second call to learn where it landed.

### Screen and input

- `windows_screenshot` — capture a window (default) or `screen: true`. Returns the
  PNG as MCP image content plus metadata. `maxWidth` downscales (default 1920,
  `0` = full), `path` picks an absolute output file, `delayMs` waits after
  focusing.
- `windows_zoom` — crop one region at native resolution and return it as an
  image. Pass `roi` (`x`, `y`, `width`, `height` in physical pixels from the
  top-left of the window, monitor or screen) plus the same `window`/`screen`/
  `monitor` choice as a screenshot. `maxWidth` defaults to `0`, which keeps the
  crop sharp. Use it to read small text or a HUD value without a full screen
  image.
- `windows_click` — click at `x`/`y`; `button`: `left`/`right`/`middle`;
  `double: true`.
- `windows_type` — type Unicode text into the focused control. `\n` presses
  Enter, `\t` presses Tab.
- `windows_keys` — key combos such as `CTRL+S`, `ALT+F4`, or `CTRL+A, DELETE`.
  Separate several combos with commas.
- `windows_key` — one key, with `action` `press`, `down`, `up` or `hold`. Names
  accept common aliases: `ENTER`/`RETURN`, `ESC`/`ESCAPE`, `DEL`/`DELETE`,
  `PGUP`/`PAGEUP`, `MULTIPLY`, `ADD`, `SUBTRACT`, `DIVIDE`, `NUMPAD0`-`NUMPAD9`,
  and single-character keys such as `*`, `+`, `-` or `/`. A key that needs SHIFT
  on the layout gets it automatically; the reply says `shift: true`.
- `get_clipboard` / `set_clipboard` — read or write the clipboard text directly.
  No app window and no Ctrl+V is needed to check a copy result.

### Shell

- `run_powershell` — run a command in a hidden child PowerShell and get
  `stdout`, `stderr`, `exitCode`, `timedOut` and `durationMs` back in one call.
  Use it to list a folder, read a file, or check a process instead of opening a
  console and reading its window. `timeoutMs` defaults to 60000 and a command
  that runs past it is killed.

### File dialogs (Save As, Open)

A save or open dialog is the flakiest thing to click by coordinate. Use this
order:

1. Wait for the dialog with `windows_ui_wait` (`className: "#32770"`, or
   `automationId: "1001"`).
2. Write the full path straight into the file name box with
   `windows_ui_set_value` (`automationId: "1001"` on every standard Win32
   dialog), then `windows_key` `ENTER`.
3. If the dialog has no `1001`, use `ALT+N`, `windows_type` the full path, then
   `ENTER`. `ALT+N` is the mnemonic for the file name box.
4. Click a listed file only as a last resort.

### UI Automation

- `windows_ui_tree` — control tree with names, automation ids, class names,
  bounds. For Chromium/Electron windows that do not expose children through tree
  navigation, it automatically returns a flat `elements` list (`flat: true`)
  instead.
- `windows_ui_find` — find elements by `name` (`contains` by default, plus
  `exact`/`regex`), `automationId`, `className`, or `controlType`. Up to
  `maxResults` (default 20).
- `windows_ui_click` — click an element. Uses InvokePattern, TogglePattern,
  SelectionItemPattern, then ExpandCollapsePattern, and only falls back to a
  center-of-bounds mouse click if none apply. Returns which `via` was used.
- `windows_ui_set_value` — set text through ValuePattern. Fails clearly when the
  control does not support it (then focus it and use `windows_type`).
- `windows_ui_focus` — keyboard focus to an element, for a following
  `windows_type`/`windows_keys`.
- `windows_ui_wait` — poll UI Automation until an element matching `name`,
  `automationId`, `className` or `controlType` appears (`state: appear`, the
  default) or goes away (`state: disappear`). Returns `waitedMs` and the
  matches. Off-screen elements count as present by default, because a window
  that is not in front reports its controls as off screen; pass
  `includeOffscreen: false` to wait only for visible controls. It takes no
  screenshot, so use it after a click or a key that opens a dialog, menu or
  panel.
- `windows_ui_text` — read the visible text of a window as plain text: labels,
  document text, edit values, list and tree rows. No image. `maxChars` (default
  4000) and `maxNodes` cap the work and `truncated` says when they did.

### Process and lifecycle

- `windows_launch` — start an executable, document, or shortcut. Optionally waits
  for the main window (`waitForWindow`, default true) and returns it.
- `windows_close_window` — post `WM_CLOSE`. Apps with unsaved work may show a
  save prompt; find and click its buttons with `windows_ui_find` /
  `windows_ui_click`.

### Phase 2: activity guard, task queue, launch and inspect

- `get_user_activity_state` — real idle time from `GetLastInputInfo`, plus the
  foreground window. Call it before any proactive work.
- `wait_for_user_idle` — wait until the user has been idle for `idleMs`
  (default 5000) within `timeoutMs` (default 60000). A busy user returns
  `stage: "timeout"` instead of stealing the mouse.
- `launch_and_inspect_app` — start an `.exe`, wait for its window to appear,
  uncloak and settle, then return the window, a screenshot, the UI Automation
  elements and optional `steps`. Launcher stubs (Calculator, Photos, Settings)
  and single-instance apps are followed to the window they hand off to. Failures
  carry `stage`: `validation`, `elevation`, `launch`, `window` or `exited`.
- `add_task`, `list_tasks`, `update_task`, `cancel_task`,
  `purge_cancelled_tasks` — a disk-backed queue at
  `%APPDATA%\opencode\windows-desktop\tasks.json`. `cancel_task` removes the task
  at once and leaves a tombstone, so `add_task` and `update_task` refuse that id
  until `purge_cancelled_tasks` clears it. A cancel also kills a run that is in
  flight, from this server or from another one.
- `run_due_tasks`, `get_task_runner_state` — the proactive loop. A task with a
  `run` payload (`steps` for `run_action_batch`, or `action:
  "launch_and_inspect"` with a `payload`) is picked up by a 5 s timer in the
  server: it waits until the user has been idle for `idleMs` (default 60000),
  runs the batch with the guard on, and then returns focus to the window that
  was in front (`restoreFocus`, default true). User input stops the run and the
  task goes back to pending with `deferredCount` + 1 and a 60 s delay, so it is
  never recorded as done and never retried in a tight loop. A real failure backs
  off by 30 s x attempt, up to `maxAttempts` (default 3), then the task is
  `blocked`. Quota: one run per 10 s and 30 per hour. A run is claimed on disk,
  so two server instances never run the same task. `force: true` ignores the
  idle gate, the schedule and the backoff, and turns the guard off, for the task
  the user wants now.

### Batch steps

`run_action_batch` and the `steps` of `launch_and_inspect_app` take: `focus`,
`move`, `move_relative`, `click`, `drag`, `scroll`, `key`, `keys`, `type`,
`wait`, `wait_stable`, `verify_window`, `verify_pixel`, `verify_change`.

- `wait_stable` waits until the watched picture stops changing, then returns at
  once: `settleMs` is how long it must stay still (default 400), `timeoutMs`
  the cap (default 15000). With no `x`/`y`/`width`/`height` it watches the
  batch's current window, or the screen when there is none. It compares a
  luminance grid with one cell per 48 px (at least 24x14 cells), so a blinking
  caret or a clock is not movement; a cell counts as changed past `tolerance`
  (default 5), at least `minChangedCells` cells (default 2) and `changedPercent`
  of the cells (default 0.3) must change to reset the timer, so a blinking
  caret does not keep it waiting. It returns `changedCells` and `grid` so you
  can see how much moved. Lower `changedPercent` to catch even smaller changes. Use it after a click or a command
  instead of a guessed `wait`, so a slow load is covered and a fast one costs
  only `settleMs`.

- A `click` step takes `x`/`y`, or `automationId` (with optional `name`,
  `controlType`, `className`, `index`) to click a UI Automation element. The
  element path uses Invoke/Toggle/Selection patterns first, so it works even when
  another window covers the target.
- `verify_change` accepts a `baseline` hash, so a batch can prove that an earlier
  step changed those pixels.
- A `move_relative` step or call is corrected against the Windows pointer curve:
  the cursor is measured after the send, and when it is free the move finishes
  with an absolute jump to the exact spot. `exact: false` skips that snap for a
  game that reads raw input with a visible cursor. The reply carries `actualDx`,
  `actualDy`, `absoluteCorrection`, `cursorLocked` (the app keeps the pointer at
  one spot, as a game does) and `cursorClamped` (the screen edge). Without the
  correction, a request for 60 px moved 122 px with pointer acceleration on.
- `guard` (default true) aborts the batch the moment the user moves the mouse or
  presses a key, and reports `interrupted_by_user: true` with `interrupt.kind`.
  The guard polls the session input tick and the pointer, so it needs no global
  hooks. `CTRL+ALT+SHIFT+X` is the kill switch. Set `guard: false` only for a
  batch that cannot collide with the user.
- Fast by default: `stepGapMs` 30, `yieldMs` 150, and a `type` step types at
  12-35 ms per character. Pass `stepGapMs: 80-150` or `intervalMs: 70-120` only
  when a slower, human-like pace is wanted.
- The reply already contains the screen after the last step. Do not call
  `windows_screenshot` right after a batch; use the returned image. Pass
  `screenshot: false` when a batch only moves or types and no look is needed.

### Latency

The server keeps one PowerShell worker alive, so the engine is parsed once. It
starts that worker as soon as the client sends `initialize`, so the cost lands in
the client's own handshake instead of in the first action. A cold first call
costs about 1.9 s (process start, script parse, assembly load); a warm call costs
10-30 ms plus the work itself. A batch step costs about 20-45 ms,
and a 900 px window screenshot costs 0.4-1.4 s. Without the worker every call
paid about 2.1 s of startup. The compiled C# helper is cached under
`%TEMP%\opencode\windows-desktop\` and is not built again.

A 1280x720 screenshot is about 0.5 MB of PNG, which becomes about 0.7 MB of
base64 in the MCP reply.

### Warm worker

`desktop.ps1 -Worker` stays open and answers one JSON request per line, each
reply marked with `@@WD@@`. The server starts it on the first call, restarts it
after a crash, and redoes the failed call once the cold way. A call that passes
its timeout kills the worker, so a hung request cannot block the next one. The
worker resets the batch context per request and disarms the safety monitor when
a batch ends, so the guard and the `CTRL+ALT+SHIFT+X` kill switch behave the same
as before.

### Window targeting

Every `window` parameter accepts:

| Form | Meaning |
| --- | --- |
| `hwnd:656428` | Exact window handle. |
| `656428` | Same, as a bare number. |

If no visible window matches, the lookup retries with hidden windows: some apps
(Chrome behind a full-screen game, for example) keep their UI on a top-level
window that reports itself hidden.
| `pid:8912` | Best window of that process. |
| `process:notepad` | Best window of the process name (`.exe` optional). |
| `title:Settings` | Title substring (any unique title text works). |

The largest matching window wins when a process has several. Ambiguous titles
produce an error that lists the candidates, rather than clicking the wrong app.
Omitting `window` uses the foreground window.

UI element targeting requires at least one of `name`, `automationId`,
`className`, `controlType`. If several elements match and `index` is not given,
the call fails with the list of matches instead of guessing.

## Security model

This server can control the desktop: click, type, read screen content, and run
programs. Treat it like handing someone your keyboard.

- It runs with **your** privileges. Anything you can do, it can do.
- It cannot drive windows of processes at a higher integrity level (elevated
  apps) or the UAC secure desktop. Windows blocks synthetic input and UI
  Automation across that boundary (UIPI). Run OpenCode elevated if you must
  automate an elevated app.
- It does not bypass lock screen, sign-in, or security prompts.
- Screenshots are written to the OpenCode temp folder by default:
  `%TEMP%\opencode\windows-desktop\`. They may contain sensitive content.
- `windows_launch` starts arbitrary executables with your rights. Only call it
  with paths you trust.

## How it works

- `server.mjs` speaks JSON-RPC over stdio (protocol `2024-11-05`), exposes 32
  tools, and spawns `powershell.exe -File desktop.ps1 -Action <action>` per call,
  feeding the arguments as JSON on stdin. Calls are serialized so two actions
  never fight over the mouse. `ok: false` from the helper becomes an MCP tool
  error.
- `desktop.ps1` sets per-monitor DPI awareness (`SetProcessDpiAwarenessContext`,
  falling back to `SetProcessDPIAware`), so coordinates match what the user
  sees.
- Window placement uses DWM `DWMWA_EXTENDED_FRAME_BOUNDS`, falling back to
  `GetWindowRect`. Cloaked windows (other virtual desktops) are detected through
  `DWMWA_CLOAKED`.
- Focus is forced through `AttachThreadInput`, `SetForegroundWindow`,
  `BringWindowToTop`, and a short retry loop. A capture or click refuses to
  proceed if the target never reaches the foreground, so a screenshot cannot
  silently grab whatever window is in front instead.
- Mouse and keyboard use `SendInput`/`mouse_event`; keyboard input is Unicode
  (`KEYEVENTF_UNICODE`), so emoji, accents, and CJK text work.
- UI Automation runs in-process through `System.Windows.Automation`. Chromium
  renders its accessibility tree only through `FindAll`, which is why
  `windows_ui_tree` has the flat-element fallback.

## Smoke test

```powershell
node C:\Users\Test\.config\opencode\mcp\windows-desktop\smoke-test.mjs
node C:\Users\Test\.config\opencode\mcp\windows-desktop\smoke-test.mjs --full
```

The plain run verifies the handshake, the tool list, window enumeration, and a
window screenshot (saved under `%TEMP%\opencode\windows-desktop-smoke\`). The
`--full` run also launches Notepad, types text, reads the UI tree, and closes it.

## Troubleshooting

- **`No window matched ...`** — call `windows_list_windows`; the title may have
  changed (`*` prefix means unsaved changes) or the window is on another virtual
  desktop.
- **Screenshot shows the desktop, not the app** — should not happen; the capture
  now verifies foreground and window identity. If it does, note the app and the
  virtual-desktop state.
- **UI tree is empty for an Electron app** — modern Electron exposes the tree only
  through `FindAll`; `windows_ui_tree` detects this and returns `flat: true`
  elements. Use `windows_ui_find` with a `controlType` such as `Button` or
  `Edit`.
- **`does not support ValuePattern`** — that control is not a true editable text
  field; use `windows_ui_focus` then `windows_type`.
- **Typing goes nowhere** — the target may be elevated or on the secure desktop;
  Windows blocks input there by design.
