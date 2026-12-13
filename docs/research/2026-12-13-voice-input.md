# Voice conversation with Claude Code

Why: the owner wants to talk to Claude Code by voice inside the panel ("embed some Whisper"). Researched on 2026-12-13 by six agents. Nothing here was built into the panel. Sources are marked [read] (opened, sometimes through a page summarizer), [ran] (checked on this Mac) or [snippet].

Main finding: Claude Code already has voice input (`/voice`) with Russian. The panel owns the pty and already has the microphone usage string (commit 62a90ca), so local Whisper may not be needed for input. Claude Code has no voice output; a Stop hook gives the reply text.

## Options for input

| | Claude Code `/voice` | WhisperKit | FluidAudio (Parakeet v3) | Apple DictationTranscriber |
|---|---|---|---|---|
| Where STT runs | Anthropic cloud | on device (ANE) | on device (ANE) | on device |
| Russian | yes | yes (Whisper) | yes, Fleurs WER 5.51% | yes (ru_RU), quality unmeasured |
| Code in the panel | none, or one hotkey | recording, model download, paste | same as WhisperKit | same, model via AssetInventory |
| Vocabulary hints | project name, git branch | `promptTokens` | none | not found |
| Needs | claude.ai login, network | ~630 MB model | model download | system model download |
| Works in a plain shell | no, only inside `claude` | yes | yes | yes |

### Claude Code `/voice`

- `/voice` toggles; `/voice hold` (default, push-to-talk on Space, detected through key-repeat, short warmup) or `/voice tap` (tap to start, tap to stop and send; auto-submits at 3+ words). [read]
- Settings: `voice.enabled`, `voice.mode`, `voice.autoSubmit`. Key: action `voice:pushToTalk` in context `Chat` in `~/.claude/keybindings.json`; a modifier combo such as `meta+k` has no warmup. [read]
- Audio streams over a WebSocket to Anthropic. Not available with an API key, Bedrock, Vertex, Foundry, over SSH or in cloud sessions. Does not count toward usage limits. [read]
- 20 languages including `ru` and `uk` (since v2.1.69). The language comes from the global `language` setting, which also sets Claude's reply language. Empty means English. v2.1.337 fixed regional codes falling back to English. [read]
- Recording is a native module in the CLI; macOS asks the host app for the microphone. Docs name only Terminal.app and iTerm2; behaviour inside SwiftTerm not tested. Reset: `tccutil reset Microphone <bundle-id>`. [read]
- Hold mode breaks if OS key-repeat is off. Recording stops if the prompt changes or loses focus. No external trigger (CLI or IPC) found; the panel could send the bound key sequence to the pty (untested idea). [read]
- Installed: 2.1.332 (`claude --version`). [ran]
- Source: https://code.claude.com/docs/en/voice-dictation, https://github.com/anthropics/claude-code/blob/main/CHANGELOG.md

### WhisperKit

- SwiftPM `https://github.com/argmaxinc/argmax-oss-swift`, product `WhisperKit`, MIT, v1.1.1 (2026-10-08), `.macOS(.v13)`. [read]
- Models from Hugging Face `argmaxinc/whisperkit-coreml`, downloaded on first use; `modelFolder` relocates them. Recommended on macOS: `large-v3-v20240930_turbo` (`_632MB` variant). [read]
- `DecodingOptions`: `language`, `detectLanguage` (with `usePrefillPrompt`), `promptTokens`, `chunkingStrategy: .vad`. `transcribe(audioArray:)` takes 16 kHz mono `[Float]`. A live-mic streaming class: not verified. [read]
- Latency numbers: not found. Swift 6 strict-concurrency notes: not found. [read]

### FluidAudio (Parakeet TDT v3)

- SwiftPM `https://github.com/FluidInference/FluidAudio`, Apache 2.0, needs Swift 6.2+. ~190x real time on M4 Pro. Silero VAD built in. [read]
- NVIDIA model card: Russian supported, auto language detection, Fleurs ru WER 5.51%, CC BY 4.0. No prompt biasing; mixed RU+EN quality not found. [read]
- Source: https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3

### whisper.cpp

- No root `Package.swift`; XCFramework as a `binaryTarget` from `bNNNN` release tags, checksum computed by hand. C API only. MIT. Metal by default; Core ML encoder needs a separate build. [read]
- Sizes: small 466 MiB, medium 1.5 GiB, large 2.9 GiB. [read]

### Apple Speech

- `SpeechTranscriber.supportedLocales` on macOS 27.2: 45 locales, no `ru`, no `uk`. [ran]
- `DictationTranscriber.supportedLocales`: 54 locales including `ru_RU`; status `.supported`, not installed (needs a download). [ran]
- `SFSpeechRecognizer(locale: ru_RU)`: `supportsOnDeviceRecognition == false`, so it goes to Apple servers. [ran]
- API: `SpeechAnalyzer(modules:)`, `AnalyzerInput(buffer:)` from an `AVAudioEngine` tap, `transcriber.results` with volatile and final results, `finalizeAndFinishThroughEndOfInput()`. [read] https://developer.apple.com/videos/play/wwdc2025/277/
- No public API to start system Dictation programmatically for a custom view. [read, SDK headers]

## Getting text into the terminal (own STT only)

- SwiftTerm 1.99.3: `pasteText(_:)` (`AppleKittyClipboard.swift:136`) is the Cmd+V path and wraps text in bracketed paste when the child enabled DECSET 2004 (`terminal.bracketedPasteMode`). Without 2004, `\n` becomes `\r` (Enter). `send(txt:)` writes raw bytes; `feed` goes to the display, never use it for input. [read]
- Submit separately with `send(txt: "\r")`. Whether Claude Code enables 2004: not found, check at runtime. Pastes over 800 characters or 3 lines collapse to a placeholder. [read]
- Writing to the pty directly avoids what other tools need: Accessibility permission, clipboard, synthetic Cmd+V (VoiceInk's `CursorPaster.swift`). [read]

## Push-to-talk key

- In the panel's own window: local `NSEvent` monitor, no permission. [snippet]
- Global, key plus modifier: KeyboardShortcuts (sindresorhus), `onKeyDown`/`onKeyUp`, README says no permission dialogs. [read]
- Global on a bare modifier (Fn, Right Option): `CGEventTap` or a global monitor, needs Input Monitoring or Accessibility. VoiceInk does this and has a hybrid mode (press under 0.5 s toggles, longer hold is push-to-talk). [read]

## Voice output

- Stop hook input has `last_assistant_message`, the text of the final reply; the docs recommend it over `transcript_path` for read-aloud hooks. Stop does not fire on interrupt; API errors fire `StopFailure`. [read] https://code.claude.com/docs/en/hooks
- `MessageDisplay` hook gives `delta` lines and `final`, which may allow speaking while Claude writes. Not tested. [read]
- Hook types include `command` and `http`, so a hook could POST the reply to the panel. `http` details not read. [read]
- macOS voices here: one Russian, Milena (`say -v Milena`); English includes Samantha. `AVSpeechSynthesizer`, `AVSpeechSynthesisVoice(language:)`. Russian enhanced or premium voices: not found. [ran, read]

## Existing tools

| Tool | STT | Text into app | TTS | License |
|---|---|---|---|---|
| VoiceInk | whisper.cpp, FluidAudio, GigaAM (Russian), cloud | pasteboard + CGEvent Cmd+V | no | GPL-3.0 |
| superwhisper | local Whisper, Parakeet, cloud | paste or simulated keys; Claude Code plugin with MCP | not found | paid |
| VoiceMode | whisper.cpp or cloud | MCP tool `converse` | yes (Kokoro) | MIT |
| claude-voice (jvosloo) | Parakeet, MLX Whisper, cloud | simulated keys | yes (Kokoro) | MIT |
| CCTalk | Apple Speech or ElevenLabs | keystroke injection | no | non-commercial |

VoiceInk source read (clone); the others [read] through product pages and READMEs. Sources: https://github.com/Beingpax/VoiceInk, https://superwhisper.com/docs/get-started/coding-agents.md, https://github.com/mbailey/voicemode, https://github.com/jvosloo/claude-voice, https://github.com/wisecorner/cctalk

## Real-time conversation (second round)

The owner already dictates with `/voice` and wants a hands-free loop instead: no button, the panel hears the end of a phrase and submits it, Claude's text is spoken while it streams, and talking over it stops the voice. Five more agents on 2026-12-13, plus a read of the owner's `tutor-cloud` repo.

### Prior art in tutor-cloud

`../stu/tutor-cloud/assistant-voice` (Python, Pipecat) already runs this loop for the tutor [read, local]:

- Soniox `stt-rt-v6` with context words, Soniox `tts-rt-v2` (voice `Emma`); Silero VAD, Smart Turn v3, or Soniox endpoint detection (`TURN_END=soniox`); a one- or two-word reply ends at 0.5 s (`pipeline/short_reply.py`).
- Barge-in (`pipeline/barge_in.py`), mic gate (`pipeline/mic_gate.py`), a ready tone.
- Speaks a sentence at a time, the first line at its first clause, the text before a tool call as soon as the tool is called (`agent_bridge/sentences.py`, `turns.py`); `verbalize/` turns Russian, Ukrainian and English text into speakable form.
- Its research (`docs/voice-vendors-research.md`): fast streaming STT gives a final segment in about 250 ms (Soniox about $0.002/min); fast cloud TTS about 100-200 ms to first audio; the model's first word about 1 s; Pipecat's own sentence aggregation adds 200-300 ms per sentence.

### Getting Claude's text while it works

- `MessageDisplay` hook (since 2.1.152): fires for every assistant message with text, including text before tool calls, once per batch of completed lines. Input: `turn_id`, `message_id`, `index`, `final`, `delta`. Use `final`, not an empty `delta`, as end of message. Synchronous: the terminal waits for it (10 s timeout), so it must return at once. Display-only. Thinking and subagent messages: not found. [read] https://code.claude.com/docs/en/hooks
- `http` hook (since 2.1.63): POSTs the hook input as JSON; not async, so the panel's server answers 2xx immediately. `headers` interpolate env vars listed in `allowedEnvVars`, so `X-Panel-Terminal: $PANEL_TERMINAL_ID` set in the pty environment tells which tab sent it. 2.1.340 fixed localhost refusals. Whether `MessageDisplay` accepts `http` hooks: not stated, test. [read]
- `PreToolUse`/`PostToolUse` for "running tests"-style status; `Notification` `permission_prompt` (after about 6 s); `Stop` `last_assistant_message`; `Interrupt` (since 2.1.335). [read]
- Interrupt from outside: Esc (0x1b) to the pty is the documented interrupt. On a permission prompt Esc declines the action; Esc first closes an open dialog. Ctrl+C with nothing running clears input, twice exits. [read] https://code.claude.com/docs/en/interactive-mode
- Transcript JSONL gets one row per content block as each completes, not per token; not documented. [read, local]

### Streaming STT and end of turn

- On device, Russian, true streaming: NVIDIA Nemotron 3.5 ASR Streaming 0.6B lists ru-RU (FLEURS WER 9.6% at 560 ms chunks), but FluidAudio's Core ML build does not list Russian. Code-switching inside a phrase: not addressed. [read] https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b
- WhisperKit `AudioStreamTranscriber` (public actor): decodes after each 1 s of new audio, keeps the last 2 segments unconfirmed, energy-threshold VAD, no end-of-turn. [read, source]
- Local fallback: VAD plus turn model, then decode the whole phrase (Parakeet v3 or Whisper). No live partials. Suggestion, not measured.
- End of turn: Silero VAD (FluidAudio `VadManager`, Core ML), then Smart Turn v3.2 (23 languages including Russian, 8 MB int8, BSD-2-Clause) on the last 8 s. Swift Core ML port: soniqo/speech-swift `SmartTurnModel`, `StreamingVADProcessor`. Russian accuracy unmeasured. [read] https://github.com/pipecat-ai/smart-turn, https://soniqo.audio/guides/turn
- Defaults elsewhere: Pipecat VAD stop 0.2 s then Smart Turn with a 3 s fallback; LiveKit 0.5-3.0 s; OpenAI server_vad example 500 ms. LiveKit's current turn detector has no Russian. [read]

### Speaking Russian

- Installed: only `com.apple.voice.compact.ru-RU.Milena` (compact quality). Enhanced or premium Russian voices: not found. [ran]
- TTSKit (in argmax-oss-swift, SDK MIT; Qwen3-TTS 0.6B Apache-2.0, about 1 GB, macOS 15+): `language: .russian`, plays while generating; first-audio time on this Mac not measured. [read]
- sherpa-onnx (Apache-2.0, Swift API) with Piper `ru_RU` voices (irina, ruslan, denis, dmitri); per-voice license to check. [read]
- Silero Russian v5 models are CC-BY-NC. Kokoro has no Russian. [read]
- Cloud: ElevenLabs Flash v2.5 about 100 ms median without network, Russian, $0.04 per 1K characters. OpenAI `gpt-4o-mini-tts` shuts down 2027-01-06. Soniox `tts-rt-v2` is what tutor-cloud uses. [read]

### Echo and barge-in

- `AVAudioEngine` voice processing: `inputNode.setVoiceProcessingEnabled(true)` turns it on for input and output together; toggled only while stopped; formats must match. It removes what the device plays, so TTS has to go through the same engine (`AVAudioPlayerNode`, e.g. fed by `AVSpeechSynthesizer.write(_:toBufferCallback:)` or decoded cloud audio). [read, SDK `AVAudioIONode.h`]
- It ducks all other audio, including a second stream in the same app; `voiceProcessingOtherAudioDuckingConfiguration` (macOS 14+) tunes it. AirPods mic with MacBook speakers failed to start with -10875 in a forum report; AirPods sample-rate change reported. [read] https://developer.apple.com/forums/thread/829753, /810129, /770232; https://developer.apple.com/videos/play/wwdc2023/10235/
- Pipecat's local audio transport has no echo cancellation; tutor-cloud gates the mic instead (inference from the code read).
- Barge-in practice: stop playback at once and drop queued audio; keep in context only what was heard; require minimum speech or words; LiveKit resumes after a false interruption ("mm-hm"). [read] LiveKit turns docs, Pipecat interruptions docs, OpenAI realtime conversations guide.

### Architectures

- Anthropic offers no realtime or speech-to-speech API. [read] https://platform.claude.com/docs/en/build-with-claude/overview
- Open-source loops either start `claude` themselves (gamechat: `claude -p` with permissions skipped; duck_talk: Agent SDK) or work through an MCP tool the model must keep calling (VoiceMode, no barge-in). None fits the rule that sessions are the owner's own `claude` typed in the panel's shell. [read, code]
- What fits: the panel types the phrase into the pty and reads the reply from hooks, as tutor-cloud's voice does with its cloud.

## Not found or not verified

- Whether `/voice` works inside SwiftTerm (microphone prompt for the panel, key-repeat for hold mode).
- Whether Claude Code enables bracketed paste.
- Whisper Russian WER (paper chart is an image); mixed RU+EN accuracy for any engine.
- WhisperKit latency and live-mic API; FluidAudio and WhisperKit under Swift 6 strict concurrency.
- Russian enhanced or premium system voices.
