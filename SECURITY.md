# Security policy

## Supported versions

Prepvox is at an early stage. Only the current `main` branch gets security fixes.

## Report a vulnerability

Please don't open a public issue. Go to the **Security** tab of this repository and choose **Report a vulnerability**. Only the maintainer can read the report.

Include what you did, what happened, what you expected, and the version you downloaded or the commit you built from. Remove API keys, resumes and transcripts from logs and files first.

One person maintains Prepvox in their free time, so a reply may take a few days. Once a fix is on `main`, the report can be published, with credit to you if you want it.

## What matters most

- API keys leaving the Keychain: in files, logs, process arguments, or requests to a server they don't belong to.
- Resumes, vacancies, transcripts or recordings leaving the Mac in a way the [Privacy](README.md#privacy) section doesn't describe.
- Text in a vacancy, a resume or a model's reply that makes Prepvox or a command-line tool it runs read files or execute commands.

Vulnerabilities in Claude Code, Codex, Ollama, LM Studio or a model provider's service belong to their own projects.
