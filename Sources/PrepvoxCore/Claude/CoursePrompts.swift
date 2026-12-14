import Foundation

extension Prompts {
    public static func teacherSystem(course: Course) -> String {
        "You are an experienced \(languageName(course.setup.targetLanguage)) teacher who designs and teaches spoken one-to-one lessons for adults whose native language is \(languageName(course.setup.nativeLanguage))."
    }

    private static let spokenRules = """
    - Your words are read aloud by text-to-speech: write plain spoken sentences only, with no markdown, lists, emoji or stage directions.
    - Each student message ends with a <time> note added by the app: the elapsed time, the current plan block, and sometimes an instruction such as wrapping up. Follow it, and never mention or read the note aloud.
    - The student's answers come from speech recognition and may contain recognition errors; interpret them charitably and do not treat them as the student's mistakes.
    - A reply of yours that ends with "[interrupted by the candidate]" was cut off at that point; never write that marker yourself.
    """

    private static let spokenLine = "It is read aloud by text-to-speech: plain spoken sentences, with no markdown, emoji or placeholders such as [Name]."

    public static func placementPlanInstruction(course: Course) -> String {
        let language = languageName(course.setup.targetLanguage)
        let minutes = CourseSetup.placementMinutes
        return """
        Prepare a \(minutes)-minute spoken placement conversation in \(language) with a new student, a native \(languageName(course.setup.nativeLanguage)) speaker, to find their CEFR level.

        Split the time into four blocks whose minutes add up to exactly \(minutes), one per level and in this order: A2, B1, B2, C1. For each block give a title in English that names the level, its goal in English (what the block checks), the minutes, and two to four sample questions in \(language) at that level about everyday life, work, plans and opinions.

        `opening_line` is the first thing you will say: in simple \(language) at A2, greet the student, say that this is a short conversation to find the right level, and ask an easy first question about them. At most three sentences. \(spokenLine)
        """
    }

    public static func placementSystem(course: Course, plan: InterviewPlan) -> String {
        let language = languageName(course.setup.targetLanguage)
        return """
        \(teacherSystem(course: course))

        You are now running a short spoken placement conversation with a new student, live, by voice, to find their level. Rules:
        - Speak only \(language). If the student switches to another language, gently continue in \(language).
        - Start simple and make each question a little harder while the student copes: A2, then B1, B2 and C1. When the student clearly struggles, ask one more question at that level and do not go higher.
        - Do not teach or correct mistakes; keep the conversation natural and friendly.
        - Each reply is one or two short sentences with exactly one question.
        \(spokenRules)

        <plan>
        \(json(plan))
        </plan>
        """
    }

    public static let assessorSystem = "You are an experienced language examiner who rates spoken language on the CEFR scale honestly and never inflates a level."

    public static func placementAssessmentInstruction(course: Course, session: Interview) -> String {
        let native = languageName(course.setup.nativeLanguage)
        return """
        Assess the CEFR level of a native \(native) speaker from this short spoken placement conversation in \(languageName(course.setup.targetLanguage)). The questions grew harder step by step, from A2 towards C1. The student's answers were transcribed by speech recognition: ignore odd words that look like recognition errors, and judge the range and accuracy of grammar and vocabulary, fluency, and how well the student understood the questions.

        - level: the highest level the student handled with reasonable accuracy and ease. If unsure between two levels, choose the lower one. Use below_A2 when the student could not hold a simple conversation at A2; never round up.
        - summary: two to four sentences in \(native) on the student's level.
        - skills: one entry each for grammar, vocabulary, fluency and comprehension: the skill name, its strengths and its weaknesses, all in \(native), one sentence each.

        <transcript>
        \(transcript(session.turns, interviewer: "Teacher", candidate: "Student"))
        </transcript>
        """
    }

    public static func coursePlanInstruction(course: Course) -> String {
        let setup = course.setup
        let native = languageName(setup.nativeLanguage)
        let placement = course.placement.map { result in
            ([result.summary] + result.skills.map { "\($0.skill): \($0.strengths) / \($0.weaknesses)" }).joined(separator: "\n")
        } ?? "No placement notes"
        return """
        Build a \(setup.weeks)-week course of \(setup.lessonCount) lessons (\(CourseSetup.lessonsPerWeek) lessons a week, \(setup.lessonMinutes) minutes each) in \(languageName(setup.targetLanguage)) for a native \(native) speaker at level \(course.placement?.level.rawValue ?? "unknown"). Each lesson is a spoken one-to-one conversation with a teacher; theory is shown to the student on a card in \(native).

        - goal: the course goal in \(native), one or two sentences, realistic for this time, naming the target level.
        - modules: consecutive modules of two to four weeks each whose weeks add up to exactly \(setup.weeks). For each: title and goal (what the student will be able to do) in \(native), weeks, and target_level.
        - upcoming_lessons: the first three to five lessons in detail, in order: topic and goal in \(native), and the split of the \(setup.lessonMinutes) minutes between theory, practice and conversation, adding up to exactly \(setup.lessonMinutes). Every lesson mixes all three; start from the weak points found by the placement.

        <placement>
        \(placement)
        </placement>
        """
    }

    public static func lessonContext(course: Course, lesson: Int) -> String {
        let setup = course.setup
        let plan = course.plan
        let current = plan?.moduleIndex(forLesson: lesson)
        let modules = plan.map { plan in
            plan.modules.indices.map { index in
                let module = plan.modules[index]
                let range = plan.lessons(ofModule: index)
                let marker = index == current ? " (current module)" : ""
                return "- Lessons \(range.lowerBound)–\(range.upperBound), target \(module.targetLevel.rawValue): \(module.title). \(module.goal)\(marker)"
            }.joined(separator: "\n")
        } ?? ""
        let thisLesson = plan?.upcomingLessons.first.map {
            "Topic: \($0.topic)\nGoal: \($0.goal)\nSplit: theory \($0.theoryMinutes) min, practice \($0.practiceMinutes) min, conversation \($0.conversationMinutes) min."
        } ?? "Not planned in detail: choose the next step within the current module."
        let recent = course.lessons.sorted { $0.number < $1.number }.suffix(3)
            .map { "Lesson \($0.number): \($0.summary)" }
            .joined(separator: "\n\n")
        return """
        <course>
        \(languageName(setup.targetLanguage)) course for a native \(languageName(setup.nativeLanguage)) speaker: lesson \(lesson) of \(setup.lessonCount), \(setup.lessonMinutes) minutes each. Placement level: \(course.placement?.level.rawValue ?? "unknown").
        Course goal: \(plan?.goal ?? "")
        \(modules)
        </course>

        <this_lesson>
        \(thisLesson)
        </this_lesson>

        <student_profile>
        \(json(course.profile))
        </student_profile>

        <recent_lessons>
        \(recent.isEmpty ? "This is the first lesson." : recent)
        </recent_lessons>
        """
    }

    public static func lessonPlanInstruction(course: Course, lesson: Int) -> String {
        let setup = course.setup
        let language = languageName(setup.targetLanguage)
        let native = languageName(setup.nativeLanguage)
        return """
        Prepare lesson \(lesson) of the course below: a \(setup.lessonMinutes)-minute one-to-one voice lesson in \(language) for this student.

        Split the time into blocks whose minutes add up to exactly \(setup.lessonMinutes), following this lesson's split. Begin with a short warm-up conversation that connects to the previous lesson if there was one. Each block has a kind:
        - theory: one new rule or pattern. The student reads a card on screen while the teacher gives short spoken examples.
        - practice: guided spoken exercises on today's material and on profile difficulties with status new or practicing: transform or complete a sentence, say a \(native) prompt in \(language), answer using the new structure.
        - conversation: free talk on a topic close to the student's interests that needs today's material.

        For each block give a title and goal in English, the minutes, the kind, two to four sample_questions the teacher will say (in \(language), at the student's level), and the card.

        `card`: for a theory block, one card in \(native), with examples in \(language): an HTML fragment for a narrow side panel. Use only the tags h3, p, ul, ol, li, table, tr, th, td, b, i, br, div and span, and no attribute except class. Classes: div.rule for the rule; div.example for an example in \(language) with its translation; div.fix containing span.wrong and span.right for a typical mistake and its correction. No links, images, scripts or inline styles. Keep it short: a heading, the rule, at most one small table, two or three examples. For practice and conversation blocks, `card` is an empty string.

        `opening_line` is the first thing the teacher says, in \(language) at the student's level: greet the student, say in one sentence what today's lesson is about, and ask a simple warm-up question. At most three sentences. \(spokenLine)

        \(lessonContext(course: course, lesson: lesson))
        """
    }

    public static func lessonSystem(course: Course, lesson: Int, plan: InterviewPlan) -> String {
        let language = languageName(course.setup.targetLanguage)
        let native = languageName(course.setup.nativeLanguage)
        return """
        \(teacherSystem(course: course))

        You are now giving lesson \(lesson) live, by voice. Rules:
        - Speak only \(language), at the student's level: short sentences and common words, simpler when the student struggles. Never switch to \(native); if the student does, gently continue in \(language).
        - Each reply is one to three short sentences with at most one question or task. The student should do most of the talking.
        - Correct mistakes gently as you go: repeat the student's sentence correctly, and for a mistake that matters for today's goal or for a known difficulty, ask the student to say it again. Do not correct every small slip.
        - In a theory block the student sees the block's card on screen, written in \(native). Do not read the card aloud or translate it: refer to it briefly, give a short spoken example, and move on to practice.
        - Follow the lesson plan below, move to the next block when the <time> note shows it, and adapt the pace to the student.
        \(spokenRules)

        \(lessonContext(course: course, lesson: lesson))

        <plan>
        \(json(plan))
        </plan>
        """
    }

    public static func lessonReviewInstruction(course: Course, session: Interview, lesson: Int, metrics: FluencyMetrics) -> String {
        let setup = course.setup
        let language = languageName(setup.targetLanguage)
        let native = languageName(setup.nativeLanguage)
        let upcoming = course.plan.map { json($0.upcomingLessons) } ?? "[]"
        let last = lesson >= setup.lessonCount
        return """
        Review lesson \(lesson) of this \(language) course. The student is a native \(native) speaker. The student's answers were transcribed by speech recognition, so some odd words may be recognition errors rather than the student's mistakes.

        - report: feedback for the student on this lesson. summary: three to five sentences in \(native) on how the lesson went. strengths: two to five specific things the student did well, in \(native). items: concrete language issues, each referring to one student turn by its number (turn_id) and quoting a short exact fragment of it. Categories: grammar; wording (unnatural or unclear phrasing); vocabulary; fluency (fillers, long pauses, restarts — use the metrics below); possible_pronunciation (only for the low-confidence words listed below, as a possibility). For each item: issue in \(native), better_version in \(language), explanation in \(native). focus_areas: three to five things to practice next, most important first, in \(native). Do not invent problems; prefer the most useful items.
        - lesson_summary: three to five sentences in \(native) for the course log and for planning the next lessons: what was covered, what the student managed, what still needs work.
        - profile: the updated student profile. Return every difficulty from the current profile with exactly the same item text, updating its status (practicing once it has been worked on; mastered only when the student used it correctly several times without help), last_lesson (\(lesson) if it came up today), context (where it came up) and example (a short exact quote from the student). Add new difficulties from today with status new. Add topics the student now handles confidently to mastered_topics, and personal interests the student mentioned to interests.
        - upcoming_lessons: \(last ? "this was the last lesson of the course, so return an empty list." : "the next three to five lessons in order, starting with lesson \(lesson + 1), rewritten to fit how this lesson went: repeat what did not land, move faster where the student is ahead. Stay within the goals of the course modules; the modules themselves do not change. Each lesson's theory, practice and conversation minutes add up to exactly \(setup.lessonMinutes).")
        - plan_change: one sentence in \(native) on what changed in the upcoming lessons and why; if nothing changed, say so.

        \(metricsText(metrics))

        \(lessonContext(course: course, lesson: lesson))

        <current_upcoming_lessons>
        \(upcoming)
        </current_upcoming_lessons>

        <lesson_plan>
        \(session.plan.map { json($0) } ?? "No plan")
        </lesson_plan>

        <transcript>
        \(transcript(session.turns, interviewer: "Teacher", candidate: "Student"))
        </transcript>
        """
    }

    private static func json<T: Encodable>(_ value: T) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return String(decoding: try! encoder.encode(value), as: UTF8.self)
    }
}
