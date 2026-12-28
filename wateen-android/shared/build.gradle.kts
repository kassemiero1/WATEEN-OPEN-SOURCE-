import org.jetbrains.kotlin.gradle.dsl.JvmTarget

// The calculations, shared by every platform. commonMain must stay free of
// java.* and android.* so other targets can be added (checked by commonIsPure).
plugins {
    id("org.jetbrains.kotlin.multiplatform")
    id("org.jetbrains.kotlin.plugin.serialization")
}

kotlin {
    jvm { compilerOptions { jvmTarget.set(JvmTarget.JVM_17) } }
    sourceSets {
        commonMain.dependencies {
            api("org.jetbrains.kotlinx:kotlinx-datetime:0.9.1")
            api("org.jetbrains.kotlinx:kotlinx-serialization-json:1.13.0")
        }
        commonTest.dependencies { implementation(kotlin("test")) }
    }
}

val commonIsPure = tasks.register("commonIsPure") {
    val src = fileTree("src/commonMain")
    inputs.files(src)
    doLast {
        val bad = src.files.filter { f -> f.readLines().any { Regex("""\b(java|javax|android|androidx)\.[a-z]""").containsMatchIn(it.substringBefore("//")) } }
        check(bad.isEmpty()) { "Platform code in commonMain: $bad" }
    }
}
tasks.withType<Test>().configureEach {
    dependsOn(commonIsPure)
    // parity.sh passes the made-up input and collects the results from here.
    listOf("WATEEN_PARITY_DIR", "TZ").forEach { k -> System.getenv(k)?.let { environment(k, it); inputs.property(k, it) } }
    System.getenv("TZ")?.let { systemProperty("user.timezone", it) }
    outputs.upToDateWhen { System.getenv("WATEEN_PARITY_DIR") == null }
    testLogging { events("failed"); exceptionFormat = org.gradle.api.tasks.testing.logging.TestExceptionFormat.FULL }
}
