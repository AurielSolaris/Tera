allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

// Some Flutter plugins (e.g. file_picker) still hardcode compileSdk 34, but
// their transitive deps (flutter_plugin_android_lifecycle) now require
// consumers to compile against API 36, failing the release AAR-metadata check.
// Force every Android subproject up to 36 in an afterEvaluate, so it runs
// after each plugin's own build script sets 34 but before AGP reads the value.
//
// This must be registered BEFORE the evaluationDependsOn block below: that
// block force-evaluates :app, and afterEvaluate cannot be attached to an
// already-evaluated project. Set via the Groovy property protocol to stay
// agnostic of the AGP DSL types, which change across major versions.
subprojects {
    afterEvaluate {
        val androidExtension = extensions.findByName("android")
        if (androidExtension != null) {
            androidExtension.withGroovyBuilder {
                setProperty("compileSdk", 36)
            }
        }
    }
}

subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
