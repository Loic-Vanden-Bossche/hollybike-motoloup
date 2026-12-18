pluginManagement {
	repositories {
		// The portal redirects GraalVM to Central. On a download retry, try a separate host first.
		if (providers.environmentVariable("HOLLYBIKE_MIRROR_PLUGINS").orNull == "true") {
			maven("https://maven-central.storage-download.googleapis.com/maven2/")
		}
		mavenCentral()
		gradlePluginPortal()
	}
}

plugins {
	id("org.gradle.toolchains.foojay-resolver-convention") version "1.0.0"
}
rootProject.name = "hollybike.api"
include("processor")



