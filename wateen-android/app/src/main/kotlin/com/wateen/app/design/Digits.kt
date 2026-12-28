package com.wateen.app.design

private val digitRun = Regex("[0-9]+(?:[.,][0-9]+)*")
private fun Char.latin() = this in 'a'..'z' || this in 'A'..'Z'

/**
 * Western digits as Arabic-Indic, 0-9 to ٠-٩, for people who chose them (Fmt.swift). Digits that belong to
 * Latin names stay as they are: SpO2, v1, "Whoop 5.0".
 */
fun arabicIndic(text: String): String {
    val shown = digitRun.replace(text) { m ->
        val i = m.range.first; val after = text.getOrNull(m.range.last + 1)
        val before = text.getOrNull(i - 1)
        if (before?.latin() == true || after?.latin() == true || (before == '-' && text.getOrNull(i - 2)?.latin() == true) || text.substring(maxOf(0, i - 6), i).endsWith("Whoop ")) m.value
        else m.value.map { when (it) { '.' -> '٫'; ',' -> '٬'; else -> '٠' + (it - '0') } }.joinToString("")
    }
    return shown.replace(Regex("(?<=[0-9٠-٩])%"), "٪")
}
