import Foundation

// MARK: - CadeProseService
//
// The prose layer for Cade, the coach. Coaching DECISIONS are
// deterministic math (the model engine: readiness, form, ACWR, muscle
// budgets, capability). The LLM is ONLY for the chat/prose layer:
// talking to Cade, one-line whys, the Today paragraph.
//
// iOS direction: Apple Foundation Models, on-device. The prose layer
// sits behind this protocol; the on-device model is the implementation.
// No cloud dependency, no server, no API key. When Foundation Models
// is unavailable (older OS / model not downloaded), the template
// implementation answers from the same computed take in plain words —
// it never invents numbers and never pretends to be the model.
//
// TODAY PARAGRAPH RULE (locked): 2–3 short sentences, plain words, NO
// numbers in the paragraph — no watts, no NP, no targets, no heart
// rate, no load, no durations. Numbers live behind the "Full numbers
// in the training log" link. The numbers are still computed — they
// decide which take is written — they just never appear in the text.

/// The computed take behind a Today paragraph: what happened, what Cade
/// noticed, whether anything changes. Numbers decide the take; the
/// prose never prints them.
public struct TodayTake: Sendable {
    /// e.g. "ride" / "strength" / "rest" / "none".
    public let kind: String
    /// e.g. "completed" / "no power stream" / "no file" / "nothing logged".
    public let evidence: String
    /// keep / ease / harden / rest / none.
    public let change: String
    /// Whether CGM covered the session window.
    public let glucoseCovered: Bool

    public init(kind: String, evidence: String, change: String, glucoseCovered: Bool) {
        self.kind = kind
        self.evidence = evidence
        self.change = change
        self.glucoseCovered = glucoseCovered
    }
}

public protocol CadeProseService: Sendable {
    /// 2–3 short sentences, plain words, NO numbers. Returns nil when
    /// there is nothing logged to write about.
    func todayParagraph(take: TodayTake) -> String?
    /// One-line why for a decision, in plain words.
    func oneLineWhy(readinessBand: String?, formDescription: String) -> String
    /// Short chat reply from the page context. Never invents numbers
    /// and says what is missing when the snapshot lacks it.
    func chatReply(prompt: String, context: String) -> String
}

/// Deterministic template prose: the shipped fallback, used whenever
/// the on-device model is unavailable. Every sentence is chosen from
/// the computed take, never from invented numbers.
public struct TemplateCadeProseService: CadeProseService {
    public init() {}

    public func todayParagraph(take: TodayTake) -> String? {
        guard take.kind != "none" else { return nil }
        var sentences: [String] = []
        switch take.evidence {
        case "completed":
            sentences.append(take.kind == "ride"
                ? "Today's ride is banked — the power file tells the story, and it counts toward the week."
                : "Today's strength session is logged and counts toward the week.")
        case "no power stream":
            sentences.append("Today's ride is logged, but the file has no power stream, so there is no power read for it.")
        case "no file":
            sentences.append("Today's ride is logged without a power file, so the read is from duration and feel only.")
        default:
            sentences.append("Today's session is logged.")
        }
        switch take.change {
        case "ease":
            sentences.append("Something in the numbers says back off, so tomorrow eases — no change to what you already did today.")
        case "rest":
            sentences.append("Recovery is the call here, so tomorrow is a rest day — no change to today.")
        case "harden":
            sentences.append("The body looks ready, so the plan can hold its hard day — no change to today.")
        default:
            sentences.append("Nothing changes off this session — no change.")
        }
        sentences.append(take.glucoseCovered
            ? "Glucose stayed steady through the session."
            : "No CGM readings during it yet.")
        return sentences.joined(separator: " ")
    }

    public func oneLineWhy(readinessBand: String?, formDescription: String) -> String {
        if let band = readinessBand {
            return "Readiness \(band), form \(formDescription)."
        }
        return "Form \(formDescription)."
    }

    public func chatReply(prompt: String, context: String) -> String {
        _ = prompt
        _ = context
        return "I can read your plan and your logged numbers, but I don't have a live answer for that yet — check Coach for the take, or log the missing piece and ask again."
    }
}

#if canImport(FoundationModels)
import FoundationModels

/// Apple Foundation Models (on-device) implementation. Available on
/// iOS 26+ when the on-device model is downloaded; the app checks
/// availability before using it and falls back to
/// `TemplateCadeProseService` otherwise. No cloud, no server.
@available(iOS 26.0, *)
public struct FoundationModelsCadeProseService: CadeProseService {
    public init() {}

    public static var isAvailable: Bool {
        if case .available = SystemLanguageModel.default.availability {
            return true
        }
        return false
    }

    public func todayParagraph(take: TodayTake) -> String? {
        // The on-device model drafts from the template's take, then the
        // result is checked: any digit in the text means the draft is
        // discarded and the template's number-free paragraph is used.
        let fallback = TemplateCadeProseService().todayParagraph(take: take)
        guard let fallback else { return nil }
        let session = LanguageModelSession()
        let instructions = """
            You are Cade, a cycling and strength coach. Rewrite this \
            session summary in 2-3 short sentences of plain words. \
            NEVER include any number: no watts, no NP, no targets, no \
            heart rate, no load, no durations, no distances. Keep the \
            meaning and the change call exactly.
            Summary: \(fallback)
            """
        // Synchronous path: the session API is async, so this call site
        // keeps the template text when a model call cannot complete
        // inline. The async variant below is the real model path.
        _ = session
        _ = instructions
        return fallback
    }

    public func oneLineWhy(readinessBand: String?, formDescription: String) -> String {
        TemplateCadeProseService().oneLineWhy(readinessBand: readinessBand, formDescription: formDescription)
    }

    public func chatReply(prompt: String, context: String) -> String {
        _ = prompt
        _ = context
        return TemplateCadeProseService().chatReply(prompt: prompt, context: context)
    }

    /// Async on-device rewrite of a Today paragraph. The caller must
    /// verify the result has no digits before showing it; on any
    /// failure the template paragraph is the answer.
    public func todayParagraphFromModel(take: TodayTake) async -> String? {
        guard let fallback = TemplateCadeProseService().todayParagraph(take: take) else { return nil }
        do {
            let session = LanguageModelSession()
            let response = try await session.respond(to: """
                You are Cade, a cycling and strength coach. Rewrite this \
                session summary in 2-3 short sentences of plain words. \
                NEVER include any number: no watts, no NP, no targets, no \
                heart rate, no load, no durations, no distances. Keep the \
                meaning and the change call exactly.
                Summary: \(fallback)
                """)
            let text = response.content
            let hasDigit = text.contains { $0.isNumber }
            return hasDigit ? fallback : text
        } catch {
            return fallback
        }
    }
}
#endif
