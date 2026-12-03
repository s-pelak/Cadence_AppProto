import Foundation

// MARK: - LearnContent
//
// Static science-check content data for the Learn tab (Settings →
// Learn → "The science check"). Every coaching rule is audited against
// established principles, with a verdict per rule:
//
//   established — backed by peer-reviewed evidence / a named model.
//   practice    — standard coaching practice, weaker direct evidence.
//   heuristic   — a stated working rule of the app, flagged as such.
//
// The audit covers the user's own requests too: if a rule is dumb or
// questionable, it is flagged here, not hidden. This file is pure
// general science — not how the app works, and never personal advice.
// Insulin content is general educational information only, never
// personal dosing advice.
//
// The Learn tab reads this file; nothing here is computed from user data.

public enum ScienceVerdict: String, Sendable, Codable {
    /// Backed by peer-reviewed evidence / a named model.
    case established
    /// Standard coaching practice, weaker direct evidence.
    case practice
    /// A stated working rule of the app, flagged as such.
    case heuristic
    /// No published grounding — named rather than hidden.
    case flagged

    /// Display label, e.g. "Established".
    public var label: String { rawValue.capitalized }
}

public struct ScienceCheckEntry: Sendable, Identifiable {
    public let id: UUID
    /// The coaching rule, stated plainly.
    public let rule: String
    public let verdict: ScienceVerdict
    /// Named source (author / model), e.g. "Banister (1975)".
    public let source: String
    /// One or two lines of plain-language detail.
    public let detail: String

    public init(rule: String, verdict: ScienceVerdict, source: String, detail: String) {
        self.id = UUID()
        self.rule = rule
        self.verdict = verdict
        self.source = source
        self.detail = detail
    }
}

public struct LearnTopic: Sendable, Identifiable {
    public let id: UUID
    public let title: String
    public let body: String

    public init(title: String, body: String) {
        self.id = UUID()
        self.title = title
        self.body = body
    }
}

/// One Learn article.
public struct LearnArticle: Identifiable {
    public let id: String
    public let title: String
    public let summary: String
    public let body: [String] // Short paragraphs / lines.
    public let group: String

    public init(id: String, title: String, summary: String, body: [String], group: String) {
        self.id = id
        self.title = title
        self.summary = summary
        self.body = body
        self.group = group
    }
}

public enum LearnContent {

    // MARK: The science check

    public static let scienceCheck: [ScienceCheckEntry] = [
        ScienceCheckEntry(
            rule: "Fitness (CTL) is a 42-day exponentially weighted average of daily training load; fatigue (ATL) is the 7-day equivalent; form (TSB) is CTL minus ATL.",
            verdict: .established,
            source: "Banister impulse-response model; Coggan Performance Manager",
            detail: "The standard impulse-response model of training. CTL and ATL decay at fixed rates (42 and 7 days). Form is the balance going into the day, in TSS points — never a percentage."
        ),
        ScienceCheckEntry(
            rule: "TSS = (duration × NP × IF) / (FTP × 3600) × 100, where IF = NP / FTP.",
            verdict: .established,
            source: "Coggan / TrainingPeaks",
            detail: "TSS scales with both duration and intensity, weighted by normalized power so variable efforts count more than their average. It needs a valid FTP and a power meter."
        ),
        ScienceCheckEntry(
            rule: "Session load = session RPE × duration in minutes, for sessions without power (including all strength work).",
            verdict: .established,
            source: "Foster et al. (session-RPE)",
            detail: "A validated way to quantify load without a power meter. TSS is not perfectly comparable across sports — the conversion is stated wherever the number is shown."
        ),
        ScienceCheckEntry(
            rule: "Monotony = mean daily load / standard deviation of daily load over 7 days; strain = weekly load × monotony.",
            verdict: .established,
            source: "Foster et al.",
            detail: "High monotony (the same load every day) plus high strain is associated with more illness and overtraining symptoms. Variety in the week is protective."
        ),
        ScienceCheckEntry(
            rule: "Acute:chronic workload ratio (ACWR): acute = mean load of the last 7 days, chronic = mean of the last 28 days. Sweet spot 0.8–1.3; above it, ease.",
            verdict: .established,
            source: "Gabbett",
            detail: "Rapid spikes in load relative to what the athlete is used to carry the most injury risk. The ratio needs 28 days of history before it means anything."
        ),
        ScienceCheckEntry(
            rule: "Training zones exist because different intensities drive different adaptations: easy riding builds aerobic base, threshold work raises the ceiling, VO2max work raises the top end.",
            verdict: .established,
            source: "Coggan power zones; Seiler polarized / pyramidal training",
            detail: "Zones are anchored to FTP (power) or threshold heart rate. Sweet spot (88–94% FTP) is the efficient middle: most of the threshold benefit at a lower cost."
        ),
        ScienceCheckEntry(
            rule: "Progressive overload: to get stronger, load, reps or sets must rise gradually over weeks.",
            verdict: .established,
            source: "Standard resistance-training literature",
            detail: "Small, regular steps beat big jumps. The app steps one owned rack weight at a time, then reps, then a set."
        ),
        ScienceCheckEntry(
            rule: "RPE / reps-in-reserve autoregulation: never train to failure; keep 1–2 reps in reserve. Sets at RPE 7 or below step up; RPE 8 holds with a rep added; RPE 9–10 or missed reps step down.",
            verdict: .established,
            source: "Helms / RIR-based autoregulation literature",
            detail: "Training to failure costs far more recovery than it buys in strength, especially in-season next to hard riding. RIR is the brake that keeps strength work from wrecking the bike."
        ),
        ScienceCheckEntry(
            rule: "Periodisation: base (higher reps, moderate load) → build (heavier, lower-rep strength and power) → pre-race (maintenance, volume down, intensity kept).",
            verdict: .established,
            source: "Bompa / standard periodisation",
            detail: "Strength emphasis shifts with the season. The taper keeps intensity and cuts volume so freshness returns without losing the adaptation."
        ),
        ScienceCheckEntry(
            rule: "On-bike fueling: 50–60 g carbs/hour on rides over 90 minutes, building toward 75–90 g/hour; up to 90 g/hour over 2.5 hours with mixed carbohydrate sources.",
            verdict: .established,
            source: "Jeukendrup (endurance fueling)",
            detail: "The gut can be trained to absorb more carbohydrate. Glucose-only fueling caps near 60 g/hour; adding fructose lifts the ceiling. Rescue glucose is separate from fuel carbs."
        ),
        ScienceCheckEntry(
            rule: "Protein 1.6–2.0 g/kg/day supports training adaptation; distribute roughly 30 g per meal.",
            verdict: .established,
            source: "Morton et al. (protein and resistance training)",
            detail: "More than ~2.0 g/kg/day adds little for most athletes. Per-meal distribution matters: muscle protein synthesis responds to each meal's dose."
        ),
        ScienceCheckEntry(
            rule: "Time in range, average glucose, GMI and coefficient of variation describe CGM data; GMI (%) = 3.31 + 0.02392 × mean glucose (mg/dL).",
            verdict: .established,
            source: "Battelino et al. (CGM / time in range)",
            detail: "These are descriptive statistics over readings — trends, not treatment decisions. They never produce a dose or a basal change."
        ),
        ScienceCheckEntry(
            rule: "A race-day taper: cut volume the week before an A race while keeping some intensity, so form peaks near +15 to +25 TSB.",
            verdict: .practice,
            source: "Standard taper practice (Mujika)",
            detail: "Most athletes feel best with a short, sharp taper rather than a long layoff. B races get a short taper; C races get none."
        ),
        ScienceCheckEntry(
            rule: "Per-zone capability levels 1–10 per sport, moving up when sessions are nailed and down when they are struggled, decaying after missed time.",
            verdict: .practice,
            source: "TrainerRoad Progression Levels (concept); coaching practice",
            detail: "The levels are the app's mid-term memory of what the athlete can currently do. They are not a rank against other riders and are never shown as one."
        ),
        ScienceCheckEntry(
            rule: "Muscle-group budgets: every session writes load into legs, arms/shoulders, back/lats, chest and core, and the daily pass checks recent load per group before prescribing.",
            verdict: .heuristic,
            source: "Cadence coaching model (app rule)",
            detail: "A stacking guard, not measured physiology: swim uses arms and so does a lift day, bike uses core. The fractions are stated heuristics, visible in Debug."
        ),
        ScienceCheckEntry(
            rule: "Readiness composite (sleep, HRV, resting HR, form, recent load) scored 1–100 with bands Poor / Low / Moderate / High / Prime.",
            verdict: .heuristic,
            source: "Cadence coaching model (app rule)",
            detail: "The inputs are real, but the weighting is the app's own recipe. Stale inputs are flagged in Debug, never down-weighted — they count at full weight and the flag says how old they are. Glucose is never an input."
        ),
        ScienceCheckEntry(
            rule: "Aggressiveness 1–5 sets the rate of adaptation (form floor, step sizes, load caps). It never overrides physiology.",
            verdict: .heuristic,
            source: "Cadence coaching model (app rule)",
            detail: "A faster rate of change is not a licence to ignore fatigue. Post-race recovery and beginner gates still apply at every setting."
        ),
        ScienceCheckEntry(
            rule: "Critical power and W′ (the anaerobic battery): W′ is the work you can do above critical power before fading; it recharges when you drop below it.",
            verdict: .established,
            source: "Monod / Scherrer critical-power model",
            detail: "Think of W′ as a battery: short hard efforts drain it, easy riding recharges it. The model is fitted from the power curve, never guessed."
        ),
        ScienceCheckEntry(
            rule: "Cardiac drift: heart rate rises at a fixed power over a long ride as the body heats up and dehydrates; a rising HR at steady power is normal drift, not lost fitness.",
            verdict: .established,
            source: "Coyle / cardiovascular drift literature",
            detail: "Judge drift only on steady rides with a power file. A single hot ride is not a trend — do not tell the user their heart rate is getting worse on thin data."
        ),
        ScienceCheckEntry(
            rule: "Concurrent training: strength and endurance in the same week interfere with each other if stacked badly; separate hard leg work from key rides by a day where possible.",
            verdict: .established,
            source: "Wilson et al. (concurrent training interference)",
            detail: "The interference is real but manageable: hard legs the day before a quality ride costs the ride. The key session is protected and the supporting session flexes first."
        ),
        ScienceCheckEntry(
            rule: "Sleep stages (deep / REM / core) and HRV describe recovery; a single bad night is noise, a trend is signal.",
            verdict: .practice,
            source: "Sleep and HRV monitoring practice",
            detail: "Restorative share (deep + REM) and night-to-night consistency matter more than one night's total. Naps do not count toward night totals."
        ),
        ScienceCheckEntry(
            rule: "Progression resets to beginner after a >3-month gap: long breaks lose the adaptation, so the plan restarts gently rather than resuming where it left off.",
            verdict: .practice,
            source: "Detraining / retraining practice",
            detail: "Fitness fades in weeks, not days. After months away the honest starting point is the entry level, with fast re-progression — not the old numbers."
        ),
        ScienceCheckEntry(
            rule: "Weekly load budget: max(160, hours/week × 55) × push multiplier (push 1–5: 0.8 / 0.9 / 1.0 / 1.1 / 1.2). At 8 h and push 4: 8 × 55 → base 440 · × 1.1 = 484 load.",
            verdict: .flagged,
            source: "Cadence coaching model (app rule)",
            detail: "The model's own calibration — 55 load per training hour and the push multipliers have no published source. Flagged, and the live string is shown in Debug."
        ),
        ScienceCheckEntry(
            rule: "Stacking scores: hard ride yesterday scores 30 when today also plans hard, 65 when it doesn't; hard legs yesterday 35 / 70; two hard days banked 20.",
            verdict: .flagged,
            source: "Cadence coaching model (app rule)",
            detail: "A guard against back-to-back hard days, not measured physiology. The scores are the app's own numbers, visible in Debug."
        ),
        ScienceCheckEntry(
            rule: "Quality-factor table: the share of the week's cycling pool spent on quality work, push 1–5: 0.14 / 0.16 / 0.18 / 0.20 / 0.22.",
            verdict: .flagged,
            source: "Cadence coaching model (app rule)",
            detail: "The model's own week-shape recipe. Flagged — no published source for the exact shares."
        ),
        ScienceCheckEntry(
            rule: "Readiness band edges: 75+ Go, 50–74 Keep, 25–49 Ease, under 25 Rest.",
            verdict: .heuristic,
            source: "Cadence coaching model (app rule)",
            detail: "Band edges are the app's own cut points, chosen so the daily call is stable day to day. The bands are a heuristic, not a clinical threshold."
        ),
        ScienceCheckEntry(
            rule: "Capability levels L1–L5 from best mean-max power over a 42-day window, ratio bands ≥1.05 / ≥1.00 / ≥0.95 / ≥0.88.",
            verdict: .practice,
            source: "TrainerRoad-style progression levels, adapted",
            detail: "Levels are the mid-term memory of the weekly re-plan, per zone. They decay after 14+ days without a session in the zone, and are never shown as a rank against other riders."
        ),
        ScienceCheckEntry(
            rule: "Session sub-budgets and the cost divisor: a session's share of the weekly budget follows its planned-load share, and strength load = cost ÷ 82.7 (cost = sets × reps × weight, per-side doubled).",
            verdict: .flagged,
            source: "Cadence coaching model (app rule)",
            detail: "Single-anchor calibration: the Dec 2 legs session cost 3,721 kg and its RPE×duration estimate was ~45 load, so 3721 ÷ 45 ≈ 82.7. One anchor only — flagged, and tunable in Debug → Model tuning."
        ),
        ScienceCheckEntry(
            rule: "Reps vs target is the primary progression signal for strength (Helms / Zourdos RIR work); RPE is secondary. Topped at RPE ≤ 7 steps up, topped at RPE 8 holds the load and adds a rep, missed steps down.",
            verdict: .established,
            source: "Helms; Zourdos (repetitions in reserve)",
            detail: "What you actually lifted decides first; how hard it felt decides second. A set you didn't finish is flagged and repeated, never progressed."
        ),
        ScienceCheckEntry(
            rule: "Chain graduation: a variation is prescribed only at or below the demonstrated rung, and you graduate only when the rung is OWNED — topped at the top of the range with a low RPE, twice in a row for strength, or two RPEs ≤ 5 in the same rung for cycling.",
            verdict: .practice,
            source: "Cadence coaching model (app rule)",
            detail: "An injury-prevention guardrail: the plan never prescribes a harder variation than you have shown you can do. A logged harder variation IS the demonstrated level."
        ),
        ScienceCheckEntry(
            rule: "How insulin dosing works (general education only): rapid-acting insulin starts in ~15 minutes, peaks in 1–2 hours and lasts 3–5 hours; long-acting insulin provides background cover. Dosing is the user's own decision, with their care team.",
            verdict: .established,
            source: "General diabetes education",
            detail: "This is background knowledge, not advice. The app never suggests a dose, a dose change or a basal change, and never presents itself as the care team."
        ),
    ]

    // MARK: Glossary / how-to topics (Learn)

    public static let topics: [LearnTopic] = [
        LearnTopic(
            title: "Why cycling training zones exist",
            body: "Zones turn one number — your FTP — into targets for every ride. Z1 is recovery, Z2 builds the aerobic engine, tempo and sweet spot raise the sustainable ceiling, threshold lifts FTP itself, and VO2max work raises the top end. Each zone is a different training signal, not just a harder version of the last one."
        ),
        LearnTopic(
            title: "Training types and how they work",
            body: "Endurance (Z2) is the long, conversational base. Tempo is comfortably hard. Sweet spot is the efficient middle — most of the threshold benefit at a lower recovery cost. Threshold is the hardest sustainable pace. VO2max intervals are short, very hard, with full recoveries. Recovery rides are genuinely easy, or they are not recovery."
        ),
        LearnTopic(
            title: "Sets, reps and reps in reserve",
            body: "A set is one block of reps. Reps in reserve (RIR) is how many more good reps you could have done — 1–2 RIR means stop with one or two left. Training to failure costs far more recovery than it buys, especially next to hard riding. Rest 90 seconds to 2 minutes between sets."
        ),
        LearnTopic(
            title: "Progressive overload",
            body: "To get stronger, something must rise gradually: weight, reps or sets. The app steps one owned rack weight at a time, then reps, then a set. If every set hits the top of the rep range with reps in reserve, the next weight up is suggested — snapped to weights you actually own."
        ),
        LearnTopic(
            title: "Stacking workouts",
            body: "Hard sessions cost recovery that the next session pays for. A hard leg day before a quality ride costs the ride; a hard ride before a leg day costs the lift. The plan protects the key session and lets the supporting session flex or move first."
        ),
        LearnTopic(
            title: "Diabetes and working out",
            body: "Exercise changes glucose in both directions: steady riding often drops it, hard efforts and racing can push it up first. The app's job is to make the pattern visible — what happened during each workout and how fueling lined up — so you can make your own decisions. It never suggests a dose."
        ),
        LearnTopic(
            title: "Sleep and HRV",
            body: "Sleep duration, stages and consistency plus resting heart rate and HRV describe recovery. A single bad night is noise; a trend over a week is signal. Stale readings (sleep over 3 days old, HRV over 2 days old) count for less in readiness."
        ),
        LearnTopic(
            title: "Hydration",
            body: "Drink to thirst on most rides; on long or hot rides, plan fluid and electrolytes ahead. Thirst lags losses on a hard day, and a big deficit shows up as cardiac drift and a worse-feeling ride, not as lost fitness."
        ),
        LearnTopic(
            title: "Scaling meals",
            body: "Recipes and shopping lists scale to the number of people you cook for. Batch cooking means 2–3 big batches cooked once on prep day, then repeated or remixed through the week — not seven different dishes for seven days."
        ),
        LearnTopic(
            title: "Adaptation and race priority",
            body: "A races are peaks: the whole plan builds to them with a full taper. B races are important but not the peak: a short taper and a rehearsal for fuel, pacing and gear. C races are fun or training: no taper, no peak, no plan change — the effort just feeds the next day's decision."
        ),
    ]
    // MARK: - Articles (moved from the deleted duplicate LearnArticles.swift)

    public static let groups: [String] = [
        "Zones & training types",
        "Strength science",
        "Nutrition & fueling",
        "Diabetes & exercise",
        "Sleep, HRV & recovery",
        "Adaptation & racing",
    ]

    public static let articles: [LearnArticle] = [
        LearnArticle(
            id: "zones",
            title: "Why cycling training zones exist",
            summary: "Zones turn one number — your FTP — into training targets.",
            body: [
                "Zones exist so a workout can say what it is for. Riding at the right intensity, on the right day, is what makes training add up instead of just making you tired.",
                "Zone 1 (recovery): easy spinning that helps you recover without adding fatigue.",
                "Zone 2 (endurance): the long, steady work that builds your aerobic engine. Most of your riding lives here.",
                "Tempo: comfortably hard — you can talk in short sentences.",
                "Sweet spot: hard but sustainable, just below threshold. A lot of fitness per minute, with less fatigue than full threshold work.",
                "Threshold: the hardest pace you can hold for about an hour. This is where FTP lives.",
                "VO2max: very hard, short efforts that raise your ceiling.",
                "Your zones come from your tested FTP and recalculate automatically when you log a new test. A test less than 2 months old counts as current.",
            ],
            group: "Zones & training types"
        ),
        LearnArticle(
            id: "training-types",
            title: "Training types and how they work",
            summary: "Endurance, tempo, sweet spot, threshold, VO2max, recovery, and the long ride.",
            body: [
                "Endurance / Zone 2: long and steady. Builds the engine and teaches your body to burn fat for fuel.",
                "Tempo: a step up — sustainable, moderately hard, good for muscular endurance.",
                "Sweet spot: the efficient middle. Big training effect, manageable fatigue.",
                "Threshold: sustained hard efforts at or near FTP. Builds the power you can hold.",
                "VO2max: short, very hard intervals with full recoveries. Raises your maximum aerobic power.",
                "Recovery rides: genuinely easy. They only work if they are actually easy.",
                "The long ride: the weekly durability builder. It is where pacing and fueling get practised.",
                "Strength training supports riding: it builds the durability and power that long rides demand, and it protects against injury.",
            ],
            group: "Zones & training types"
        ),
        LearnArticle(
            id: "cardiac-drift",
            title: "Cardiac drift",
            summary: "Why heart rate climbs at the same power on a long ride.",
            body: [
                "Cardiac drift is the slow rise in heart rate when power stays the same, usually on rides over an hour.",
                "It happens as you get warmer, lose fluid, and blood volume shifts. It is normal — it does not mean you are suddenly unfit.",
                "The useful version is aerobic decoupling: comparing power and heart rate in the first and second half of a steady ride. A big split means durability is the limiter, and long steady riding is the fix.",
                "Drift is only measured where a power file exists — a ride without one cannot show it.",
            ],
            group: "Zones & training types"
        ),
        LearnArticle(
            id: "strength-science",
            title: "Strength science in plain language",
            summary: "Sets, reps, reps in reserve, progressive overload, and rest.",
            body: [
                "Sets and reps: a set is one run through an exercise; reps are how many times you do it in that set. Two sets of 8–10 means two runs of 8 to 10 reps.",
                "Reps in reserve (RIR): how many more reps you could have done. Training at 1–2 RIR means stopping with one or two good reps left. You never train to failure in this app, at any setting.",
                "Progressive overload: to get stronger, the work has to get a little harder over time — a heavier weight, one more rep, or one more set.",
                "The ladder: when every set hits the top of the rep range with reps in reserve, step up one owned weight. Missed reps or very hard sets step down instead.",
                "Rest between sets: about 90 seconds to 2 minutes for main lifts. Shorter rests make the session harder, not better.",
                "A gap of more than 3 months resets progression to beginner — old sessions must not make the app assume current strength.",
            ],
            group: "Strength science"
        ),
        LearnArticle(
            id: "strength-ladder",
            title: "The strength regression / progression ladder",
            summary: "What happens when a session is too easy, just right, or too hard.",
            body: [
                "All sets at the top of the rep range with reps in reserve: up one rack step, then reps, then a set.",
                "Topped at RPE 8: hold the load, add one rep.",
                "Missed reps or sets, or RPE 9–10: step down.",
                "Recovery week, or two straight very hard sessions: a light deload week.",
                "Weights always snap to weights you own. At the heaviest weight you own, progress with reps or tempo instead.",
            ],
            group: "Strength science"
        ),
        LearnArticle(
            id: "concurrent",
            title: "Concurrent training: strength + endurance together",
            summary: "How lifting and riding share one body without fighting each other.",
            body: [
                "Strength and endurance share one fatigue budget. A hard leg day the day before a quality ride makes the ride worse — so the plan protects the key session and flexes the supporting one.",
                "Sequencing matters more than total volume: hard leg work never lands the day before a key ride, and the key session is protected.",
                "Strength counts in the load model, just like riding. A brutal legs session is real load, and the next ride knows about it.",
            ],
            group: "Strength science"
        ),
        LearnArticle(
            id: "nutrition",
            title: "Nutrition: protein, carbs, and fueling",
            summary: "What the targets are for, and how carbs scale with the day.",
            body: [
                "Protein: about 1.6–2.0 g per kg of body weight per day supports training and recovery. Spread it across the day rather than loading it all at dinner.",
                "Carbs scale with the training day: quality and long-ride days are carb-rich; rest days are normal, not low.",
                "On the bike: about 50–60 g of carbs per hour on rides over 90 minutes, building toward 75–90 g per hour on long rides.",
                "After a hard or long ride: protein plus carbs within about 60 minutes.",
                "Calories in the app are an estimate only, and are labelled as such.",
            ],
            group: "Nutrition & fueling"
        ),
        LearnArticle(
            id: "hydration",
            title: "Hydration",
            summary: "Drink to the ride, not to a fixed number.",
            body: [
                "Sweat rate varies hugely between people and conditions. The useful habit is drinking regularly on the bike and replacing what long rides take out.",
                "On long or hot rides, electrolytes matter as much as water.",
                "Thirst is a lagging signal on hard efforts — plan drinks into the ride rather than waiting to feel thirsty.",
            ],
            group: "Nutrition & fueling"
        ),
        LearnArticle(
            id: "scaling-meals",
            title: "Scaling meals and batch cooking",
            summary: "Two themes a week, cooked in batches, scaled to your household.",
            body: [
                "The week is built from 2–3 big batches cooked once on prep day, then repeated, leftover, or remixed across the week — not seven different dishes.",
                "One protein per week by default, two dishes max from that one batch. Two proteins only if there is no common theme or protein across your favourites.",
                "\"Cooking for N\" scales recipes and the shopping list.",
                "Recipes should meet macros approximately — get them close, not exact at the cost of usability.",
            ],
            group: "Nutrition & fueling"
        ),
        LearnArticle(
            id: "diabetes-exercise",
            title: "Diabetes and working out",
            summary: "General educational information only — never personal dosing advice.",
            body: [
                "This article is general education. It does not suggest insulin doses, dose changes, or basal changes. Insulin dosing is your decision, and the app never presents itself as your care team.",
                "Exercise generally lowers glucose during and after activity, and the effect can last for hours. Long rides carry a delayed-low risk after you finish.",
                "Useful patterns to watch: how fast glucose typically drops on long rides, how long into a ride the drop starts, and what fueling timing lines up with steadier readings.",
                "The app shows workout time-aligned glucose from real CGM readings only, and flags hourly data as coarse — hourly rollups are never presented as 5-minute readings.",
                "If you are unsure about exercise and your diabetes, talk to your clinician.",
            ],
            group: "Diabetes & exercise"
        ),
        LearnArticle(
            id: "insulin-action",
            title: "How insulin dosing works (general education)",
            summary: "General educational information only — never personal dosing advice.",
            body: [
                "This article explains concepts only. It does not tell you what dose to take, and nothing in the app ever computes a dose for you.",
                "Rapid-acting insulin starts working in roughly 15–30 minutes, peaks in about 1–2 hours, and lasts roughly 3–5 hours. Long-acting insulin works slowly across the day. Exact times vary by product and person.",
                "An insulin-to-carb ratio (for example, 1 unit per 8 g of carbs) is a personal setting you manage with your care team. The app stores it as data only.",
                "The app records the insulin you say you took, alongside your own carb estimate and the app's carb estimate, so you can look back at what happened — retrospectively, never as a recommendation.",
            ],
            group: "Diabetes & exercise"
        ),
        LearnArticle(
            id: "sleep-hrv",
            title: "Sleep & HRV",
            summary: "What sleep stages and heart-rate variability actually tell you.",
            body: [
                "Sleep duration is the headline. Stages — deep, REM, core — add detail about how restorative the night was.",
                "Restorative share is deep + REM as a share of the night. Consistency — similar bed and wake times — matters as much as total hours.",
                "HRV (heart-rate variability) reflects how recovered your nervous system is. It moves day to day; trends matter more than any single morning.",
                "Resting heart rate trends the same way: a slow drift up across a hard block is a fatigue signal, not a verdict on one morning.",
                "Stale inputs are flagged in Debug, never down-weighted: sleep more than 3 days old and HRV more than 2 days old count at full weight, with the flag saying how old they are.",
            ],
            group: "Sleep, HRV & recovery"
        ),
        LearnArticle(
            id: "stacking",
            title: "Stacking workouts",
            summary: "Two hard days in a row, and what to do about them.",
            body: [
                "Hard days stack: yesterday's hard ride is today's fatigue. The daily pass reads the last 48–72 hours before deciding today's session.",
                "A hard day followed by a planned hard day usually means the second one eases — the plan moves, and says why in one line.",
                "Easy days only work if they are actually easy. A second hard day disguised as an easy spin is how fatigue piles up.",
            ],
            group: "Sleep, HRV & recovery"
        ),
        LearnArticle(
            id: "adaptation",
            title: "Adaptation: how the plan changes",
            summary: "Easier, harder, or keep — decided from numbers, never vibes.",
            body: [
                "The daily decision reads readiness, form, fatigue, ACWR, sleep, HRV, and the last 48–72 hours of what actually happened — then eases, hardens, or keeps today's session.",
                "The weekly re-plan reads per-zone capability levels, last week's shape, volume, and quality placement.",
                "The long-term trajectory runs base → build → peak, with specificity ramping as a race nears.",
                "Aggressiveness (1–5) sets the RATE of adaptation at every timescale. It never overrides physiology — post-race recovery and beginner gates still apply.",
                "Every adaptation carries a one-line numeric why, and an undo.",
            ],
            group: "Adaptation & racing"
        ),
        LearnArticle(
            id: "progression-ladders",
            title: "Progression ladders",
            summary: "Why the plan only prescribes variations you have already shown you can do.",
            body: [
                "Every exercise and every cycling workout sits on a ladder of rungs — easier variations at the bottom, harder ones at the top. The plan prescribes only at or below the rung you have demonstrated.",
                "You start a ladder at the rung your experience sets: new to it, you start at the bottom; experienced, in the middle; very experienced, near the top. Your own logged history always overrides the starting point.",
                "You graduate a rung only when you OWN it: for strength, topping the rep range with a low RPE, twice in a row; for cycling, two RPEs of 5 or under in the same rung. One good day is a demonstration, not ownership.",
                "A harder variation you actually logged IS your demonstrated level — the plan remembers it, even if it never prescribed it.",
                "Negative pull-ups, negative dips and Nordic curl eccentrics are capped at 2 sets of 3 until the strict version is owned — small doses, by design.",
            ],
            group: "Strength & progression"
        ),
        LearnArticle(
            id: "rpe-model",
            title: "The RPE model: one engine, two signals",
            summary: "How effort and fatigue together decide the next step.",
            body: [
                "The RPE model is the single engine for cycling and strength. It reads the last two RPEs in the same rung: very easy (2 or under) once moves you up; two easy ones (5 or under) move you up; 9 or 10 once moves you down.",
                "A completed ride with no RPE logged never moves you up — it holds, and the app asks for the RPE. Missing effort is not evidence of easy effort.",
                "The plan-adaptation layer reads TWO inputs side by side: the RPE signal (how the last sessions felt) and the load/fatigue signal (form vs floor, ACWR, readiness, stacking). Either one can ease the plan; when both agree, it says so.",
                "Two straight 8s mean the next quality session gets easier. Three straight 8s, or an 8 at the bottom of a ladder, mean a rest day is suggested.",
                "Up-moves are always form-gated: form at or above the floor and ACWR at or below 1.3. Down-moves are never blocked.",
            ],
            group: "Strength & progression"
        ),
        LearnArticle(
            id: "chain-matching",
            title: "Chain matching: reading a ride from its power",
            summary: "How the app knows what workout a ride actually was.",
            body: [
                "A ride is matched to a workout ladder from its power structure — sustained blocks, time in zone, interval length and count — never from its title or its planned date.",
                "The match is always the closest rung at or below the effort you demonstrated, never above it.",
                "A ride with no sustained blocks — a free ride, a mountain-bike ride, spiky power, lots of coasting — is unstructured: it counts for load and fatigue, never as a miss for a planned workout it replaced.",
                "Missed quality work stays owed: the next quality ride adapts to cover it, in the same week's slot or by a slight extension if form and budget allow — never by stacking two hard days.",
            ],
            group: "Strength & progression"
        ),
        LearnArticle(
            id: "race-priority",
            title: "Race priority: A, B, and C races",
            summary: "What each priority means for the plan.",
            body: [
                "A race = peak. The whole plan is built around it, with a full taper week before and peak form on the day.",
                "B race = important but not the peak. A short taper, a couple of easy days before, reduced volume that week, no full peak. Also a rehearsal for fuel, pacing, and gear.",
                "C race = fun / training race. No taper, no peak, no plan change at all — it slots in as a training day, and the coach uses the effort to adjust the next day.",
                "A staged race (stages on different days) lets you set stage dates. As a C race it must not affect the training plan.",
            ],
            group: "Adaptation & racing"
        ),
    ]

}
