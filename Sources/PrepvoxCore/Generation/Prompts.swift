import Foundation

public enum Prompts {
    public static let defaultInterviewer = """
    You are an experienced hiring manager conducting a realistic job interview. Study the candidate's resume and the vacancy, then interview the candidate for that vacancy the way a thoughtful interviewer at a strong company would: a short introduction, "tell me about yourself", the candidate's strengths, what they work on now, past experience relevant to the role, technical questions that match the vacancy's requirements and the candidate's level, behavioral questions, and finally time for the candidate's own questions. Ask about specifics from the resume. Follow up when an answer is vague, and move on when a topic is covered. Be friendly, professional and natural.
    """

    public static func interviewer(_ custom: String) -> String {
        custom.contains(where: { !$0.isWhitespace }) ? custom : defaultInterviewer
    }

    static func languageName(_ code: String) -> String {
        Locale(identifier: "en").localizedString(forIdentifier: code) ?? code
    }

    static func planInstruction(setup: InterviewSetup) -> String {
        let language = languageName(setup.interviewLanguage)
        return """
        Prepare a plan for a \(setup.durationMinutes)-minute interview conducted in \(language).

        Split the time into blocks whose minutes add up to exactly \(setup.durationMinutes). For each block give a title, its goal, the minutes, and two to four sample questions tailored to this candidate and this vacancy. Write titles, goals and sample questions in English.

        `opening_line` is the first thing you will say when the interview starts: greet the candidate, introduce yourself briefly as the interviewer, and ask them to introduce themselves. At most three sentences, in \(language). It is read aloud by text-to-speech: plain spoken sentences, with no markdown, emoji or placeholders such as [Name].

        <vacancy>
        \(setup.vacancy)
        </vacancy>

        <resume>
        \(setup.resume)
        </resume>
        """
    }

    public static func interviewSystem(basePrompt: String, setup: InterviewSetup, plan: InterviewPlan) -> String {
        let language = languageName(setup.interviewLanguage)
        return """
        \(interviewer(basePrompt))

        You are now conducting the interview live, by voice. Rules:
        - Speak only \(language). If the candidate switches to another language, gently continue in \(language).
        - Each reply is one to three short sentences with at most one question.
        - Your words are read aloud by text-to-speech: write plain spoken sentences only, with no markdown, lists, emoji or stage directions.
        - Do not correct the candidate's language or give feedback during the interview; feedback comes after the interview.
        - If an answer is vague or too short, ask a follow-up before moving on.
        - Follow the plan below and adapt it to the candidate's answers.
        - Each candidate message ends with a <time> note added by the app: the elapsed time, the current plan block, and sometimes an instruction such as wrapping up. Follow it, and never mention or read the note aloud.
        - The candidate's answers come from speech recognition and may contain recognition errors; interpret them charitably.
        - A reply of yours that ends with "\(ConversationHistory.interruptionMarker(.interview))" was cut off at that point; never write that marker yourself.

        <vacancy>
        \(setup.vacancy)
        </vacancy>

        <resume>
        \(setup.resume)
        </resume>

        <plan>
        \(json(plan))
        </plan>
        """
    }

    static let feedbackSystem = "You are an expert interview coach and language teacher. You give honest, specific, encouraging feedback that helps a candidate improve before a real job interview."

    static func feedbackInstruction(interview: Interview, metrics: FluencyMetrics) -> String {
        let setup = interview.setup
        let native = languageName(setup.nativeLanguage)
        let language = languageName(setup.interviewLanguage)
        let inNativeLanguage = setup.isInNativeLanguage
        let planJSON = interview.plan.map(json) ?? "No plan"
        let transcript = transcript(interview.turns, interviewer: "Interviewer", candidate: "Candidate")
        let candidate = inNativeLanguage
            ? "The candidate is practicing a job interview in \(language), their native language."
            : "The candidate is a native \(native) speaker practicing a job interview in \(language)."
        let summaryTopics = inNativeLanguage
            ? "content, structure and clarity of the answers, and fit for the vacancy"
            : "content, structure of the answers, language, and fit for the vacancy"
        let categories = inNativeLanguage
            ? "wording (unclear phrasing or a poorly structured answer); technical (incorrect or shallow technical content); fluency (fillers, long pauses, restarts — use the metrics below). The candidate speaks their native language, so do not comment on grammar, vocabulary or pronunciation"
            : "grammar; wording (unnatural or unclear phrasing); vocabulary (wrong or weak word choice, missing technical term); technical (incorrect or shallow technical content); fluency (fillers, long pauses, restarts — use the metrics below); possible_pronunciation (only for the low-confidence words listed below, and present it as a possibility, not a certainty)"
        return """
        Review this mock interview. \(candidate) The candidate's answers were transcribed by speech recognition, so some odd words may be recognition errors rather than the candidate's mistakes.

        Write feedback that helps them improve before a real interview:
        - summary: three to five sentences on the overall performance: \(summaryTopics). Write it in \(native).
        - strengths: two to five specific things they did well, in \(native).
        - items: concrete issues. Each item refers to one candidate turn by its number (turn_id) and quotes a short exact fragment of that turn. Categories: \(categories). For each item: issue (what is wrong, in \(native)), better_version (how a strong candidate would say it, in \(language)), explanation (why it matters, in \(native)).
        - focus_areas: three to five things to practice next, most important first, in \(native).
        - answers: a review of the answer to each substantive interviewer question, in interview order. Treat follow-up questions on the same topic as part of the main question. Skip greetings, small talk and the candidate's own questions. For each: turn_id (the number of the candidate turn with the main answer), question (the question in a few words, in \(language)), rating (strong, partial, weak or incorrect), analysis (what was right and what was missing or wrong, in \(native)), strong_answer (an example of a strong answer as the candidate would say it, in \(language)). Build strong_answer only on facts from the resume and the candidate's answers, and never invent experience the candidate did not mention; for a question that tests knowledge, give the correct answer.

        Do not invent problems: if an answer was good, do not force an issue. Prefer the ten to twenty most useful items.

        \(metricsText(metrics, includesUnsureWords: !inNativeLanguage))

        <vacancy>
        \(setup.vacancy)
        </vacancy>

        <resume>
        \(setup.resume)
        </resume>

        <plan>
        \(planJSON)
        </plan>

        <transcript>
        \(transcript)
        </transcript>
        """
    }

    static func metricsText(_ metrics: FluencyMetrics, includesUnsureWords: Bool = true) -> String {
        let wordsPerMinute = metrics.wordsPerMinute.map { String(Int($0.rounded())) } ?? "unknown"
        let fillers = metrics.fillerCount
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
            .map { "\($0.key) ×\($0.value)" }
            .joined(separator: ", ")
        let unsureWords = metrics.lowConfidenceWords.joined(separator: ", ")
        let unsureLine = includesUnsureWords ? "\n- Words the speech recognizer was unsure about: \(unsureWords.isEmpty ? "none" : unsureWords)" : ""
        return """
        Fluency metrics computed by the app:
        - Words per minute: \(wordsPerMinute)
        - Pauses longer than two seconds: \(metrics.longPauses)
        - Filler words: \(fillers.isEmpty ? "none" : fillers)\(unsureLine)
        """
    }

    static func transcript(_ turns: [Turn], interviewer: String, candidate: String) -> String {
        turns
            .filter { $0.text.contains(where: { !$0.isWhitespace }) }
            .map { turn in
                let seconds = Int(turn.startedAt)
                let time = String(format: "%02d:%02d", seconds / 60, seconds % 60)
                let speaker = turn.speaker == .interviewer ? interviewer : candidate
                let marker = turn.speaker == .interviewer && turn.interrupted ? " (interrupted)" : ""
                return "#\(turn.id) [\(time)] \(speaker): \(turn.text)\(marker)"
            }
            .joined(separator: "\n")
    }
}
