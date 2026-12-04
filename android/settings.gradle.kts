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
    google()
    mavenCentral()
    // Yalnız TikTok Business SDK (reklam ölçümü, Eren 2026-12-04); başka paket buradan çekilmez.
    maven("https://jitpack.io") { content { includeGroup("com.github.tiktok") } }
  }
}
rootProject.name = "Unposed"
include(":app")
