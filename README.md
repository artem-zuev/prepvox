# Prepvox

Practice job interviews out loud, in the language you will be interviewed in.

Prepvox is a free, open-source macOS app. You paste a vacancy and your resume, and Claude plans an interview for that role and then conducts it by voice. You answer by speaking. When the interview ends, you get a report on grammar, wording, vocabulary, technical answers and fluency. Each remark has a better way to say it and lets you replay the moment you said it.

It is built for people preparing for an interview in a foreign language, for example a Russian speaker practicing an English interview. The live transcript can show every line in both languages.

## Features

- An interview plan built from the vacancy and your resume, with a classic structure: introduction, experience, technical questions, behavioural questions, and your own questions.
- A voice conversation like a video call. Your answer ends after a configurable pause, or when you press Space. You can interrupt the interviewer.
- A live transcript in two languages, using on-device translation.
- A timer that makes the interviewer wrap up on time.
- A feedback report with fluency metrics and replay of your own answers.
- Apple's on-device speech recognition and voices by default. If you add an ElevenLabs key, Prepvox uses ElevenLabs instead and falls back to the Mac's voice if ElevenLabs fails.
- Microphone and output device selection, with a level meter for tuning sensitivity.

## Requirements

- macOS 26 or later on Apple silicon. Translation in the live transcript needs macOS 26.4 or later.
- An [Anthropic API key](https://console.anthropic.com). Usage is billed by Anthropic. A 30-minute interview with the default models usually costs well under one US dollar.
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

1. Open **Settings** with the gear in the sidebar or ⌘, and add your Anthropic key under **Claude**.
2. Under **Audio**, pick your microphone and headphones, then use **Test microphone** to check the level and the sensitivity.
3. Create an interview: paste the vacancy and your resume, then choose the languages and the length.
4. Press **Start interview**. Claude prepares a plan, and then the lobby lets you begin.
5. After the interview, open the report from the interview's page.

## Privacy

Interviews, transcripts and recordings are stored only on your Mac, in `~/Library/Application Support/Prepvox`. API keys are stored in the macOS Keychain.

- The vacancy, your resume and the transcript are sent to Anthropic to run the interview and write the report.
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

- `PrepvoxCore` holds the conversation logic, the Claude and ElevenLabs clients, storage and metrics. It is covered by tests.
- `Prepvox` holds the SwiftUI app and the Apple framework adapters: audio, speech, translation and the Keychain.

## License

[MIT](LICENSE)
