# Prepvox

Practice job interviews out loud, in the language you will be interviewed in.

Prepvox is a free, open-source macOS app. You paste a vacancy and your resume, and an AI model plans an interview for that role and then conducts it by voice. You answer by speaking. When the interview ends, you get a report on grammar, wording, vocabulary, technical answers and fluency. Each remark has a better way to say it and lets you replay the moment you said it. The report also reviews your answer to each question: a rating, what was missing or wrong, and an example of a strong answer. For the topics you answered weakly, the report can ask the model for a study guide: a long document that explains how each topic works, so that you understand it and do not just learn an answer.

It is built for people preparing for an interview in a foreign language, for example a Russian speaker practicing an English interview. The live transcript can show every line in both languages. You can also practice in your native language: then the report leaves out grammar, vocabulary and pronunciation.

You can then practice those topics out loud: a tutor asks questions, corrects a wrong answer on the spot and shows a card with the explanation.

If you want to learn the language itself, Prepvox can also run a spoken language course with a teacher who remembers what you find difficult.

![A live interview with the transcript in two languages](site/images/live-session.webp)

| Your interviews | A feedback report |
| --- | --- |
| ![The list of interviews](site/images/interviews.webp) | ![The report after an interview](site/images/report.webp) |

The people and companies in these screenshots are made up.

## Features

### Interviews

- An interview plan built from the vacancy and your resume, with a classic structure: introduction, experience, technical questions, behavioural questions, and your own questions.
- A voice conversation like a video call. Your answer ends after a configurable pause, or when you press Space. The **Interrupt** button stops the interviewer; speaking over them does not.
- A live transcript in two languages, using on-device translation.
- A timer that makes the interviewer wrap up on time.
- A feedback report with fluency metrics, a review of each answer with an example of a strong one, and replay of your own answers.
- A study guide on your weak topics. **Study weak topics** in the report's focus areas asks the model for plans, feedback and lessons to write a Markdown document: for each topic, what you said, what was missing, how it works from the fundamentals, a worked example, trade-offs, an answer to give and self-check questions, with a short part on delivery at the end. It opens in its own window, and **Export Markdown…** saves a copy.
- Explanations inside the study guide. Select any text in it and press the button next to the selection or ⌘E, then ask your own question or choose **More detail** or **Another example**. The same model answers in a block right after that paragraph, list, table or code, with your question and the time. You can also ask about an explanation, delete it, and export the guide with all of them. **Write again…** replaces the guide and deletes its explanations.

### Practice lessons (experimental)

Practice lessons are new and not yet verified end to end in a live session. Reports of what works and what doesn't are welcome in the issues.

- A voice lesson on technical topics. The tutor asks a question, judges your answer and says at once what was wrong and what is true. A card with the explanation, code or a table appears on the screen at the same moment. One check question follows, and then the lesson moves on.
- Two ways to start one: **Practice weak topics** next to a study guide, where you choose its topics, or **New practice…** in the **Practice** section, where you type your own topics, such as "Java concurrency basics".
- The model for plans, feedback and lessons writes the questions, what a right answer must contain, and the cards before the lesson. You choose the language and the length. When the time runs out, the tutor asks no new questions and sums up.
- Results right after the lesson: which questions you answered yourself, which after an explanation, and which to review, with all their cards. A report follows. It checks the tutor's marks and explanations again, says where the tutor was wrong, and lists what to review.

### Language courses

- An 8-minute spoken level check, from A2 to C1. A course needs a level of at least A2.
- A course plan of 4 to 52 weeks with two lessons a week, 15 to 60 minutes each.
- Spoken lessons in three parts: theory with cards in your native language, practice, and conversation.
- A review after each lesson. It updates the list of your difficulties and adapts the next lessons to it.

### All sessions

- Seven languages and variants to practice: English (US and UK), German, French, Spanish, Italian and Brazilian Portuguese. Interviews and practice lessons can also be in Russian, with an ElevenLabs key: the Mac's speech recognition does not support Russian. Six native languages for translation, theory cards and feedback: Russian, Ukrainian, English, German, French and Spanish. The app's interface is in English.
- Apple's on-device speech recognition and voices by default. If you add an ElevenLabs key, Prepvox uses ElevenLabs for both. If ElevenLabs fails during a session, Prepvox switches to the Mac's voice or the Mac's recognition and tells you.
- Microphone and output device selection, with a level meter for tuning sensitivity.
- A choice of models: the Anthropic API, a local model in Ollama or LM Studio, any OpenAI-compatible server, or the Claude Code and Codex command-line tools you already use. Plans and reports can use one model and the live interview another.

## Requirements

- macOS 26 or later on Apple silicon. Translation in the live transcript needs a one-time download of the language pair, which Prepvox offers in Settings.
- A model, one of:
  - an [Anthropic API key](https://console.anthropic.com). Usage is billed by Anthropic. A 30-minute interview with the default models usually costs well under one US dollar;
  - [Ollama](https://ollama.com) or [LM Studio](https://lmstudio.ai) with a downloaded model, free and fully on your Mac;
  - an API key for OpenAI, OpenRouter or another OpenAI-compatible server;
  - an installed and signed-in [Claude Code](https://code.claude.com) or [Codex](https://developers.openai.com/codex) CLI. See the notes under [Models](#models).
- Optional: an [ElevenLabs API key](https://elevenlabs.io) for more natural voices and more accurate recognition of accented speech. Interviews and practice lessons in Russian need it.
- Headphones are recommended, so the interviewer's voice doesn't reach your microphone.

## Install

1. Download [Prepvox.zip](https://github.com/artem-zuev/prepvox/releases/latest/download/Prepvox.zip), unzip it and move **Prepvox** to **Applications**.
2. Open Prepvox. macOS blocks it, because the app is not notarized by Apple. Close the warning.
3. Open **System Settings → Privacy & Security**, scroll down to **Security** and click **Open Anyway**. The button is there for about an hour after you tried to open the app.
4. Confirm with your password. After that Prepvox opens like any other app.

If you would rather not make this exception, build the app yourself: a copy you built opens without a warning.

## Build from source

You need Xcode 26 or the Command Line Tools for Xcode 26.

```bash
git clone https://github.com/artem-zuev/prepvox.git
cd prepvox
scripts/bundle.sh
open build/Prepvox.app
```

`scripts/bundle.sh` builds a release binary and puts it in `build/Prepvox.app` with an ad-hoc signature.

The ad-hoc signature changes with every build, so after a rebuild or an update macOS may ask again for access to the microphone and to the API keys in the Keychain.

## Getting started

1. Open **Settings** with the gear in the sidebar or ⌘,. Under **Models**, add your Anthropic key or choose another provider for each of the two roles.
2. Under **Audio**, pick your microphone and headphones, then use **Test microphone** to check the level and the sensitivity.
3. Create an interview: paste the vacancy and your resume, then choose the languages and the length.
4. Press **Start interview**. The model prepares a plan, and then the lobby lets you begin.
5. After the interview, open the report from the interview's page.
6. To work on weak topics, press **Study weak topics** in the report and then **Practice weak topics**.

## Models

Settings → **Models** has two roles. **Plans, feedback and lessons** prepares interview and lesson plans and writes reports, study guides and the explanations in them, so a larger model helps. **Live interview** talks with you, in lessons too, so speed matters more. Each role has its own provider, model and effort.

**Effort** is Low, Medium or High. Higher effort means a longer think before the answer, so keep it low for the live interview. Prepvox passes the level to the Anthropic API, Claude CLI, Codex CLI and OpenAI-compatible servers. OpenAI's GPT-3.5 and GPT-4 families don't have this setting, so for them Prepvox leaves it out. Ollama is described below.

| Provider | Status |
| --- | --- |
| Anthropic API | Supported |
| Claude CLI | Experimental, see the note on terms below |
| Ollama | Experimental — not yet verified end to end |
| LM Studio and OpenAI-compatible servers | Experimental — not yet verified end to end |
| Codex CLI | Experimental — not yet verified end to end |

Reports of what works and what doesn't are welcome in the issues.

### Ollama (experimental)

1. Install [Ollama](https://ollama.com) and pull a model in Terminal, for example `ollama pull qwen3`.
2. In Settings → Models, choose **Ollama** for a role, pick the model from the list and press **Check**.

Prepvox asks Ollama for a 32,768-token context by default. Ollama's own default is much smaller and silently drops the start of a long conversation, so Prepvox turns that off: if a transcript does not fit, you get an error instead of feedback on half an interview. Raise **Context size** if you see it. Effort Low turns thinking off, Medium leaves the model's default, and High turns thinking on and needs a model that can think.

### LM Studio and OpenAI-compatible servers (experimental)

1. In [LM Studio](https://lmstudio.ai), download a model, open the **Developer** tab and start the server.
2. Choose **LM Studio / OpenAI-compatible server** for a role. The default address is `http://localhost:1234/v1`. Pick the model and press **Check**.

The context size is set when LM Studio loads the model. For OpenAI, OpenRouter or another server, change the address and add the API key. The key is stored in the Keychain for that server only, and Prepvox sends it only over https or to your own Mac.

### Claude CLI (experimental)

Prepvox can run the [Claude Code](https://code.claude.com) CLI you installed and signed in to. It starts the CLI without tools, settings, plugins, MCP servers or CLAUDE.md files, in a temporary folder of its own, and passes the whole conversation each time. The first words of each reply come about 1–4 seconds after a request, later than with the API.

Anthropic's [terms](https://code.claude.com/docs/en/legal-and-compliance) don't allow third-party apps to use claude.ai subscription plans without Anthropic's approval. Prepvox does not have this approval. Using this option is your decision and at your own risk.

### Codex CLI (experimental)

Prepvox can run the [Codex](https://developers.openai.com/codex) CLI you installed and signed in to with `codex login`. Codex returns each answer in one piece, so for the live interview pick a fast model. With GPT-5.6 Luna and Low effort a reply takes 3–6 seconds, and Prepvox starts it while you pause, so the interviewer usually answers 1–3 seconds after you finish. Larger models wait longer.

Prepvox replaces Codex's built-in instructions with its own. Codex still reads your global `~/.codex/AGENTS.md`, but Prepvox's instructions rank higher.

Codex has no switch that turns all of its tools off. Prepvox runs it in a read-only sandbox, in a temporary folder of its own, and stops it and discards the answer as soon as it tries to use a tool. A read-only sandbox can still read your files, so prefer another provider for a vacancy text you don't trust.

Prepvox looks for both CLIs in `/opt/homebrew/bin`, `/usr/local/bin` and `~/.local/bin`, because an app opened from Finder does not see your shell's `PATH`. Set the path in Settings if yours is elsewhere.

## Privacy

Interviews, practice lessons, courses, transcripts and recordings are stored only on your Mac, in `~/Library/Application Support/Prepvox`. Your microphone is recorded for the whole session into one file, `answers/session.m4a` in the interview's folder, so that you can replay your answers. A study guide is stored in the same folder as `study-guide.md`, and the explanations you asked for as `study-guide-explanations.json`. A practice lesson has its own folder with its questions, cards, your answers and the tutor's marks. A lesson from a study guide also keeps a copy of the chosen topics there, `practice-material.md`, so it does not depend on the interview. API keys are stored in the macOS Keychain and are not written to disk caches. Prepvox has no analytics and no server of its own.

- The vacancy, your resume, the transcript and, for a course, your student profile are sent to the model provider you chose:
  - Anthropic API: to Anthropic.
  - Ollama and LM Studio on your Mac: they stay on your Mac.
  - Another OpenAI-compatible server: to that server and whoever runs it.
  - Claude CLI and Codex CLI: to Anthropic or OpenAI through your own Claude Code or Codex account, under that account's terms.
- A question about a study guide sends the same provider your question, the selected text, the section it is in with its earlier explanations, and the headings of the other sections.
- A practice lesson sends the same provider the topics you typed or the chosen sections of the study guide with their explanations, then the lesson plan and the conversation. The report adds the marks. A practice lesson does not send the vacancy or your resume, but the sections of a study guide can quote your interview answers.
- If an ElevenLabs key is set, your voice is streamed to ElevenLabs for recognition, and the lines of the interviewer, teacher or tutor are sent to ElevenLabs to be spoken. The recording itself is not uploaded.
- Settings make a few small requests of their own: **Check** sends a key to the service it belongs to, the model pickers ask your server or Ollama for its list of models, and with an ElevenLabs key the voice list and the voice samples come from ElevenLabs.
- Without ElevenLabs, recognition and voices run on your Mac. Translation always does. macOS downloads the speech and translation languages from Apple the first time you need them.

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

See [CONTRIBUTING.md](CONTRIBUTING.md) before you open a pull request, and [SECURITY.md](SECURITY.md) to report a vulnerability.

## License

[MIT](LICENSE). The avatars in `Resources/Avatars` were generated with AI for this project and are covered by the same license.
