allprojects {
    repositories {
        google()
        mavenCentral()
    }
}

// Force all subprojects (including plugins) to use Java 17 and Kotlin JVM target 17
subprojects {
    afterEvaluate {
        // Force Kotlin JVM target 17 for all projects
        tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile> {
            compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
        }
        
        if (plugins.hasPlugin("kotlin-android") || plugins.hasPlugin("com.android.application") || plugins.hasPlugin("com.android.library")) {
            extensions.findByName("kotlin")?.let {
                val kotlinExt = it as org.jetbrains.kotlin.gradle.dsl.KotlinProjectExtension
                kotlinExt.jvmToolchain(17)
            }
            extensions.findByName("android")?.let {
                val androidExtension = it as com.android.build.gradle.BaseExtension
                androidExtension.compileOptions.sourceCompatibility = JavaVersion.VERSION_17
                androidExtension.compileOptions.targetCompatibility = JavaVersion.VERSION_17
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

// Apply Kotlin JVM target 17 to ALL subprojects globally
allprojects {
    tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
        compilerOptions.jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
