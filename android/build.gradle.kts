allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// AGP 8+ requires a namespace for every Android module.
// Some older plugins (e.g. flutter_bluetooth_serial) don't define it.
// This injects a namespace for such modules without editing pub-cache.
subprojects {
    afterEvaluate {
        val hasAndroidLibrary = plugins.hasPlugin("com.android.library")
        if (hasAndroidLibrary) {
            val androidExt = extensions.findByName("android")
            if (androidExt is com.android.build.gradle.LibraryExtension) {
                // Force all Android libraries to compile with the same SDK as the app.
                // Some older plugins set an outdated compileSdk and then fail with
                // "android:attr/lStar not found" during resource linking.
                androidExt.compileSdk = 36
                if (androidExt.namespace.isNullOrBlank()) {
                    androidExt.namespace = when (project.name) {
                        "flutter_bluetooth_serial" -> "io.github.edufolly.flutterbluetoothserial"
                        else -> "dev.flutter.${project.name.replace('-', '.')}"
                    }
                }
            }
        }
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
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
