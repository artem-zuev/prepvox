# Changelog

Notable changes to Prepvox. Version numbers follow [Semantic Versioning](https://semver.org).

## Unreleased

- Interviews in Russian. They need an ElevenLabs key, because the Mac's speech recognition does not support Russian. Without a key, the new interview form explains this before an interview is created.
- An interview in your native language has no translation, and its report leaves out grammar, vocabulary and pronunciation.
- The report reviews your answer to each question: a rating, what was missing or wrong, and an example of a strong answer. Reports of earlier interviews stay as they were.
- Filler words are counted in Russian answers too.
- A study guide on weak topics. **Study weak topics** in the report's focus areas asks the model for plans, feedback and lessons to write a Markdown document that explains each topic you answered weakly, with a worked example, trade-offs, an answer to give and self-check questions. It opens in its own window and can be exported as Markdown.
- Explanations inside the study guide. Select text in it, press the button next to the selection or ⌘E, and ask a question or choose **More detail** or **Another example**. The answer is added after the selected place, with your question and the time, and is included in the Markdown export. **Write again…** tells you how many explanations it will delete.
- Practice lessons by voice, in the new **Practice** section. A tutor asks questions on technical topics, corrects a wrong answer right away, shows a card with the explanation and asks one check question. Start one with **Practice weak topics** next to a study guide or with **New practice…** for your own topics. The results are ready right after the lesson, and the report checks the tutor's marks again.

## 0.1.0

The first public version.

- Mock interviews by voice, planned from a vacancy and a resume, in English, German, French, Spanish, Italian and Brazilian Portuguese.
- A live transcript with on-device translation.
- A feedback report on grammar, wording, vocabulary, technical answers and fluency, with replay of your answers.
- Language courses with a spoken level check, a course plan, lessons with theory cards, and a review after each lesson.
- Models from the Anthropic API. Experimental support for Claude CLI, Codex CLI, Ollama, LM Studio and OpenAI-compatible servers.
- Apple's on-device speech recognition and voices, or ElevenLabs with your own key.
