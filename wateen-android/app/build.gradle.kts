import groovy.json.JsonOutput
import groovy.json.JsonSlurper

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
    id("io.github.takahirom.roborazzi")
}

android {
    namespace = "com.wateen.app"
    compileSdk { version = release(37) { minorApiLevel = 1 } }
    defaultConfig {
        applicationId = "com.wateen.app"
        minSdk = 29
        targetSdk = 36
        versionCode = (System.getenv("GITHUB_RUN_NUMBER") ?: "1").toInt()
        versionName = "0.1"
    }
    // The key is never in the repository: CI and local builds get its place and password from outside.
    val keyFile = System.getenv("WATEEN_KEY_FILE")
    signingConfigs {
        if (keyFile != null) create("wateen") { storeFile = file(keyFile); storePassword = System.getenv("WATEEN_KEY_PASSWORD"); keyAlias = "wateen"; keyPassword = storePassword }
    }
    buildTypes { release { signingConfig = signingConfigs.findByName("wateen") } }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    buildFeatures { compose = true }
    testOptions.unitTests {
        isIncludeAndroidResources = true
        all {
            it.maxHeapSize = "2g"
            it.maxParallelForks = 3
            it.systemProperty("robolectric.pixelCopyRenderMode", "hardware")
            System.getenv("ROBOLECTRIC_REPO")?.let { url -> it.systemProperty("robolectric.dependency.repo.url", url) }
        }
    }
}

/** Words and fonts come from the iPhone app's own files, so the two can't drift apart. */
abstract class SharedAssets : DefaultTask() {
    @get:InputDirectory abstract val ios: DirectoryProperty
    @get:InputDirectory abstract val learn: DirectoryProperty
    @get:InputFile abstract val activityTypes: RegularFileProperty
    @get:InputFile abstract val food: RegularFileProperty
    @get:InputFile abstract val ownWords: RegularFileProperty
    @get:OutputDirectory abstract val out: DirectoryProperty

    @TaskAction fun run() {
        val dir = out.get().asFile.apply { mkdirs() }
        val arabic = sortedMapOf<String, String>()
        for (name in listOf("Extra", "Localizable")) {
            val strings = (JsonSlurper().parse(ios.file("$name.xcstrings").get().asFile) as Map<*, *>)["strings"] as Map<*, *>
            for ((key, entry) in strings) {
                val ar = ((entry as Map<*, *>)["localizations"] as? Map<*, *>)?.get("ar") as? Map<*, *>
                ((ar?.get("stringUnit") as? Map<*, *>)?.get("value") as? String)?.let { arabic[key as String] = it }
            }
        }
        // Sentences only Android needs.
        for ((key, value) in JsonSlurper().parse(ownWords.get().asFile) as Map<*, *>) check(arabic.put(key as String, value as String) == null) { "The iPhone already has: $key" }
        dir.resolve("ar.json").writeText(JsonOutput.toJson(arabic))
        dir.resolve("learn.json").writeText(JsonOutput.toJson(learnTables()))
        food.get().asFile.copyTo(dir.resolve("foods.txt"), overwrite = true)
        ios.dir("Fonts").get().asFile.listFiles()!!.forEach { it.copyTo(dir.resolve("fonts/${it.name}"), overwrite = true) }
        ios.dir("Assets.xcassets/BandRender.imageset").get().asFile.listFiles { f -> f.extension == "png" }!!.single().copyTo(dir.resolve("band.png"), overwrite = true)
        for (group in listOf("IntroArt", "BadgeArt")) ios.dir("Assets.xcassets/$group").get().asFile.listFiles { f -> f.extension == "imageset" }!!.forEach { set ->
            val file = set.listFiles { f -> f.extension != "json" }!!.single()
            file.copyTo(dir.resolve("art/${set.nameWithoutExtension}.${file.extension}"), overwrite = true)
        }
        // Optional: your own setup clips. Without them each page shows a drawn band.
        ios.dir("Pairing").get().asFile.listFiles()?.forEach { it.copyTo(dir.resolve("pairing/${it.name}"), overwrite = true) }
    }

    /** The explainers and reading lists, from the iPhone's own tables (MetricInfo.swift, ReadMore.swift). */
    private fun learnTables(): Map<String, Any> {
        val quoted = Regex("\"((?:[^\"\\\\]|\\\\.)*)\"")
        fun text(s: String) = s.replace("\\\"", "\"").replace("\\n", "\n").also { check("\\(" !in it) { "Text with a value in it: $it" } }
        val info = learn.file("MetricInfo.swift").get().asFile.readText()
        val ids = Regex("enum MetricID[^{]*\\{(.*?)var id", RegexOption.DOT_MATCHES_ALL).find(info)!!.groupValues[1].replace("case", ",").split(',').map { it.trim() }.filter { it.isNotEmpty() }
        val part = { name: String -> "$name:\\s*${quoted.pattern}" }
        val metric = Regex("case \\.(\\w+):\\s*MetricInfo\\(\\s*${part("title")},\\s*${part("line")},\\s*${part("science")},\\s*${part("method")},\\s*evidence: \\.(\\w+),\\s*sources: \\[(.*?)\\]\\)", RegexOption.DOT_MATCHES_ALL)
        val metrics = metric.findAll(info).associate { m ->
            val g = m.groupValues
            g[1] to mapOf("title" to text(g[2]), "line" to text(g[3]), "science" to text(g[4]), "method" to text(g[5]), "evidence" to g[6], "sources" to quoted.findAll(g[7]).map { text(it.groupValues[1]) }.toList())
        }
        check(metrics.keys == ids.toSet()) { "Explainers not read: ${ids - metrics.keys}" }

        val more = learn.file("ReadMore.swift").get().asFile.readText()
        val names = Regex("(\\w+) = ${quoted.pattern}").findAll(Regex("private static let cc.*").find(more)!!.value).associate { it.groupValues[1] to it.groupValues[2] }
        val item = Regex("static let (\\w+) = Item\\(title: ${quoted.pattern}, publisher: (?:${quoted.pattern}|(\\w+)), address: ${quoted.pattern}, art: ${quoted.pattern}\\)")
        val items = item.findAll(more).associate { m -> m.groupValues.let { g -> g[1] to mapOf("title" to text(g[2]), "publisher" to g[3].ifEmpty { names.getValue(g[4]) }, "address" to g[5], "art" to g[6]) } }
        fun list(s: String) = s.split(',').map { it.trim() }.filter { it.isNotEmpty() }.onEach { check(it in items) { "Article not read: $it" } }
        val of = Regex("case ([.\\w, ]+): \\[(.*?)\\]").findAll(more).flatMap { m -> m.groupValues[1].split(',').map { it.trim().removePrefix(".") to list(m.groupValues[2]) } }.toMap()
        check(of.keys == ids.toSet()) { "Reading lists not read: ${ids - of.keys}" }
        val topics = Regex("Topic\\(title: ${quoted.pattern}, items: \\[(.*?)\\]\\)").findAll(more).map { mapOf("title" to it.groupValues[1], "items" to list(it.groupValues[2])) }.toList()
        check(topics.isNotEmpty())
        // Activity types (ActivityTypes.swift).
        val types = Regex("\\.init\\(id: ${quoted.pattern}, name: ${quoted.pattern}, symbol: ${quoted.pattern}, group: \\.(\\w+)(, outdoorDistance: true)?\\)")
            .findAll(activityTypes.get().asFile.readText()).map { m -> m.groupValues.let { g -> mapOf("id" to g[1], "name" to text(g[2]), "symbol" to g[3], "group" to g[4], "outdoor" to g[5].isNotEmpty()) } }.toList()
        check(types.size > 60 && types.last()["id"] == "other") { "Activity types not read" }
        return mapOf("types" to types, "metrics" to metrics, "items" to items, "of" to of, "topics" to topics)
    }
}
val sharedAssets = tasks.register<SharedAssets>("sharedAssets") {
    ios.set(layout.projectDirectory.dir("../../Wateen/Resources")); food.set(layout.projectDirectory.file("../../Packages/WateenCore/Sources/WateenCore/Nutrition/FoodLibraryData.swift")); activityTypes.set(layout.projectDirectory.file("../../Wateen/Features/Activity/ActivityTypes.swift")); learn.set(layout.projectDirectory.dir("../../Wateen/Features/Learn")); ownWords.set(layout.projectDirectory.file("src/main/words-ar.json"))
}
androidComponents.onVariants { it.sources.assets?.addGeneratedSourceDirectory(sharedAssets, SharedAssets::out) }

dependencies {
    implementation(project(":shared"))
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.activity:activity-compose:1.13.1")
    // The barcode by the sink: the camera, and reading it on the phone.
    implementation("androidx.camera:camera-camera2:1.6.2")
    implementation("androidx.camera:camera-lifecycle:1.6.2")
    implementation("androidx.camera:camera-view:1.6.2")
    implementation("com.google.zxing:core:3.5.3")
    // Health Connect, only when you turn it on.
    implementation("androidx.health.connect:connect-client:1.1.0")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation("io.github.takahirom.roborazzi:roborazzi-compose:1.82.0")
    testImplementation("io.github.takahirom.roborazzi:roborazzi:1.82.0")
    testImplementation("androidx.compose.ui:ui-test-junit4")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
