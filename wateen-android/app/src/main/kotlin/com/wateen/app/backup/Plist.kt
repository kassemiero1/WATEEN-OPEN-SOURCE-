package com.wateen.app.backup

import java.nio.ByteBuffer

/** Apple's binary property list, as in an iPhone backup's settings: numbers, words, lists and dictionaries. Dates are seconds since 1970. */
object Plist {
    private val head = "bplist00".toByteArray()

    fun read(d: ByteArray): Any? {
        require(d.size >= 40 && head.indices.all { d[it] == head[it] }) { "not a property list" }
        val end = ByteBuffer.wrap(d, d.size - 32, 32)
        val wide = end.get(d.size - 26).toInt(); val refs = end.get(d.size - 25).toInt()
        val count = end.getLong(d.size - 24).toInt(); val top = end.getLong(d.size - 16).toInt(); val table = end.getLong(d.size - 8).toInt()
        require(wide in 1..8 && refs in 1..8 && count >= 0) { "damaged" }
        fun number(at: Int, size: Int): Long { var v = 0L; for (i in at until at + size) v = (v shl 8) or (d[i].toLong() and 0xFF); return v }
        fun item(n: Int, deep: Int): Any? {
            require(n in 0 until count && deep < 40) { "damaged" }
            var at = number(table + n * wide, wide).toInt()
            val mark = d[at].toInt() and 0xFF; val kind = mark shr 4; var size = mark and 0xF; at++
            if (kind in 4..13 && size == 15) { val w = 1 shl (d[at].toInt() and 0xF); size = number(at + 1, w).toInt(); at += 1 + w }
            require(size in 0..d.size) { "damaged" }
            fun ref(i: Int) = number(at + i * refs, refs).toInt()
            return when (kind) {
                0 -> when (size) { 8 -> false; 9 -> true; else -> null }
                1 -> (1 shl size).let { w -> number(at + maxOf(0, w - 8), minOf(8, w)) }
                2 -> if (size == 2) Float.fromBits(number(at, 4).toInt()).toDouble() else Double.fromBits(number(at, 8))
                3 -> Double.fromBits(number(at, 8)) + IPhone.EPOCH
                4 -> d.copyOfRange(at, at + size)
                5 -> String(d, at, size, Charsets.US_ASCII)
                6 -> String(d, at, size * 2, Charsets.UTF_16BE)
                10 -> List(size) { item(ref(it), deep + 1) }
                13 -> (0 until size).associate { "${item(ref(it), deep + 1)}" to item(ref(size + it), deep + 1) }
                else -> null
            }
        }
        return item(top, 0)
    }
}
