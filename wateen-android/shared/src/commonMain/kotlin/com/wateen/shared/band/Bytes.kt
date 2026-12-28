package com.wateen.shared.band

// Little-endian helpers over ByteArray, read as unsigned values.

fun ByteArray.u8(i: Int): Int = if (i in indices) this[i].toInt() and 0xFF else 0

fun ByteArray.u16(i: Int): Int = if (i + 1 < size) u8(i) or (u8(i + 1) shl 8) else 0

fun ByteArray.u32(i: Int): Long =
    if (i + 3 < size) (u8(i).toLong() or (u8(i + 1).toLong() shl 8) or (u8(i + 2).toLong() shl 16) or (u8(i + 3).toLong() shl 24)) else 0L

fun bytesOf(vararg v: Int): ByteArray = ByteArray(v.size) { v[it].toByte() }

fun ByteArray.hex(): String = joinToString("") { (it.toInt() and 0xFF).toString(16).padStart(2, '0') }

internal fun Int.le16(): ByteArray = bytesOf(this and 0xFF, (this shr 8) and 0xFF)

internal fun Long.le32(): ByteArray =
    bytesOf((this and 0xFF).toInt(), ((this shr 8) and 0xFF).toInt(), ((this shr 16) and 0xFF).toInt(), ((this shr 24) and 0xFF).toInt())
