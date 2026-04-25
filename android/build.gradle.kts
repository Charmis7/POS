allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Force androidx.core 1.13.1 across ALL subprojects (including Flutter plugins)
// to fix: NoSuchMethodError setStylusHandwritingEnabled on Android 13/14 MIUI tablets
subprojects {
    configurations.all {
        resolutionStrategy {
            force("androidx.core:core:1.13.1")
            force("androidx.core:core-ktx:1.13.1")
        }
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