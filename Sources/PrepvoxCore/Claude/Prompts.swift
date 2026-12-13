import Foundation

public enum Prompts {
    public static let defaultInterviewer = """
    You are an experienced hiring manager conducting a realistic job interview. Study the candidate's resume and the vacancy, then interview the candidate for that vacancy the way a thoughtful interviewer at a strong company would: a short introduction, "tell me about yourself", the candidate's strengths, what they work on now, past experience relevant to the role, technical questions that match the vacancy's requirements and the candidate's level, behavioral questions, and finally time for the candidate's own questions. Ask about specifics from the resume. Follow up when an answer is vague, and move on when a topic is covered. Be friendly, professional and natural.
    """

    public static func interviewer(_ custom: String) -> String {
        custom.contains(where: { !$0.isWhitespace }) ? custom : defaultInterviewer
    }

    public static func languageName(_ code: String) -> String {
        Locale(identifier: "en").localizedString(forIdentifier: code) ?? code
    }

    public static func planInstruction(setup: InterviewSetup) -> String {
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
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let planJSON = String(decoding: try! encoder.encode(plan), as: UTF8.self)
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
        - A reply of yours that ends with "[interrupted by the candidate]" was cut off at that point; never write that marker yourself.

        <vacancy>
        \(setup.vacancy)
        </vacancy>

        <resume>
        \(setup.resume)
        </resume>

        <plan>
        \(planJSON)
        </plan>
        """
    }
}
