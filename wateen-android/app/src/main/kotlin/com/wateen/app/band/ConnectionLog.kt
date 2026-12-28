package com.wateen.app.band

import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Every connect, drop and retry with its reason. No readings, serial or token. */
class ConnectionLog(private val file: File) {
    @Synchronized fun add(line: String) {
        runCatching {
            file.parentFile?.mkdirs()
            if (file.length() > 256_000) file.renameTo(File(file.parentFile, "connection-log-old.txt"))
            file.appendText("${SimpleDateFormat("yyyy-MM-dd HH:mm:ss Z", Locale.ROOT).format(Date())} $line\n")
        }
    }
    @Synchronized fun text(): String = runCatching { file.readText() }.getOrDefault("")
}
