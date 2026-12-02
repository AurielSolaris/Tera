plugins {
    kotlin("jvm")
    kotlin("plugin.compose")
    id("org.jetbrains.compose") version "1.9.3"
}

dependencies {
    implementation(compose.desktop.currentOs)
    implementation(compose.material)
    implementation("com.google.code.gson:gson:2.13.1")
    implementation("org.commonmark:commonmark:0.26.0")
    implementation("org.apache.pdfbox:pdfbox:2.0.35")
    implementation("org.xerial:sqlite-jdbc:3.51.1.0")
}

compose.desktop {
    application {
        mainClass = "tera.MainKt"
    }
}

kotlin.sourceSets.main {
    kotlin.srcDir(rootProject.file("androidApp/src/main/kotlin/tera/shared"))
}

tasks.processResources {
    from(rootProject.file("LICENSE")) {
        into("META-INF")
        rename { "LICENSE-Tera.txt" }
    }
    from(rootProject.file("assets/launcher/tera-256.png"))
    from(rootProject.file("androidApp/src/main/res/font")) {
        into("font")
    }
    from(rootProject.file("androidApp/src/main/resources/document-reader-licenses")) {
        into("document-reader-licenses")
    }
    from(rootProject.file("androidApp/src/main/resources/font-licenses")) {
        into("font-licenses")
    }
}
