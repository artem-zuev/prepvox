# Contributing

Bug reports, fixes and ideas are welcome. For anything larger than a small fix, please open an issue first, so we can agree on the approach before you spend time on it.

By taking part you agree to the [Code of Conduct](CODE_OF_CONDUCT.md). Report vulnerabilities as described in [SECURITY.md](SECURITY.md), not in an issue.

## Build and test

You need macOS 26 and Xcode 26, or the Command Line Tools for Xcode 26.

```bash
swift build
scripts/test.sh
python3 scripts/latency.py --self-test
scripts/bundle.sh && open build/Prepvox.app
```

CI runs the first three commands on every pull request. Use `scripts/test.sh` instead of `swift test`: it also works without the full Xcode.

Tests don't need API keys, a microphone or a network connection.

## Code

- `PrepvoxCore` holds everything that can be tested without the UI or Apple's audio and speech frameworks. `Prepvox` holds the app and the adapters.
- Fix a bug together with a test that fails without the fix, when `PrepvoxCore` is involved.
- One type per file, one test suite per file.
- Prefer clear names to comments, and follow the style of the code around you.
- No new dependencies without an issue first. The project has none today.
- Text in the app, the code and the documentation is in English.

Two rules that are easy to break:

- Capture the microphone with `AVCaptureSession`, not with `AVAudioEngine.inputNode`. The engine drops the selected microphone when a Bluetooth headset reconfigures, and it can crash after a sample-rate change.
- Change saved interviews and courses with `AppState.update`, not by saving a copy you read earlier. An old copy overwrites newer changes and brings back deleted items.

## Commits and pull requests

- Commit messages follow [Conventional Commits](https://www.conventionalcommits.org): `fix(core): retry after a dropped connection`. The scope is `core`, `app`, or left out.
- One topic per pull request. Say what changes for the user and how you checked it.
- If you changed audio, speech or a model provider, say what you tested by hand and with which device or model.
- Don't include real resumes, vacancies, transcripts or API keys in tests, screenshots or logs.

Your contribution is licensed under the [MIT license](LICENSE) of the project.
