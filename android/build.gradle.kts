allprojects {
    repositories {
        google()
        mavenCentral()
        // GeckoView（火狐内核）只在 Mozilla 仓库发布
        maven { url = uri("https://maven.mozilla.org/maven2") }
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

// lintVitalAnalyzeRelease crashes with NoSuchMethodError
// List.removeLast on Codemagic's Java; skip vital lint.
subprojects {
    tasks.matching { it.name.startsWith("lintVital") }.configureEach {
        enabled = false
    }
}
