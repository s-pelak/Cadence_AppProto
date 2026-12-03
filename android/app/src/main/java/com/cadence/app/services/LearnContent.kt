package com.cadence.app.services

/**
 * LearnContent — hand-port of Swift `Cadence/Services/LearnContent.swift`.
 *
 * Explanations live in TWO places only: the Coach tab and Learn.
 * Every other screen shows labels, numbers and one-line takeaways.
 * Learn is the glossary + how-to manual: why it is done, how, what
 * terms mean.
 *
 * Insulin content is general educational info only — never personal
 * dosing advice. Carb estimates help the user make their own decision;
 * the app never suggests a dose or a basal change.
 */
object LearnContent {

    data class LearnArticle(val title: String, val body: String)

    val articles: List<LearnArticle> = listOf(
        LearnArticle(
            "Why cycling training zones exist",
            "Zones turn a single number — your FTP — into training targets. " +
                "Each zone stresses a different system: recovery rides clear fatigue, " +
                "endurance rides build the aerobic base, tempo and sweet spot build " +
                "sustainable power, threshold raises the ceiling, and VO2max work " +
                "raises the top end. The zones in this app scale from your tested FTP " +
                "and overlap on purpose: sweet spot sits inside tempo and threshold, " +
                "because that is where the bands actually fall."
        ),
        LearnArticle(
            "Training types and how they work",
            "Endurance rides are long and easy and build the engine. Quality sessions " +
                "— tempo, sweet spot, threshold, VO2max — are shorter and harder and " +
                "raise what the engine can do. Strength sessions build the muscle " +
                "that holds position on the bike and keeps you healthy. Recovery days " +
                "are training too: adaptation happens between sessions, not during them."
        ),
        LearnArticle(
            "Sets, reps and reps in reserve",
            "A set is one run of an exercise; reps are how many times you do it. " +
                "Reps in reserve (RIR) is how many more reps you could have done before " +
                "failing. This app coaches 1-2 reps in reserve, always — never to failure. " +
                "Weeks 1-2 use 2 sets of 8-10 reps at 2-3 RIR; weeks 3-6 use 3 sets of 8-10; " +
                "week 7 onwards the main lifts move to 3-4 sets of 6-8, heavier, still 1-2 RIR."
        ),
        LearnArticle(
            "Progressive overload",
            "To get stronger you have to ask for a little more over time. The app " +
                "does it one small step at a time: finish every set at the top of the " +
                "rep range with an RPE of 7 or less and the weight goes up one rack step. " +
                "Finish at RPE 8 and the weight holds while reps go up by one. Miss reps " +
                "or hit RPE 9-10 and the weight steps down. Suggested weights always snap " +
                "to weights you actually own."
        ),
        LearnArticle(
            "Stacking workouts",
            "Hard days stack. A hard ride the day after a hard ride, or a hard ride " +
                "the day after hard legs, costs more than either day alone. The model " +
                "scores that stacking and eases today when yesterday was already hard. " +
                "That is why the plan protects the day after a quality session and why " +
                "two hard days in a row are capped."
        ),
        LearnArticle(
            "Diabetes and working out",
            "Exercise changes how the body uses glucose, and the effect lasts hours " +
                "after the session. This app shows glucose during workouts and after " +
                "meals so you can see the pattern for yourself — carbs logged against " +
                "insulin logged, and what happened next. That is retrospective analysis " +
                "for your own decisions. The app never suggests a dose or a basal change, " +
                "and glucose is never an input to readiness or any training decision."
        ),
        LearnArticle(
            "Sleep and HRV",
            "Sleep is the biggest single recovery input the app can measure: 7-9 hours " +
                "scores best, short or very long sleep scores lower. HRV is compared " +
                "against your own baseline, not a population number — a dip against your " +
                "usual range matters more than the absolute value. Both lose weight when " +
                "they go stale: sleep older than 3 days and HRV older than 2 days keep " +
                "only a quarter of their weight."
        ),
        LearnArticle(
            "Hydration",
            "Most training days need water before, during and after the session, " +
                "and more on hot or long days. Thirst is a late signal on the bike. " +
                "A bottle an hour on endurance rides is a reasonable starting point; " +
                "adjust it by how much you actually sweat."
        ),
        LearnArticle(
            "Scaling meals",
            "Recipes scale: servings and quantities adjust together, and the shopping " +
                "list is built from the scaled recipes. Meal targets move with the day — " +
                "harder training days get more carbs, rest days get fewer — and protein " +
                "stays steady. Two themes per week keep the plan varied instead of one " +
                "theme for every meal."
        ),
        LearnArticle(
            "Adaptation and race priority",
            "Races are ranked A, B or C. An A race is the peak: the plan tapers into " +
                "it and the week after is recovery. A B race gets a short taper only. " +
                "A C race changes nothing — it is a fun or training race. The phase " +
                "trajectory (base, build, peak) follows how far away the A race is, " +
                "in 4-week mesocycles of 3 load weeks and 1 recovery week."
        ),
        LearnArticle(
            "What is CTL, ATL and TSB?",
            "CTL is fitness: a 42-day exponentially weighted average of daily load. " +
                "ATL is fatigue: the same thing over 7 days. TSB is form: CTL minus ATL, " +
                "in TSS points. Positive form means you are fresh; deep negative form " +
                "means you are carrying a lot of fatigue. The model eases quality work " +
                "that would push form below the floor set by your push level."
        ),
        LearnArticle(
            "What is ACWR?",
            "The acute:chronic workload ratio compares the last 7 days of load " +
                "against the last 28 days. The sweet spot is 0.8-1.3. Above 1.3 the " +
                "model eases; below 0.8 with high readiness it may push. It needs " +
                "28 days of history before it means anything — the app says so " +
                "instead of computing it on thin data."
        ),
        LearnArticle(
            "The science check",
            "Every number in the model carries a verdict: Established (peer-reviewed " +
                "and widely replicated, like the Banister PMC and the Gabbett ACWR sweet " +
                "spot), Practice (standard coaching practice), Heuristic (the app's own " +
                "stated rule of thumb), or Flagged (questionable — shown prominently in " +
                "Debug so it is never silently trusted). Flagged right now: the weekly " +
                "budget (55 load per hour, 160 floor, push multipliers), the stacking " +
                "scores, the quality-factor table, and the session sub-budget / cost " +
                "divisor (82.7, a single-anchor calibration from one real session). " +
                "The readiness band edges are a heuristic; capability L1–L5 and chain " +
                "graduation are practice; reps-vs-target progression is established " +
                "(Helms / Zourdos RPE-RIR autoregulation)."
        ),
        LearnArticle(
            "The RPE derivative model",
            "Progression runs on one engine: the RPE sequence logged at the rung you " +
                "are riding, read as level (latest RPE), slope (latest minus previous) " +
                "and inflection (change in slope). RPE 2 or under once moves you up a " +
                "rung; two rides at 5 or under does the same — progress happens at RPE 5, " +
                "not when it feels easy. A 7 falling to a 5 holds the rung and adds 2% " +
                "FTP; a 7 falling to 4 or under moves you up a rung. Bouncing between 6 " +
                "and 7 holds. A 5 rising to a 7 holds the rung and drops 2% FTP; a 5 " +
                "rising to 8 or more drops a rung. Two 8s hold; three straight 8s drop " +
                "4% FTP, or drop a rung at the zone floor. RPE 9 or over drops a rung " +
                "at once. The first easy ride after a drop (RPE 3 or under) keeps the " +
                "rung and raises %FTP instead of bouncing straight back up. Every rung " +
                "change resets %FTP to the new rung's default. A %FTP move past a band " +
                "bound converts to a rung move instead. Upward moves need form at or " +
                "above the push floor and ACWR at or under 1.3; decreases are never " +
                "blocked. A ride completed on target with no RPE logged is a " +
                "demonstration and a hold — completion proves capability, not ease — " +
                "and only an RPE can move a rung up. Strength works the same shape: " +
                "reps-vs-target first, RPE second, and a rung graduates only on the " +
                "second straight owned session."
        ),
        LearnArticle(
            "Progression ladders",
            "Strength and cycling are both built as ladders. The app prescribes only " +
                "at or below the level you have demonstrated in logged work — that is " +
                "the injury guardrail. With no history in a chain, your experience " +
                "seeds the entry rung (new at the bottom, experienced in the middle, " +
                "elite one below the top), and the first logged sessions replace the " +
                "seed with evidence. A logged harder variation IS your demonstrated " +
                "level. Small-dose eccentrics — negative pull-ups, negative dips, " +
                "Nordic curl eccentrics — stay capped at 2 sets of 3 reps until the " +
                "strict version is owned (3 strict reps, 3 sets, all completed). " +
                "Cycling chains are per zone: sweet spot starts at 2×8 at 90% FTP " +
                "(band 88–94%), threshold at 2×6 at 100%, VO2max at short 30/30s " +
                "at 118% (band 106–120%), tempo at 2×10 at 80%, endurance by duration."
        ),
        LearnArticle(
            "How the app reads your rides",
            "Chain matching reads what you actually rode from the power stream of " +
                "your stored .fit file — sustained blocks of power in a zone's band — " +
                "never the ride's title and never what was planned that day. A ride " +
                "with no clear structure (a mountain-bike ride, a free ride: spiky " +
                "power, lots of coasting, no sustained blocks) is unstructured: it " +
                "counts for load and fatigue only, feeds no chain, and never counts " +
                "as a miss for a planned workout it replaced — the quality work it " +
                "replaced stays owed and moves to the next quality slot. A ride's " +
                "power, heart rate and cadence come only from its stored .fit file, " +
                "never from Health Connect or intervals.icu aggregates."
        ),
        LearnArticle(
            "Session sub-budgets and the cost divisor",
            "Each strength session gets a sub-budget: the weekly budget split by " +
                "the session's share of the week's planned load. A session's load " +
                "comes from its exercises: cost = sets × reps × weight (doubled " +
                "when the work is per side), and load = cost ÷ 82.7. The 82.7 is a " +
                "single-anchor calibration — one real legs session cost 3,721 kg " +
                "and its RPE×duration estimate was 45 load, so 3721 ÷ 45 ≈ 82.7. " +
                "It is tunable in Debug → Model tuning and flagged in the science " +
                "check, because one anchor is not a validated constant. Sessions " +
                "with no logged sets keep the RPE×duration estimate."
        )
    )

    /** Science-check entries: each model term with its verdict and equation. Backed by [com.cadence.app.engine.ScienceVerdicts]. */
    fun scienceCheckTerms(): List<Triple<String, String, String>> {
        val all = com.cadence.app.engine.ScienceVerdicts.shortTerm +
            com.cadence.app.engine.ScienceVerdicts.mediumTerm +
            com.cadence.app.engine.ScienceVerdicts.longTerm
        return all.map { Triple(it.term, it.equation, it.verdict.label) }
    }
}
