allprojects {
    repositories {
        google()
        mavenCentral()
        maven { url = uri("https://jitpack.io") }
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

// --- UPDATED NAMESPACE INJECTION BLOCK ---
subprojects {
    afterEvaluate {
        // This targets the specific 'telephony' plugin or any plugin missing a namespace
        if (project.hasProperty("android")) {
            val android = project.extensions.findByName("android") as? com.android.build.gradle.BaseExtension
            android?.apply {
                // If namespace is empty or null, we force-assign one
                if (namespace == null) {
                    val defaultNamespace = "com.fix.${project.name.replace("-", "_")}"
                    namespace = defaultNamespace
                }
            }
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}