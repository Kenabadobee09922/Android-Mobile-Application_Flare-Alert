plugins {
    // defined in settings.gradle.kts, so we just apply false here WITHOUT version
    id("com.android.application") apply false
    id("com.android.library") apply false
    id("org.jetbrains.kotlin.android") apply false
}

// --- ADD THESE LINES TO ROUTE THE BUILD DIR ---
rootProject.buildDir = File("../build")
subprojects {
    project.buildDir = File(rootProject.buildDir, project.name)
}
subprojects {
    project.evaluationDependsOn(":app")
}
// ----------------------------------------------

// --- THE FIX FOR ANDROID 36 IS BELOW ---
subprojects {
    project.configurations.all {
        resolutionStrategy {
            eachDependency {
                if (requested.group == "androidx.browser" && requested.name == "browser") {
                    useVersion("1.8.0")
                    because("Force 1.8.0 to avoid Android SDK 36 requirement")
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.buildDir)
}