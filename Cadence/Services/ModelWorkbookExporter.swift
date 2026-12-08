import Foundation

// MARK: - ModelWorkbookExporter
//
// The model spreadsheet export (mirrors the web app's
// `exportModelWorkbook`): an in-app .xlsx download with the sheets
// Constants, Daily load & PMC, Readiness, Weekly model, Goals &
// events, and Adaptation models. Constants carries every weight plus
// its shipped default; the other sheets use LIVE Excel formulas
// referencing Constants, so changing a tuned value re-derives the
// workbook in the spreadsheet itself.
//
// Minimal writer, on purpose: the .xlsx format is a ZIP of XML files,
// and this writes stored (uncompressed) ZIP entries with a hand-rolled
// CRC32 — no dependency, no server. Verified by unzipping the output
// and checking the XML and sheet names (see the export test notes in
// the README; the workbook opens in Excel, Numbers, and Sheets).
//
// All values come from the caller's live model state. No personal data
// is baked in: goals/events are the user's own settings, which is the
// point of the export — the file is generated on their device, for
// them, and never leaves it unless they share it.

public enum ModelWorkbookExporter {

    // MARK: Input

    public struct Input {
        public var tuning: ModelTuning
        public var readiness: ReadinessResult?
        public var pmc: [FormCalculator.DailyForm]
        public var capabilityLevels: [(zone: String, level: Int?)]
        public var weeklyBudget: Double
        public var weekShape: AdaptationEngine.WeekShape?
        public var goals: GoalsInput
        public var events: [RaceEvent]
        public var formFloor: Double
        public var acwr: Double?

        public init(
            tuning: ModelTuning,
            readiness: ReadinessResult? = nil,
            pmc: [FormCalculator.DailyForm] = [],
            capabilityLevels: [(zone: String, level: Int?)] = [],
            weeklyBudget: Double = 0,
            weekShape: AdaptationEngine.WeekShape? = nil,
            goals: GoalsInput = GoalsInput(),
            events: [RaceEvent] = [],
            formFloor: Double = -25,
            acwr: Double? = nil
        ) {
            self.tuning = tuning
            self.readiness = readiness
            self.pmc = pmc
            self.capabilityLevels = capabilityLevels
            self.weeklyBudget = weeklyBudget
            self.weekShape = weekShape
            self.goals = goals
            self.events = events
            self.formFloor = formFloor
            self.acwr = acwr
        }
    }

    public struct GoalsInput {
        public var ftpWatts: Int?
        public var bodyWeightKg: Double?
        public var sleepGoalHours: Double?
        public var weeklyHours: Double
        public var pushLevel: Int
        public var strengthDaysPerWeek: Int
        public var timeInRangeTarget: Double?

        public init(
            ftpWatts: Int? = nil,
            bodyWeightKg: Double? = nil,
            sleepGoalHours: Double? = nil,
            weeklyHours: Double = 8,
            pushLevel: Int = 4,
            strengthDaysPerWeek: Int = 2,
            timeInRangeTarget: Double? = nil
        ) {
            self.ftpWatts = ftpWatts
            self.bodyWeightKg = bodyWeightKg
            self.sleepGoalHours = sleepGoalHours
            self.weeklyHours = weeklyHours
            self.pushLevel = pushLevel
            self.strengthDaysPerWeek = strengthDaysPerWeek
            self.timeInRangeTarget = timeInRangeTarget
        }
    }

    // MARK: Export

    public static func export(_ input: Input) -> Data {
        let tuning = input.tuning

        // --- Constants sheet: every weight + shipped default, one row
        // per constant. Other sheets reference these cells by address,
        // so keep the row map and reuse it below.
        var constants: [[XlsxCell]] = [
            [.text("Constant"), .text("Shipped default"), .text("Effective value"), .text("Notes")],
        ]
        var rowFor: [String: Int] = [:]
        func addConstant(_ key: String, _ label: String, _ shipped: Double, _ effective: Double, _ note: String) {
            constants.append([.text(label), .number(shipped), .number(effective), .text(note)])
            rowFor[key] = constants.count // 1-based row of the row just added
        }
        for key in ["sleep", "sleepHist", "hrv", "rhr", "load", "recovery", "feel", "stacking"] {
            addConstant("weight.\(key)", "Readiness weight: \(key)", ModelTuning.defaultReadinessWeights[key] ?? 0, tuning.effectiveReadinessWeight(key), "Readiness factor weight")
        }
        addConstant("ctlTau", "Banister CTL tau (days)", ModelTuning.defaultCtlTauDays, tuning.effectiveCtlTauDays, "Chronic load time constant")
        addConstant("atlTau", "Banister ATL tau (days)", ModelTuning.defaultAtlTauDays, tuning.effectiveAtlTauDays, "Acute load time constant")
        addConstant("acwrTrigger", "ACWR trigger", ModelTuning.defaultAcwrTrigger, tuning.effectiveAcwrTrigger, "Above this, the load factor is penalised")
        addConstant("strengthCostDivisor", "Strength cost divisor", ModelTuning.defaultStrengthCostDivisor, tuning.effectiveStrengthCostDivisor, "Strength load = cost ÷ divisor; cost = sets × reps × weight, per-side doubled. Calibrated 3721 ÷ 45 ≈ 82.7 (single anchor, flagged)")
        for push in 1...5 {
            addConstant("floor.\(push)", "Form floor, push \(push)", ModelTuning.formFloor(push), tuning.effectiveFormFloor(push), "Lowest TSB the plan will push through")
        }
        for push in 1...5 {
            addConstant("pushMult.\(push)", "Push multiplier \(push)", ModelTuning.pushMultiplier(push), ModelTuning.pushMultiplier(push), "Weekly budget multiplier")
        }
        for push in 1...5 {
            addConstant("quality.\(push)", "Quality factor, push \(push)", ModelTuning.qualityFactor(push), ModelTuning.qualityFactor(push), "Share of the pool that is quality work")
        }
        addConstant("budgetBase", "Weekly budget base", 160, 160, "max(160, hours × 55)")
        addConstant("budgetPerHour", "Weekly budget per hour", 55, 55, "Load units per weekly hour")
        addConstant("muscle.legs", "Muscle split: legs", 0.50, 0.50, "Share of weekly muscle budget")
        addConstant("muscle.core", "Muscle split: core", 0.25, 0.25, "Share of weekly muscle budget")
        addConstant("muscle.arms", "Muscle split: arms/shoulders", 0.22, 0.22, "Share of weekly muscle budget")
        addConstant("muscle.back", "Muscle split: back/lats", 0.18, 0.18, "Share of weekly muscle budget")
        addConstant("muscle.chest", "Muscle split: chest", 0.12, 0.12, "Share of weekly muscle budget")

        func constRef(_ key: String) -> String {
            guard let row = rowFor[key] else { return "0" }
            return "Constants!$C$\(row)"
        }
        let kCTL = "1-EXP(-1/\(constRef("ctlTau")))"
        let kATL = "1-EXP(-1/\(constRef("atlTau")))"

        // --- Daily load & PMC: live recurrence formulas.
        var pmcRows: [[XlsxCell]] = [[.text("Date"), .text("Daily load"), .text("CTL"), .text("ATL"), .text("TSB")]]
        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withFullDate]
        for (index, point) in input.pmc.enumerated() {
            let row = index + 2 // 1-based Excel row
            let dateText = dateFormatter.string(from: point.date)
            if index == 0 {
                // Seed: CTL and ATL start at the first day's load.
                pmcRows.append([.text(dateText), .number(point.dailyLoad), .formula("B\(row)"), .formula("B\(row)"), .formula("C\(row)-D\(row)")])
            } else {
                let prev = row - 1
                pmcRows.append([
                    .text(dateText),
                    .number(point.dailyLoad),
                    .formula("C\(prev)+(\(kCTL))*(B\(row)-C\(prev))"),
                    .formula("D\(prev)+(\(kATL))*(B\(row)-D\(prev))"),
                    .formula("C\(row)-D\(row)"),
                ])
            }
        }
        if input.pmc.isEmpty {
            pmcRows.append([.text("No load data yet — sync rides first"), .number(0), .number(0), .number(0), .number(0)])
        }

        // --- Readiness: score × weight, composite as a live formula.
        // Only scored factors are listed: a missing factor drops out of
        // the composite entirely (the survivors re-weight), so listing
        // it with a 0 score would understate the composite.
        var readinessRows: [[XlsxCell]] = [[.text("Factor"), .text("Score"), .text("Weight"), .text("Score × weight")]]
        if let readiness = input.readiness {
            let scored = readiness.factors.filter { $0.contribution > 0 }
            for factor in scored {
                let row = readinessRows.count + 1
                // Per-factor score is contribution ÷ weight (the stored
                // contribution is score × weight).
                let factorScore = factor.weight > 0 ? factor.contribution / factor.weight : 0
                readinessRows.append([
                    .text(factor.name),
                    .number(factorScore),
                    .formula(constRef("weight.\(factor.key)")),
                    .formula("B\(row)*C\(row)"),
                ])
            }
            let first = 2
            let last = readinessRows.count
            readinessRows.append([.text("Composite"), .formula("SUM(D\(first):D\(last))/SUM(C\(first):C\(last))"), .text(""), .text("Band: \(readiness.band?.rawValue ?? "—")")])
            let unscored = readiness.factors.filter { $0.contribution == 0 }.map(\.name)
            if !unscored.isEmpty {
                readinessRows.append([.text("Not scored (missing data, dropped out): \(unscored.joined(separator: ", "))"), .text(""), .text(""), .text("")])
            }
        } else {
            readinessRows.append([.text("No readiness inputs yet"), .number(0), .number(0), .number(0)])
        }

        // --- Weekly model: budget and muscle splits as live formulas.
        let goals = input.goals
        let pushRow = rowFor["pushMult.\(goals.pushLevel)"] ?? 0
        let weeklyRows: [[XlsxCell]] = [
            [.text("Weekly model"), .text("Value"), .text("Formula")],
            [.text("Weekly hours"), .number(goals.weeklyHours), .text("")],
            [.text("Push level"), .number(Double(goals.pushLevel)), .text("")],
            [.text("Weekly load budget"), .formula("MAX(\(constRef("budgetBase")),B2*\(constRef("budgetPerHour")))*Constants!$C$\(pushRow)"), .text("max(160, hours × 55) × push multiplier")],
            [.text("Legs budget"), .formula("B4*\(constRef("muscle.legs"))"), .text("50% of weekly budget")],
            [.text("Core budget"), .formula("B4*\(constRef("muscle.core"))"), .text("25% of weekly budget")],
            [.text("Arms/shoulders budget"), .formula("B4*\(constRef("muscle.arms"))"), .text("22% of weekly budget")],
            [.text("Back/lats budget"), .formula("B4*\(constRef("muscle.back"))"), .text("18% of weekly budget")],
            [.text("Chest budget"), .formula("B4*\(constRef("muscle.chest"))"), .text("12% of weekly budget")],
            [.text("Pool minutes"), .number(Double(input.weekShape?.poolMinutes ?? 0)), .text("hours × 60 − 45 × strength days, floored at 45 × ride days")],
            [.text("Quality minutes"), .number(Double(input.weekShape?.qualityMinutes ?? 0)), .text("clamp(round5(pool × quality factor), 60, 105)")],
            [.text("Long ride minutes"), .number(Double(input.weekShape?.longMinutes ?? 0)), .text("clamp(round5(pool × 0.35), 90, 300)")],
        ]

        // --- Goals & events.
        var goalsRows: [[XlsxCell]] = [
            [.text("Goal / event"), .text("Target"), .text("Notes")],
            [.text("FTP (W)"), goals.ftpWatts.map { .number(Double($0)) } ?? .text("Not set"), .text("Tested FTP only")],
            [.text("Body weight (kg)"), goals.bodyWeightKg.map { .number($0) } ?? .text("Not set"), .text("")],
            [.text("Sleep goal (h)"), goals.sleepGoalHours.map { .number($0) } ?? .text("Not set"), .text("")],
            [.text("Weekly hours"), .number(goals.weeklyHours), .text("")],
            [.text("Push level"), .number(Double(goals.pushLevel)), .text("1–5")],
            [.text("Strength days / week"), .number(Double(goals.strengthDaysPerWeek)), .text("")],
            [.text("Time in range target (%)"), goals.timeInRangeTarget.map { .number($0) } ?? .text("Not set"), .text("Glucose only — never a readiness input")],
        ]
        for event in input.events {
            goalsRows.append([
                .text("Event: \(event.name)"),
                .text(dateFormatter.string(from: event.date)),
                .text("Priority \(event.priority.rawValue), \(event.isCompleted ? "completed" : "upcoming")"),
            ])
        }

        // --- Adaptation models: the three horizons with their equations
        // and the live values they currently produce.
        var modelRows: [[XlsxCell]] = [
            [.text("Model"), .text("Equation / rule"), .text("Live value")],
            [.text("Short-term: form (TSB)"), .text("TSB = CTL − ATL; CTL τ=\(tuning.effectiveCtlTauDays)d, ATL τ=\(tuning.effectiveAtlTauDays)d"), .text("Form floor \(Int(input.formFloor)) at push \(goals.pushLevel)")],
            [.text("Short-term: ACWR"), .text("avg daily load 7d ÷ avg 28d; sweet spot 0.8–1.3"), .text(input.acwr.map { String(format: "%.2f", $0) } ?? "No data")],
            [.text("Short-term: readiness"), .text("Weighted mean of present factors; bands Prime ≥95 / High ≥75 / Moderate ≥50 / Low ≥25 / Poor"), .text(input.readiness.map { "\($0.band?.rawValue ?? "—") — \($0.score.map(String.init) ?? "—")" } ?? "No data")],
            [.text("Medium-term: weekly budget"), .text("max(160, hours × 55) × push multiplier"), .number(input.weeklyBudget)],
            [.text("Medium-term: muscle budgets"), .text("legs 0.50 / core 0.25 / arms 0.22 / back 0.18 / chest 0.12"), .text("See Weekly model sheet")],
            [.text("Medium-term: capability"), .text("Best mean-max power ÷ (FTP × zone fraction); levels L1–L5 at ratios 0.88 / 0.95 / 1.00 / 1.05"), .text(input.capabilityLevels.map { "\($0.zone): \($0.level.map { "L\($0)" } ?? "—")" }.joined(separator: ", "))],
            [.text("Long-term: mesocycle"), .text("4-week blocks: 3 load + 1 recovery; A-race taper in [Monday, Monday+13d]; week after an A race is recovery"), .text("")],
            [.text("Long-term: strength progression"), .text("Top of rep range at RPE ≤ 7 → step up one rack increment; RPE 9–10 or missed reps → step down; never to failure"), .text("")],
        ]

        let sheets: [(name: String, rows: [[XlsxCell]])] = [
            ("Constants", constants),
            ("Daily load & PMC", pmcRows),
            ("Readiness", readinessRows),
            ("Weekly model", weeklyRows),
            ("Goals & events", goalsRows),
            ("Adaptation models", modelRows),
        ]
        return XlsxWriter.write(sheets: sheets)
    }
}

// MARK: - Minimal xlsx writer (stored ZIP entries + hand-rolled CRC32)

public enum XlsxCell {
    case text(String)
    case number(Double)
    case formula(String)
}

public enum XlsxWriter {

    public static func write(sheets: [(name: String, rows: [[XlsxCell]])]) -> Data {
        var files: [(path: String, data: Data)] = []

        files.append(("[Content_Types].xml", Data(contentTypes(sheets: sheets).utf8)))
        files.append(("_rels/.rels", Data(relsXML.utf8)))
        files.append(("xl/workbook.xml", Data(workbookXML(sheets: sheets).utf8)))
        files.append(("xl/_rels/workbook.xml.rels", Data(workbookRelsXML(sheetCount: sheets.count).utf8)))
        files.append(("xl/styles.xml", Data(stylesXML.utf8)))
        for (index, sheet) in sheets.enumerated() {
            files.append(("xl/worksheets/sheet\(index + 1).xml", Data(sheetXML(rows: sheet.rows).utf8)))
        }
        return zipStored(files: files)
    }

    private static func contentTypes(sheets: [(name: String, rows: [[XlsxCell]])]) -> String {
        var overrides = ""
        for index in sheets.indices {
            overrides += "<Override PartName=\"/xl/worksheets/sheet\(index + 1).xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>\(overrides)</Types>
        """
    }

    private static let relsXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>
        """

    private static func workbookXML(sheets: [(name: String, rows: [[XlsxCell]])]) -> String {
        var list = ""
        for (index, sheet) in sheets.enumerated() {
            list += "<sheet name=\"\(xmlEscape(sheet.name))\" sheetId=\"\(index + 1)\" r:id=\"rId\(index + 1)\"/>"
        }
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>\(list)</sheets></workbook>
        """
    }

    private static func workbookRelsXML(sheetCount: Int) -> String {
        var list = ""
        for index in 1...sheetCount {
            list += "<Relationship Id=\"rId\(index)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet\(index).xml\"/>"
        }
        list += "<Relationship Id=\"rId\(sheetCount + 1)\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles\" Target=\"styles.xml\"/>"
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\(list)</Relationships>
        """
    }

    private static let stylesXML = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts><font><sz val="11"/><name val="Calibri"/></font></fonts><fills><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/></cellXfs><cellStyles><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>
        """

    private static func sheetXML(rows: [[XlsxCell]]) -> String {
        var body = ""
        for (rowIndex, row) in rows.enumerated() {
            let r = rowIndex + 1
            body += "<row r=\"\(r)\">"
            for (colIndex, cell) in row.enumerated() {
                let ref = columnLetter(colIndex) + "\(r)"
                switch cell {
                case .text(let value):
                    body += "<c r=\"\(ref)\" t=\"inlineStr\"><is><t>\(xmlEscape(value))</t></is></c>"
                case .number(let value):
                    body += "<c r=\"\(ref)\"><v>\(formatNumber(value))</v></c>"
                case .formula(let formula):
                    body += "<c r=\"\(ref)\"><f>\(xmlEscape(formula))</f></c>"
                }
            }
            body += "</row>"
        }
        return """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>\(body)</sheetData></worksheet>
        """
    }

    private static func columnLetter(_ index: Int) -> String {
        var n = index
        var letters = ""
        repeat {
            letters = String(UnicodeScalar(65 + n % 26)!) + letters
            n = n / 26 - 1
        } while n >= 0
        return letters
    }

    private static func formatNumber(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(value))
        }
        return String(value)
    }

    private static func xmlEscape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    // MARK: Stored ZIP (method 0 — no compression, no dependency)

    private static func zipStored(files: [(path: String, data: Data)]) -> Data {
        var out = Data()
        var central: [(path: String, crc: UInt32, size: UInt32, offset: UInt32)] = []
        for file in files {
            let nameData = Data(file.path.utf8)
            let crc = crc32(file.data)
            let offset = UInt32(out.count)
            // Local file header.
            out.append(contentsOf: [0x50, 0x4B, 0x03, 0x04]) // PK\003\004
            out.appendUInt16(20) // version needed
            out.appendUInt16(0) // flags
            out.appendUInt16(0) // method: stored
            out.appendUInt16(0) // mod time
            out.appendUInt16(0) // mod date
            out.appendUInt32(crc)
            out.appendUInt32(UInt32(file.data.count))
            out.appendUInt32(UInt32(file.data.count))
            out.appendUInt16(UInt16(nameData.count))
            out.appendUInt16(0) // extra length
            out.append(nameData)
            out.append(file.data)
            central.append((file.path, crc, UInt32(file.data.count), offset))
        }
        let centralStart = UInt32(out.count)
        for entry in central {
            let nameData = Data(entry.path.utf8)
            out.append(contentsOf: [0x50, 0x4B, 0x01, 0x02]) // PK\001\002
            out.appendUInt16(20) // version made by
            out.appendUInt16(20) // version needed
            out.appendUInt16(0) // flags
            out.appendUInt16(0) // method
            out.appendUInt16(0) // mod time
            out.appendUInt16(0) // mod date
            out.appendUInt32(entry.crc)
            out.appendUInt32(entry.size)
            out.appendUInt32(entry.size)
            out.appendUInt16(UInt16(nameData.count))
            out.appendUInt16(0) // extra
            out.appendUInt16(0) // comment
            out.appendUInt16(0) // disk
            out.appendUInt16(0) // internal attrs
            out.appendUInt32(0) // external attrs
            out.appendUInt32(entry.offset)
            out.append(nameData)
        }
        let centralSize = UInt32(out.count) - centralStart
        out.append(contentsOf: [0x50, 0x4B, 0x05, 0x06]) // PK\005\006
        out.appendUInt16(0) // disk
        out.appendUInt16(0) // central disk
        out.appendUInt16(UInt16(central.count))
        out.appendUInt16(UInt16(central.count))
        out.appendUInt32(centralSize)
        out.appendUInt32(centralStart)
        out.appendUInt16(0) // comment length
        return out
    }

    private static func crc32(_ data: Data) -> UInt32 {
        var table: [UInt32] = []
        table.reserveCapacity(256)
        for n in 0..<256 {
            var c = UInt32(n)
            for _ in 0..<8 {
                c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1
            }
            table.append(c)
        }
        var crc: UInt32 = 0xFFFFFFFF
        for byte in data {
            crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8)
        }
        return crc ^ 0xFFFFFFFF
    }
}

private extension Data {
    mutating func appendUInt16(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    mutating func appendUInt32(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}
