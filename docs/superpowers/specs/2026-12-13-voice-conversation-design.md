# Voice conversation with Claude Code

Date: 2026-12-13. Research: `docs/research/2026-12-13-voice-input.md`. Reviewed the same day by four agents (a builder check, then Claude Code and terminal, audio and Soniox, codebase and boundaries); their findings are folded in.

## Intent

The owner talks to the Claude Code session in the panel the way they would talk to a person: they speak, the panel notices when they have finished and submits the phrase, Claude's reply is spoken while Claude is still writing it, and talking over the voice stops it. No push-to-talk. The owner already dictates daily with Claude Code's `/voice` (hold Space); that stays. What is missing is the conversation loop around it.

The owner already runs this loop for another product (`~/projects/stu/tutor-cloud/assistant-voice`, Python and Pipecat with Soniox). This is the same loop in the panel, with Claude Code in the panel's terminal at the other end. Its hard-won rules (echo, phrase ends, stream handling) are ported, not rediscovered.

## Goals

- One button turns voice mode on and off.
- While on: the microphone is open; a phrase is submitted to the selected tab's `claude` when the owner has finished speaking.
- Claude's text is spoken a batch at a time as it streams, including the line Claude writes before a tool call.
- Speaking over the voice silences it.
- Saying "стоп" (or "stop") as a whole phrase interrupts Claude.
- Permission prompts are read out and answered by voice (owner's decision), within the limits below.
- Works through the Mac's speakers, not only headphones.

## Non-goals

- Offline or on-device speech. Soniox is the only engine (owner's decision).
- Wake words, hands-free turning on.
- Voice for anything other than an interactive `claude` in a panel tab.
- Changing `/voice` or its key bindings.
- Reading code, numbers and formulas well. Code is skipped, not read.
- Following other tabs; voice is about the selected tab.

## Anti-goals (a failure even if it works)

- Spoken text typed into a plain shell, into Claude's shell mode (`!`), history search, or any menu where Enter runs or picks something.
- Esc sent while Claude is idle (a second Esc opens rewind) or on a permission prompt the owner meant to accept; Enter sent on a prompt the owner did not accept.
- The panel's own voice heard back and submitted as the owner's words.
- The panel reading, storing or sending Claude tokens, or starting `claude` itself.
- Prompts, replies or audio going anywhere but Soniox; other sessions' text leaving their process.
- A hook that slows or breaks any Claude Code session, in or out of the panel, when voice is off, the panel is closed, or the panel hangs.

## Constraints

- Sessions stay the owner's own `claude`, typed in the tab's login shell (`claude` is the owner's function, which runs `cswap run`, which execs `claude` with the environment passed through). The panel talks to them only through the pty (typing) and hooks (reading).
- **Claude Code 2.1.340 or later** (installed: 2.1.332). It brings the `Interrupt` hook (2.1.335), pasted digits no longer picking options (2.1.337), typed text at a permission prompt going to the message box (2.1.339), and fixes for paste and local hooks (2.1.332-2.1.340). The panel shows a warning when the running version is older and voice-in is refused.
- macOS 15+ target on macOS 27, Swift 6, SwiftTerm 1.99.3, not sandboxed, hardened runtime off. `NSMicrophoneUsageDescription` is in `Support/Info.plist`; no entitlement is needed.
- Ad-hoc signing (`scripts/bundle.sh`) makes every rebuild a new app to TCC, so macOS asks for the microphone again after each rebuild (designated requirement is a cdhash). This already affects `/voice` in the panel.
- Account emails and organization names never appear in the main window; cswap profile paths contain emails and are never shown or logged.

## Approaches

1. **In the panel, Swift, Soniox over WebSocket (chosen).** One `AVAudioEngine` with voice processing cancels echo because the voice plays through the same engine; one process. Costs a port of the parts of `assistant-voice` that matter.
2. **`assistant-voice` as a local Python sidecar.** Most logic reused, but Pipecat's local audio has no echo cancellation, a second runtime to keep alive, and its protocol is tutor-cloud's, so a new bridge anyway.
3. **Fully on-device.** No streaming Russian recognizer on device, one compact Russian system voice, Russian turn detection unmeasured. Later.

The owner chose Soniox from the panel.

## What the spike showed (2026-12-13, owner's real session, 2.1.332)

- `http` hooks on `MessageDisplay` work; a header interpolating `$CLAUDE_PANEL_TERMINAL` arrives with the tab's value.
- Batches are paragraphs: 1-4 lines, 200-700 characters, 0.1-2 s apart. First audio waits for the first paragraph.
- The line before a tool call arrives about 5 ms after `PreToolUse`, as its own message with `final: true`.
- Esc mid-reply: the message ends with no `final` and no `Stop`.
- The final batch and `Stop` fired within 0.05 ms of each other: arrival order of separate requests is not guaranteed.
- A refused connection is silent and costs nothing visible. A server that accepts but answers late was not tested; the docs say Claude waits (10 s for `MessageDisplay`, 30 s for `UserPromptSubmit`, 600 s for other `http` hooks by default).
- Owner runs `auto` permission mode; no permission prompt appeared.
- Claude Code enables bracketed paste and pushes kitty keyboard flags (binary strings).

## Design

### Hooks: only panel sessions send anything

Hooks go in `~/.claude/settings.json` (every cswap profile's `settings.json` is a symlink to it, by cswap's design). They are **command hooks gated by the tab's environment**, not `http` hooks:

```
[ -n "$CLAUDE_PANEL_TERMINAL" ] || exit 0
curl -s --max-time 1 -o /dev/null -H "X-Panel-Terminal: $CLAUDE_PANEL_TERMINAL" \
  --data-binary @- "http://127.0.0.1:$CLAUDE_PANEL_PORT/hook"
```

with `"timeout": 2` on each. A session outside the panel exits at once and sends nothing anywhere; a panel session sends only to the port its panel chose. The port is picked by the panel at start (any free port on 127.0.0.1) and given to each tab as `CLAUDE_PANEL_PORT`, so nothing listens on a fixed port. The tab token `CLAUDE_PANEL_TERMINAL` is the tab's existing random `Tab.id`, injected after `shellEnvironment()`. Measured cost of a command hook is tens of milliseconds per batch in panel sessions only. (Chosen over `http` hooks, which would post every session's text to a fixed port, and over `claude --settings <file>`, which a hand-typed `claude` would miss.)

Events: `SessionStart`, `SessionEnd`, `UserPromptSubmit`, `MessageDisplay`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `PermissionRequest`, `Stop`, `StopFailure`, `Interrupt`.

The Settings window has Install and Remove buttons. Install parses the file in memory, changes only the `hooks` key, recognizes its own entries by the script path so a second click adds nothing, re-reads the file right before writing, writes atomically to the real file and keeps its mode. The file may hold credentials (`env`, `apiKeyHelper`): it is never shown, diffed or logged; Settings shows only the static snippet. Whether running sessions reload hooks after the write is to be checked; if not, the owner restarts them.

### Receiving events

- An HTTP listener (Network framework, its own queue, never the main actor) on 127.0.0.1 answers every request with an empty 200 before parsing, then hands the event to the voice controller. Requests with an unknown token are dropped. Raw bodies are never logged (`transcript_path` and `cwd` can contain profile paths).
- **Binding a tab to its session.** `SessionStart` with a tab's token binds that tab to its `session_id` (again after `/clear` or `/resume`, which start a new one); `SessionEnd` unbinds. Events with another `session_id` (a `claude -p` started from the tab, a script) or with `agent_id` (subagents) are ignored.
- **No events while voice is on:** if a phrase was submitted and no `UserPromptSubmit` arrives within 2 s, the bar says the hooks are not installed or not received.

### Conversation state (per tab)

- `busy`: set by `UserPromptSubmit`, cleared by `Stop`/`StopFailure` with the same `prompt_id`, by `Interrupt`, by the panel's own "нет" on a prompt (No stops the turn), and when Esc or Ctrl+C is typed in the tab.
- `pendingPermission`: set by `PermissionRequest`; cleared only by events that prove the dialog closed: `PostToolUse`/`PostToolUseFailure` for the same tool call, `UserPromptSubmit`, `Stop`, `StopFailure`, `Interrupt`. Never by `MessageDisplay`.
- Before sending Esc the panel also checks the session file status it already polls (`SessionStatus` busy); both must say busy.

### Audio

- One `AVAudioEngine`. **Voice processing only when output is the built-in speakers** (with headphones there is no echo to cancel, and voice processing ducks all other audio for as long as it runs, band-limits the panel's voice, and fails to start with an AirPods mic plus Mac speakers). With speakers it is enabled on the input node before start, ducking at the minimum; if it fails, voice shows an error rather than running without it. The built-in mic is preferred so AirPods do not drop into the call profile.
- The tap uses the input node's own format (the node cannot convert while rendering from a device) and an `AVAudioConverter` to 16 kHz mono `pcm_s16le`. TTS audio is requested as `pcm_f32le` mono at 24 or 48 kHz and played by an `AVAudioPlayerNode` connected to the main mixer in that format; the mixer converts. `.dataPlayedBack` completions tell when audio has really been heard.
- A configuration change (device switch, sample rate change) stops the engine; the panel re-reads formats, rebuilds the tap, converter and connections, and restarts, outside the notification handler.
- Engine, tap, converter and both sockets live outside the main actor (the tap block is `NS_SWIFT_NONSENDABLE` and a main-actor closure would trap on the audio thread). Only the controller with UI state is `@MainActor @Observable`. APIs deprecated in the macOS 27 SDK are used behind `#available`.

### Recognizer (Soniox real-time STT)

- `wss://stt-rt.soniox.com/transcribe-websocket`, key in the handshake via the WebSocket protocols list (`soniox-api-key`, key), not in a header (`Authorization` is reserved in URLSession) and not only in the start message (refused from 2027-01-15). Model `stt-rt-v6`, `language_hints` ru and en, endpoint detection on, `enable_agent_text_input` on. Context: coding words and the tab's folder name.
- `{"type":"keepalive"}` whenever audio pauses (engine restart, sleep), since 20 s without a message ends the stream. The stream is rotated at a phrase boundary before 300 minutes. A dropped connection opens a new stream; the phrase in flight is lost and the bar says so. Closing sends the empty frame and reads until `finished`.
- **Phrase end.** `<end>` (or `<fin>` after a finalize) ends a segment; the leading space of the next segment is stripped. If pending tokens get no update for the endpoint bound plus 0.5 s, the panel sends `finalize` itself. A phrase that is only one or two words, or only a stop word, or spoken while a permission is pending, is finalized after a 0.5 s pause (`short_reply.py`). Endpoint delay and sensitivity start from `assistant-voice`'s values and are tuned by use.
- **Submitting.** On the end of a segment the text is pasted (shown in the bar as pending). Enter is sent only after a hold of about 1.2 s with no new words; words in the hold are pasted as a continuation. During the hold "отмена" or Esc in the tab drops the pending phrase. Before pasting: newlines are removed and a leading `!`, `/`, `#` or `@` is stripped. Before Enter: the guards below are checked again, then `\r` goes about 30 ms after the paste.
- **While Claude is busy** phrases are not typed: they wait in the panel's own queue, shown in the bar, and are sent after `Stop`. "стоп" drops that queue. (Claude Code's own queue would send them right after an Esc.)

### Guards before typing

All must hold, checked before paste and again before Enter:

- The tab's foreground process group (`tcgetpgrp`) is `claude` by executable path, and the tab is bound to a live session.
- No key was typed in the tab since the panel's last submit (covers a half-typed draft, `!` shell mode, Ctrl+R, `/voice` dictation with Space, and menus opened by hand).
- No permission prompt is pending (then only yes/no apply).

When a guard fails the phrase is dropped and the bar says why; a spoken notice is given once per cause.

### Voice (Soniox real-time TTS)

- One stream per sentence, closed with `text_end: true` (a stream with no text for a few seconds is terminated, and Claude's batches come with gaps), at most two open (limit three per account), `language` per sentence chosen by script (Cyrillic → ru, else en), a Russian-capable voice as a constant first. Key in the handshake as for STT; `{"keep_alive": true}` every 20-30 s between streams. `return_timestamps` on, to feed `agent_text`.
- **Speakable text** from each `MessageDisplay` delta: fenced code blocks dropped (state carried across batches of a message), tables and lines that are mostly code, paths or URLs dropped, Markdown marks stripped, split into sentences; `final: true` flushes the message.
- Every message of the selected tab is spoken while voice is on, typed prompts included. A message already streaming when voice turns on or the tab is selected is not joined midway. Switching tabs silences the old tab.

### Echo and barge-in (ported from `assistant-voice`)

- Each sentence's text goes to the recognizer as `agent_text` about 0.7 s before it plays; on a barge-in the part already played is sent with `end_of_segment: true`.
- A phrase of three or more words that shares at least 80% of its words with a line spoken in the last 6 s is echo and dropped (`turns.is_echo`). Words in the 1.5 s after a line has played back are treated as possibly that line (`heard_back`).
- **Barge-in** is a stop word or two or more recognized words that are not echo. It stops playback (`playerNode.stop()`, then `play()`), cancels open TTS streams and drops late audio by `stream_id`. Words heard while speaking that do not become a barge-in are finalized and dropped, not carried into the next phrase.

### Stop word

A phrase that is only "стоп"/"stop" (punctuation ignored) is never typed. It silences the voice and drops the panel's phrase queue. If Claude is busy (hooks and session status agree) the panel sends Esc, encoded as SwiftTerm would encode the Escape key under the active kitty keyboard flags, with nothing else written for 100 ms after it. While a permission is pending, "стоп" means "нет".

### Permissions by voice

Last phase, and only after a test on a session in default mode with 2.1.340+.

- On `PermissionRequest` for Bash, Edit, Write, WebFetch or an MCP tool, the panel speaks a short question from `tool_name` and a summary of `tool_input` ("Разрешить Bash: npm test?"). In show mode only the tool name is spoken.
- While pending: "да"/"yes" sends Enter (first option, Yes); "нет"/"no"/"стоп" sends Esc and clears `busy`; anything else repeats the question and is never typed.
- `AskUserQuestion` and `ExitPlanMode` are announced ("Claude спрашивает, ответь с клавиатуры") and left to the keyboard: their first option is not a plain Yes (plan approval's first option switches to auto mode).

### Button, bar, turning off

- A microphone toggle in a bar above the terminal, shown whenever a tab is open; branch and folder stay in it as now and stay hidden in show mode or without a branch. States: off, listening, hearing (partial text), pending phrase (with the hold), speaking, error with a short reason (no key, no microphone permission, Claude Code too old, hooks not received, Soniox unreachable, voice processing failed). In show mode the bar shows states, not text.
- Voice turns off on screen lock, on sleep, when its tab closes, and after 15 minutes with no recognized speech and no hook event, not counting time while Claude is busy.
- The Soniox key is entered in Settings and kept in a file in `~/Library/Application Support/claude-panel/` created with mode 0600. New config fields get their `decodeIfPresent` line in `PanelConfig.init(from:)`.

## Delivery order

1. **Voice out.** Listener, tab token and port, hook install, session binding, speakable text, Soniox TTS for the selected tab, the button, silence by the button or any key in the tab. No microphone, no TCC. The owner keeps dictating with `/voice`, so it is useful at once.
2. **Voice in.** Engine with voice processing on speakers, Soniox STT, phrase end and hold, guards, the panel's queue, echo filters and barge-in, the stop word, auto-off. Requires 2.1.340+.
3. **Permissions by voice**, after the default-mode test.

## Testing

Unit tests in `ClaudePanelCore`: hook event decoding and session binding, conversation state (with `prompt_id` pairing and out-of-order arrival), speakable text and sentence splitting, language by script, phrase handling (stop word, short replies, hold, stripping, queue), echo detection, guards as pure functions of state, idle timer with an injected clock, settings merge (unknown keys kept, other hooks kept, second install adds nothing, remove), Soniox token parsing. In `ClaudePanelTests`: the tab's environment carries the token and port, read from a file as the existing tests do. Audio, WebSockets and the TUI are checked by hand in the bundled app: speakers, AirPods, a video playing, device switch, a permission prompt in default mode.

## Calls made without the owner (to check)

- Command hooks gated by the tab's environment, a per-launch port, no `http` hooks.
- Voice processing only for built-in speakers; headphones run without it.
- Phrases wait in the panel while Claude is busy instead of going into Claude Code's queue.
- Barge-in needs two non-echo words or a stop word.
- Enter after a 1.2 s hold, with "отмена" to drop.
- Permission prompts only for plain-Yes tools; questions and plan approval stay on the keyboard; show mode speaks only the tool name.
- Voice turns itself off after 15 idle minutes, on lock and on sleep; the bar is always shown; every message of the selected tab is spoken.
- Soniox key in a 0600 file, not the Keychain; voice follows the selected tab.

## Left to the builder

- Soniox wire details: from Soniox's docs and Pipecat's `services/soniox/stt.py`, `tts.py`; `assistant-voice` for the rules named above.
- Whether running sessions reload hooks after install; how to encode Esc under kitty flags in SwiftTerm.
- Exact filtering and sentence splitting rules; endpoint tuning.
- Tone or sound cues, if wanted once tried.
