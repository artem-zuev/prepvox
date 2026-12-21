# Prepvox

Practice job interviews out loud, in the language you will be interviewed in.

Prepvox is a free, open-source macOS app. You paste a vacancy and your resume, and an AI model plans an interview for that role and then conducts it by voice. You answer by speaking. When the interview ends, you get a report on grammar, wording, vocabulary, technical answers and fluency. Each remark has a better way to say it and lets you replay the moment you said it.

It is built for people preparing for an interview in a foreign language, for example a Russian speaker practicing an English interview. The live transcript can show every line in both languages.

## Features

- An interview plan built from the vacancy and your resume, with a classic structure: introduction, experience, technical questions, behavioural questions, and your own questions.
- A voice conversation like a video call. Your answer ends after a configurable pause, or when you press Space. You can interrupt the interviewer.
- A live transcript in two languages, using on-device translation.
- A timer that makes the interviewer wrap up on time.
- A feedback report with fluency metrics and replay of your own answers.
- Apple's on-device speech recognition and voices by default. If you add an ElevenLabs key, Prepvox uses ElevenLabs instead and falls back to the Mac's voice if ElevenLabs fails.
- Microphone and output device selection, with a level meter for tuning sensitivity.
- A choice of models: the Anthropic API, a local model in Ollama or LM Studio, any OpenAI-compatible server, or the Claude Code and Codex command-line tools you already use. Plans and reports can use one model and the live interview another.

## Requirements

- macOS 26 or later on Apple silicon. Translation in the live transcript needs macOS 26.4 or later.
- A model, one of:
  - an [Anthropic API key](https://console.anthropic.com). Usage is billed by Anthropic. A 30-minute interview with the default models usually costs well under one US dollar;
  - [Ollama](https://ollama.com) or [LM Studio](https://lmstudio.ai) with a downloaded model, free and fully on your Mac;
  - a key for OpenAI, OpenRouter or another OpenAI-compatible server;
  - an installed and signed-in [Claude Code](https://code.claude.com) or [Codex](https://developers.openai.com/codex) CLI. See the notes under [Models](#models).
- Optional: an [ElevenLabs API key](https://elevenlabs.io) for more natural voices and more accurate recognition of accented speech.
- Headphones are recommended, so the interviewer's voice doesn't reach your microphone.

## Build from source

You need Xcode 26 or the Command Line Tools for Xcode 26.

```bash
git clone https://github.com/artem-zuev/prepvox.git
cd prepvox
scripts/bundle.sh
open build/Prepvox.app
```

`scripts/bundle.sh` builds a release binary and puts it in `build/Prepvox.app` with an ad-hoc signature.

### First launch

The app is not notarized yet, so macOS may refuse to open a downloaded copy. Open **System Settings → Privacy & Security** and click **Open Anyway** next to the Prepvox message. A copy you built yourself opens without this step.

## Getting started

1. Open **Settings** with the gear in the sidebar or ⌘,. Under **Models**, add your Anthropic key or choose another provider for each of the two roles.
2. Under **Audio**, pick your microphone and headphones, then use **Test microphone** to check the level and the sensitivity.
3. Create an interview: paste the vacancy and your resume, then choose the languages and the length.
4. Press **Start interview**. The model prepares a plan, and then the lobby lets you begin.
5. After the interview, open the report from the interview's page.

## Models

Settings → **Models** has two roles. **Plans, feedback and lessons** prepares interview plans and writes reports, so a larger model helps. **Live interview** talks with you, so speed matters more. Each role has its own provider, model and effort.

### Ollama

1. Install [Ollama](https://ollama.com) and pull a model in Terminal, for example `ollama pull qwen3`.
2. In Settings → Models, choose **Ollama** for a role, pick the model from the list and press **Check**.

Prepvox asks Ollama for a 32,768-token context by default. Ollama's own default is much smaller and silently drops the start of a long conversation, so Prepvox turns that off: if a transcript does not fit, you get an error instead of feedback on half an interview. Raise **Context size** if you see it. Effort Low turns thinking off, High turns it on and needs a model that can think.

### LM Studio and OpenAI-compatible servers

1. In [LM Studio](https://lmstudio.ai), download a model, open the **Developer** tab and start the server.
2. Choose **LM Studio / OpenAI-compatible server** for a role. The default address is `http://localhost:1234/v1`. Pick the model and press **Check**.

The context size is set when LM Studio loads the model. For OpenAI, OpenRouter or another server, change the address and add the API key. The key is stored in the Keychain.

### Claude CLI (experimental)

Prepvox can run the [Claude Code](https://code.claude.com) CLI you installed and signed in to. It starts the CLI without tools, settings, plugins, MCP servers or CLAUDE.md files, in an empty folder, and passes the whole conversation each time. The first words of each reply come about 1–4 seconds after a request, later than with the API.

Anthropic's [terms](https://code.claude.com/docs/en/legal-and-compliance) don't allow third-party apps to use claude.ai subscription plans without Anthropic's approval. Prepvox does not have this approval. Using this option is your decision and at your own risk.

### Codex CLI

Prepvox can run the [Codex](https://developers.openai.com/codex) CLI you installed and signed in to with `codex login`. Codex returns each answer in one piece, so for the live interview pick a fast model. With GPT-5.6 Luna and Low effort a reply takes 3–6 seconds, and Prepvox starts it while you pause, so the interviewer usually answers 1–3 seconds after you finish. Larger models wait longer. Codex still reads its global `~/.codex/AGENTS.md`, so Prepvox sends its own instructions with a higher priority.

Prepvox looks for both CLIs in `/opt/homebrew/bin`, `/usr/local/bin` and `~/.local/bin`, because an app opened from Finder does not see your shell's `PATH`. Set the path in Settings if yours is elsewhere.

## Privacy

Interviews, transcripts and recordings are stored only on your Mac, in `~/Library/Application Support/Prepvox`. API keys are stored in the macOS Keychain.

- The vacancy, your resume and the transcript are sent to the model provider you chose to run the interview and write the report:
  - Anthropic API: to Anthropic.
  - Ollama and LM Studio on your Mac: they stay on your Mac.
  - Another OpenAI-compatible server: to that server and whoever runs it.
  - Claude CLI and Codex CLI: to Anthropic or OpenAI through your own Claude Code or Codex account, under that account's terms.
- If an ElevenLabs key is set, your voice is streamed to ElevenLabs for recognition, and the interviewer's lines are sent to ElevenLabs to be spoken.
- Without ElevenLabs, recognition, voices and translation run on your Mac.

## Development

```bash
swift build
scripts/test.sh
python3 scripts/latency.py --self-test
python3 scripts/latency.py ~/Library/Application\ Support/Prepvox/interviews/<id>/interview.json
```

`scripts/test.sh` runs the Swift Testing suite. It also works with only the Command Line Tools installed.

`scripts/latency.py` reports how long it took from the end of each answer to the interviewer's first word.

The code has two targets:

- `PrepvoxCore` holds the conversation logic, the model clients (Anthropic, OpenAI-compatible, Ollama, Claude CLI, Codex CLI), the ElevenLabs client, storage and metrics. It is covered by tests.
- `Prepvox` holds the SwiftUI app and the Apple framework adapters: audio, speech, translation and the Keychain.

## License

[MIT](LICENSE)
