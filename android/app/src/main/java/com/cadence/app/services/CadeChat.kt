package com.cadence.app.services

/**
 * CadeChat — the LLM layer for talking to Cade.
 *
 * Coaching decisions are DETERMINISTIC MATH (the model engine in
 * `engine/`). The LLM is ONLY for the chat / prose layer: talking to
 * Cade, one-line whys, the Today paragraph. It never decides a workout,
 * never sets a number, and never sees glucose for dosing.
 *
 * On Android the on-device equivalent is an HONEST STUB behind the
 * [CadeLanguageModel] interface: no cloud dependency, no server,
 * nothing invented. The stub answers from deterministic templates
 * built from the engine's own outputs (the decision + its one-line
 * why), and labels itself as such. A real on-device model can replace
 * this implementation later without touching the UI or the engine.
 *
 * STUB — see android/README.md. Do not present stub answers as a
 * live language model.
 */
interface CadeLanguageModel {
    /** Reply to a chat message, grounded in the supplied context. The context is engine output (decision, why line, readiness, form) — never raw health data beyond what the engine already used. */
    suspend fun reply(message: String, context: CadeContext): String

    /** A one-line why for a coaching decision, in Cade's voice. */
    suspend fun oneLineWhy(decision: String, whyLine: String): String
}

data class CadeContext(
    val readinessScore: Int?,
    val readinessBand: String?,
    val formTSB: Double?,
    val todayDecision: String?,
    val todayWhyLine: String?
)

/** STUB implementation: deterministic, template-based, no model. */
class OnDeviceCadeStub : CadeLanguageModel {

    override suspend fun reply(message: String, context: CadeContext): String {
        val lower = message.lowercase()
        return when {
            "readiness" in lower || "ready" in lower -> {
                val score = context.readinessScore?.let { "Your readiness is $it (${context.readinessBand ?: ""})." }
                    ?: "There is not enough data yet for a readiness score."
                "$score ${context.todayWhyLine ?: "Check the Coach tab for today's plan."}"
            }
            "today" in lower || "workout" in lower || "ride" in lower -> {
                context.todayDecision?.let { "Today is a $it day. ${context.todayWhyLine ?: ""}" }
                    ?: "Today's plan is on the Coach tab — open it and I'll walk through it with you."
            }
            "form" in lower || "tired" in lower || "fatigue" in lower -> {
                context.formTSB?.let { "Your form is ${it.toInt()} TSS points. ${context.todayWhyLine ?: ""}" }
                    ?: "Form needs a few weeks of logged load before it means anything."
            }
            else -> {
                "I can talk through today's plan, your readiness, or your form — ask me about one of those. " +
                    "(On-device chat is a stub in this build; coaching decisions still come from the model engine.)"
            }
        }
    }

    override suspend fun oneLineWhy(decision: String, whyLine: String): String {
        // The engine's why line already IS the one-line why; the stub
        // only frames it in Cade's voice, never invents numbers.
        // Coach decision voice (web v56): "Here's what you can do" —
        // every decision branch a single positive "You can…" statement,
        // never should/must, no can-vs-should anywhere.
        return "Here's what you can do: $decision — $whyLine"
    }

    /** Frame any engine decision in Cade's "Here's what you can do" voice. */
    fun decisionVoice(decisionText: String): String {
        val trimmed = decisionText.trim()
        if (trimmed.startsWith("You can", ignoreCase = true)) return trimmed
        return "Here's what you can do: $trimmed"
    }
}
