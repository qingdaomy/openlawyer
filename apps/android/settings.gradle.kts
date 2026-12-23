pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}

dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        mavenLocal()
        maven { url = uri(File(System.getProperty("user.home"), ".m2/repository")) }
        maven { url = uri("https://repo1.maven.org/maven2") }
        google()
        mavenCentral()
    }
}

rootProject.name = "OpenLawyerAndroid"
include(":app")
