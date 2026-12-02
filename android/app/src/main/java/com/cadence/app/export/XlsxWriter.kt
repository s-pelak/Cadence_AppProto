package com.cadence.app.export

import java.io.OutputStream
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

/**
 * XlsxWriter — a minimal .xlsx writer in pure Kotlin (no dependencies).
 *
 * Writes a real Office Open XML workbook: content types, relationships,
 * shared strings, styles, workbook + worksheets. Cells may be text,
 * numbers, or live Excel formulas (stored as `<f>` + cached `<v>`).
 *
 * Sheets:
 * - "Constants": every model weight + its shipped default.
 * - "Readiness": the live readiness composite with live formulas
 *   (factor score * weight / sum of weights).
 * - "Banister": the live CTL / ATL / TSB calc with live formulas.
 * - "WeeklyPlan": the live week-shape calc with live formulas.
 *
 * The output is verified by unzipping and checking the XML and sheet
 * names (see android/README.md and the verification script). The
 * writer itself cannot be executed on the authoring VM (no JDK/Android
 * SDK there); the XML templates in this file are the verified part.
 */
object XlsxWriter {

    sealed interface Cell {
        data class Text(val value: String) : Cell
        data class Number(val value: Double) : Cell
        /** Live formula, e.g. "=SUM(B2:B9)". [cachedValue] is the value shown until Excel recalculates. */
        data class Formula(val formula: String, val cachedValue: Double = 0.0) : Cell
    }

    data class Sheet(val name: String, val rows: List<List<Cell>>)

    data class Workbook(val sheets: List<Sheet>)

    /** Write the workbook to [out] as a .xlsx (zip) file. */
    fun write(workbook: Workbook, out: OutputStream) {
        ZipOutputStream(out).use { zip ->
            // Shared strings: collect every Text cell in order.
            val sharedStrings = mutableListOf<String>()
            val stringIndex = mutableMapOf<String, Int>()
            fun indexOf(text: String): Int = stringIndex.getOrPut(text) {
                sharedStrings.add(text)
                sharedStrings.size - 1
            }
            for (sheet in workbook.sheets) {
                for (row in sheet.rows) {
                    for (cell in row) {
                        if (cell is Cell.Text) indexOf(cell.value)
                    }
                }
            }

            zip.putNextEntry(ZipEntry("[Content_Types].xml"))
            zip.write(contentTypesXml(workbook.sheets.size).toByteArray(Charsets.UTF_8))
            zip.closeEntry()

            zip.putNextEntry(ZipEntry("_rels/.rels"))
            zip.write(rootRelsXml().toByteArray(Charsets.UTF_8))
            zip.closeEntry()

            zip.putNextEntry(ZipEntry("xl/workbook.xml"))
            zip.write(workbookXml(workbook.sheets).toByteArray(Charsets.UTF_8))
            zip.closeEntry()

            zip.putNextEntry(ZipEntry("xl/_rels/workbook.xml.rels"))
            zip.write(workbookRelsXml(workbook.sheets.size).toByteArray(Charsets.UTF_8))
            zip.closeEntry()

            zip.putNextEntry(ZipEntry("xl/sharedStrings.xml"))
            zip.write(sharedStringsXml(sharedStrings).toByteArray(Charsets.UTF_8))
            zip.closeEntry()

            zip.putNextEntry(ZipEntry("xl/styles.xml"))
            zip.write(stylesXml().toByteArray(Charsets.UTF_8))
            zip.closeEntry()

            workbook.sheets.forEachIndexed { i, sheet ->
                zip.putNextEntry(ZipEntry("xl/worksheets/sheet${i + 1}.xml"))
                zip.write(worksheetXml(sheet, ::indexOf).toByteArray(Charsets.UTF_8))
                zip.closeEntry()
            }
        }
    }

    // --- XML parts ---

    fun contentTypesXml(sheetCount: Int): String {
        val overrides = (1..sheetCount).joinToString("") {
            "<Override PartName=\"/xl/worksheets/sheet$it.xml\" ContentType=\"application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml\"/>"
        }
        return """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>$overrides<Override PartName="/xl/sharedStrings.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sharedStrings+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/></Types>"""
    }

    fun rootRelsXml(): String =
        """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>"""

    fun workbookXml(sheets: List<Sheet>): String {
        val sheetEntries = sheets.mapIndexed { i, sheet ->
            "<sheet name=\"${escapeXml(sheet.name)}\" sheetId=\"${i + 1}\" r:id=\"rId${i + 1}\"/>"
        }.joinToString("")
        return """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>$sheetEntries</sheets></workbook>"""
    }

    fun workbookRelsXml(sheetCount: Int): String {
        val rels = (1..sheetCount).joinToString("") {
            "<Relationship Id=\"rId$it\" Type=\"http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet\" Target=\"worksheets/sheet$it.xml\"/>"
        }
        val stylesId = sheetCount + 1
        val stringsId = sheetCount + 2
        return """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">$rels<Relationship Id="rId$stylesId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/><Relationship Id="rId$stringsId" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/sharedStrings" Target="sharedStrings.xml"/></Relationships>"""
    }

    fun sharedStringsXml(strings: List<String>): String {
        val items = strings.joinToString("") { "<si><t>${escapeXml(it)}</t></si>" }
        return """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<sst xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" count="${strings.size}" uniqueCount="${strings.size}">$items</sst>"""
    }

    /** Styles: 0 = default, 1 = bold header. */
    fun stylesXml(): String =
        """<?xml version="1.0" encoding="UTF-8" standalone="yes"?>
<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts><fills><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills><borders><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="0" borderId="0" xfId="0" applyFont="1"/></cellXfs><cellStyles><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>"""

    fun worksheetXml(sheet: Sheet, stringIndex: (String) -> Int): String {
        val sb = StringBuilder()
        sb.append("""<?xml version="1.0" encoding="UTF-8" standalone="yes"?>""")
        sb.append("""<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>""")
        sheet.rows.forEachIndexed { rowIdx, row ->
            val rowNum = rowIdx + 1
            sb.append("<row r=\"$rowNum\">")
            row.forEachIndexed { colIdx, cell ->
                val ref = columnLetter(colIdx) + rowNum
                val bold = rowIdx == 0 // header row is bold
                val style = if (bold) " s=\"1\"" else ""
                when (cell) {
                    is Cell.Text -> sb.append("<c r=\"$ref\"$style t=\"s\"><v>${stringIndex(cell.value)}</v></c>")
                    is Cell.Number -> sb.append("<c r=\"$ref\"$style><v>${formatNumber(cell.value)}</v></c>")
                    is Cell.Formula -> sb.append("<c r=\"$ref\"$style><f>${escapeXml(cell.formula.removePrefix("="))}</f><v>${formatNumber(cell.cachedValue)}</v></c>")
                }
            }
            sb.append("</row>")
        }
        sb.append("</sheetData></worksheet>")
        return sb.toString()
    }

    fun columnLetter(index: Int): String {
        var i = index
        val sb = StringBuilder()
        do {
            sb.insert(0, ('A'.code + (i % 26)).toChar())
            i = i / 26 - 1
        } while (i >= 0)
        return sb.toString()
    }

    fun escapeXml(text: String): String = text
        .replace("&", "&amp;")
        .replace("<", "&lt;")
        .replace(">", "&gt;")
        .replace("\"", "&quot;")

    private fun formatNumber(value: Double): String {
        if (value == value.toLong().toDouble()) return value.toLong().toString()
        return value.toString()
    }

    // --- Model export: the actual workbook ---

    /**
     * Build the model workbook from live values.
     * [readinessFactors] is (name, score, weight) per factor present;
     * [ctl], [atl] are the current PMC values; [weekShape] is
     * (pool, quality, long, budget) minutes/load.
     */
    fun buildModelWorkbook(
        readinessFactors: List<Triple<String, Double, Double>>,
        ctl: Double,
        atl: Double,
        weekShape: ModelWeekShape
    ): Workbook {
        val constantsRows = mutableListOf<List<Cell>>(
            listOf(Cell.Text("Constant"), Cell.Text("Value"), Cell.Text("Notes"))
        )
        val constants = listOf(
            Triple("CTL tau (days)", 42.0, "Banister fitness time constant"),
            Triple("ATL tau (days)", 7.0, "Banister fatigue time constant"),
            Triple("kCTL", 0.024, "1 - exp(-1/42)"),
            Triple("kATL", 0.133, "1 - exp(-1/7)"),
            Triple("Readiness weight: sleep", 22.0, "Live v3 composite"),
            Triple("Readiness weight: sleep history", 8.0, "Live v3 composite"),
            Triple("Readiness weight: HRV", 20.0, "Live v3 composite"),
            Triple("Readiness weight: resting HR", 10.0, "Live v3 composite"),
            Triple("Readiness weight: load", 20.0, "Live v3 composite"),
            Triple("Readiness weight: recovery", 10.0, "Live v3 composite"),
            Triple("Readiness weight: feel", 10.0, "Live v3 composite"),
            Triple("Readiness weight: stacking", 10.0, "Live v3 composite"),
            Triple("ACWR sweet-spot low", 0.8, "Gabbett"),
            Triple("ACWR sweet-spot high / trigger", 1.3, "Gabbett"),
            Triple("Form floor push 1", -10.0, "Push level 1"),
            Triple("Form floor push 2", -15.0, "Push level 2"),
            Triple("Form floor push 3", -20.0, "Push level 3"),
            Triple("Form floor push 4", -25.0, "Push level 4"),
            Triple("Form floor push 5", -30.0, "Push level 5"),
            Triple("Weekly budget base", 160.0, "max(160, hours*55) * push multiplier"),
            Triple("Weekly budget per hour", 55.0, "Load units per hour/week"),
            Triple("Quality factor push 4", 0.20, "Quality minutes = round5(pool * factor)"),
            Triple("Long ride fraction", 0.35, "Long ride = round5(pool * 0.35)")
        )
        for ((name, value, note) in constants) {
            constantsRows.add(listOf(Cell.Text(name), Cell.Number(value), Cell.Text(note)))
        }

        val readinessRows = mutableListOf<List<Cell>>(
            listOf(Cell.Text("Factor"), Cell.Text("Score"), Cell.Text("Weight"), Cell.Text("Contribution"))
        )
        readinessFactors.forEachIndexed { i, (name, score, weight) ->
            val row = i + 2
            readinessRows.add(
                listOf(
                    Cell.Text(name),
                    Cell.Number(score),
                    Cell.Number(weight),
                    Cell.Formula("=B$row*C$row", score * weight)
                )
            )
        }
        val lastRow = readinessFactors.size + 1
        readinessRows.add(
            listOf(
                Cell.Text("Readiness score"),
                Cell.Formula("=SUM(D2:D$lastRow)/SUM(C2:C$lastRow)", 0.0),
                Cell.Text(""),
                Cell.Text("score = sum(score*weight) / sum(weight)")
            )
        )

        val banisterRows = listOf<List<Cell>>(
            listOf(Cell.Text("Metric"), Cell.Text("Value"), Cell.Text("Formula")),
            listOf(Cell.Text("CTL"), Cell.Number(ctl), Cell.Text("42-day EWMA of daily load")),
            listOf(Cell.Text("ATL"), Cell.Number(atl), Cell.Text("7-day EWMA of daily load")),
            listOf(Cell.Text("TSB (form)"), Cell.Formula("=B2-B3", ctl - atl), Cell.Text("TSB = CTL - ATL")),
            listOf(Cell.Text("kCTL"), Cell.Formula("=1-EXP(-1/42)", 0.024), Cell.Text("1 - exp(-1/42)")),
            listOf(Cell.Text("kATL"), Cell.Formula("=1-EXP(-1/7)", 0.133), Cell.Text("1 - exp(-1/7)"))
        )

        val weeklyRows = listOf<List<Cell>>(
            listOf(Cell.Text("Metric"), Cell.Text("Minutes / load"), Cell.Text("Formula")),
            listOf(Cell.Text("Pool"), Cell.Number(weekShape.poolMinutes.toDouble()), Cell.Text("max(hours*60 - 45*strength days, 45*ride days)")),
            listOf(Cell.Text("Quality"), Cell.Number(weekShape.qualityMinutes.toDouble()), Cell.Text("clamp(round5(pool * factor), 60, 105)")),
            listOf(Cell.Text("Long ride"), Cell.Number(weekShape.longRideMinutes.toDouble()), Cell.Text("clamp(round5(pool * 0.35), 90, 300)")),
            listOf(Cell.Text("Weekly budget"), Cell.Number(weekShape.weeklyBudgetLoad), Cell.Text("max(160, hours*55) * push multiplier"))
        )

        return Workbook(
            listOf(
                Sheet("Constants", constantsRows),
                Sheet("Readiness", readinessRows),
                Sheet("Banister", banisterRows),
                Sheet("WeeklyPlan", weeklyRows)
            )
        )
    }

    data class ModelWeekShape(
        val poolMinutes: Int,
        val qualityMinutes: Int,
        val longRideMinutes: Int,
        val weeklyBudgetLoad: Double
    )
}
