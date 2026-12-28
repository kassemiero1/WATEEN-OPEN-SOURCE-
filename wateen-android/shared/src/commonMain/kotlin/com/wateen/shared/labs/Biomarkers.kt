package com.wateen.shared.labs

/** A blood test Wateen knows by name (Biomarkers.swift). Only the name: whether a value is in range is always the lab's own range, never one of Wateen's. */
class Biomarker(val name: String, val group: BiomarkerGroup, vararg also: String) {
    /** Every way a lab may write it, as [key] leaves it. */
    internal val keys = (also.map(::key) + key(name) + split(name)?.toList().orEmpty().map(::key)).toSet()

    /** Whether typed text is part of any of its names. */
    fun matches(query: String) = key(query).let { q -> q.isNotEmpty() && keys.any { q in it } }

    companion object {
        val all get() = biomarkerList
        private val kinds = setOf("free", "direct", "indirect", "conjugated", "unconjugated", "total", "ratio", "urine", "percent", "absolute", "ionized", "ionised", "reverse", "corrected", "random", "small", "large", "medium")
        private val byKey by lazy {
            val map = HashMap<String, Biomarker>()
            for (b in all) for (k in b.keys) if (k !in map) map[k] = b
            // A test's own full name always wins over another one's short form.
            for (b in all) map[key(b.name)] = b
            map
        }

        /** The test a lab's own name means, if it's one of ours. */
        fun matching(name: String, unit: String = ""): Biomarker? {
            val tries = mutableListOf(key(name))
            // "Bilirubin (direct)" isn't "Bilirubin", so a word like that in brackets stays part of the name.
            split(name)?.let { (base, inner) -> if (key(inner).split(" ").none { it in kinds }) { tries += key(base); tries += key(inner) } }
            for (t in tries) {
                if (t.isEmpty()) continue
                // White cells come as a count and as a share under the same name; the unit tells them apart.
                if (unit.trim() == "%") byKey["$t percent"]?.let { return it }
                byKey[t]?.let { return it }
            }
            return null
        }

        private const val ACCENTED = "àáâãäåçèéêëìíîïñòóôõöùúûüýÿ"
        private const val PLAIN = "aaaaaaceeeeiiiinooooouuuuyy"

        /** Lower case, without accents or marks, single spaces: "HDL-C" and "hdl c" are the same. */
        internal fun key(s: String) = s.replace("%", " percent ").lowercase()
            .map { c -> val i = ACCENTED.indexOf(c); if (i >= 0) PLAIN[i] else if (c in 'a'..'z' || c in '0'..'9') c else ' ' }.joinToString("").trim().replace(Regex(" +"), " ")

        /** The name before its brackets, and what is in them. */
        internal fun split(s: String): Pair<String, String>? {
            val a = s.indexOf('('); val b = s.lastIndexOf(')')
            return if (a <= 0 || b <= a) null else s.substring(0, a) to s.substring(a + 1, b)
        }
    }
}
