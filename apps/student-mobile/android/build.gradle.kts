import org.gradle.api.tasks.compile.JavaCompile
import org.gradle.jvm.toolchain.JavaLanguageVersion
import org.gradle.jvm.toolchain.JavaToolchainService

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
subprojects {
    project.evaluationDependsOn(":app")
}

subprojects {
    // Use JDK 17 javac for Flutter plugin JavaCompile tasks (JDK 23+ javac crashes, e.g. camera_android_camerax).
    // Skip :app — AGP sets javaCompiler there and it is final.
    if (project.path == ":app") return@subprojects
    tasks.withType<JavaCompile>().configureEach {
        val toolchainService = project.extensions.getByType(JavaToolchainService::class.java)
        javaCompiler.set(
            toolchainService.compilerFor {
                languageVersion.set(JavaLanguageVersion.of(17))
            },
        )
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
