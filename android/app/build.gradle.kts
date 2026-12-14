import java.net.URI
import java.util.Properties

plugins {
  alias(libs.plugins.android.application)
  alias(libs.plugins.kotlin.compose)
  alias(libs.plugins.kotlin.serialization)
}

// The Mac's host for a Dev build, mirroring Deep/Config/Local.xcconfig on iOS.
//
// Two cases iOS never had to cover. Android cannot resolve an mDNS `.local` name,
// and the emulator reaches the host machine at the constant 10.0.2.2, which a
// physical device cannot. So the default is the emulator's route, and
// `scripts/dev-setup.sh` writes this Mac's LAN IP into android/local.properties
// (gitignored). The emulator reaches that IP too, so one APK serves both.
//
// Read through a Provider rather than with a plain file read so the value stays a
// declared build input.
val devApiHost: String =
  providers.fileContents(layout.settingsDirectory.file("local.properties")).asText.orNull
    ?.let { text -> Properties().apply { load(text.reader()) }.getProperty("deep.devApiHost") }
    ?.trim()
    ?.takeIf { it.isNotEmpty() }
    ?: "10.0.2.2:8080"

// The bare host, without the port, as the network security config names it.
val devApiHostName: String =
  runCatching { URI("http://$devApiHost").host }.getOrNull()
    ?: devApiHost.substringBefore(':')

// Staging and Pilot deliberately share production's Cloud Run service, exactly as
// Deep/Config/Staging.xcconfig and Pilot.xcconfig do: neither staging-api.deep.app
// nor pilot-api.deep.app was ever stood up. Splitting them later is a one-line
// change per flavor.
val cloudRunApi = "https://deep-api-696592457470.asia-southeast1.run.app"

// RevenueCat's public SDK key, per flavor — the twin of REVENUECAT_API_KEY in
// Deep/Config/*.xcconfig. Only dev carries one: the DEEP Premium project's
// Test Store key (`test_`, the same project iOS's Dev build uses), which buys
// against RevenueCat's own simulated store with no Play Console at all. The
// SDK refuses a Test Store key in a non-debuggable build unless told otherwise
// (see RevenueCatSubscriptionStore), so that key must never reach a shipping
// flavor. Staging and pilot stay empty: an empty key never configures the SDK,
// so their paywalls say Google Play can't be reached. Public by design, safe to commit.
val revenueCatTestStoreKey = "test_riWvcLkFtmCvaxzRrfVhYDSItVV"

// The DEEP Premium project's Google Play app ("DEEP Android", package
// space.deeppeace.app). Only prod carries it, since the other flavors' package
// suffixes aren't that app. scripts/build-android-release.sh refuses a release
// without it.
val revenueCatPlayKey = "goog_qTlCZcIoKmvhXGYJrgyhmzFdBuc"

// The release version, the one number a person reads. iOS ships the same
// marketing version; each platform keeps its own build number.
//
// versionCode is derived from it as 100000 + major * 10000 + minor * 100 +
// patch, so 1.0.0 is 110000 and the code can never drift from the name. iOS
// stamps Unix epoch seconds instead, which doesn't fit: versionCode is a signed
// 32-bit int that a store track never lets decrease, and Play never takes a
// code twice. The 100000 base clears every code already used: weeks 1 to 7
// shipped 1 to 7, and pre-launch internal testing took 10000 and 10100.
val deepVersion = "1.2.1"
val deepVersionCode: Int =
  deepVersion.split('.').map(String::toInt).let { (major, minor, patch) ->
    require(minor < 100 && patch < 100) { "minor and patch must stay below 100: $deepVersion" }
    100_000 + major * 10_000 + minor * 100 + patch
  }

// Release signing, read from a gitignored keystore.properties.
//
// Absent — which it is on a fresh clone, and on any machine but the one holding
// the key — the release build falls back to the debug signing config so it still
// produces an installable APK. That graceful absence is the same trick
// Dev.xcconfig plays with `#include? "Local.xcconfig"`. A build meant for anyone
// else goes through scripts/build-android-release.sh, which refuses one signed
// with the debug key.
//
// The file names only the keystore and its alias. The password comes from
// DEEP_ANDROID_KEYSTORE_PASSWORD, which the release script reads from the macOS
// Keychain, so it is never written to disk in the clear. A storePassword in the
// file is still honoured for a machine without a Keychain. The keystore is
// PKCS12, so one password opens both the store and the key.
//
// terminox/DEEP is a public repository, so neither the keystore nor this
// properties file may ever enter the tree. Both are gitignored.
val keystore: Properties? =
  providers.fileContents(layout.settingsDirectory.file("keystore.properties")).asText.orNull
    ?.let { text -> Properties().apply { load(text.reader()) } }

android {
  namespace = "io.appbeyond.freelance.deep"

  // 37, not 36, because Compose 1.12 and Coil 3.6 both declare that dependents
  // must compile against it. Compiling against 37 does not opt into Android 17's
  // behaviour changes — targetSdk does, and that stays at 36, which is also what
  // Play has required of new apps since 31 August 2026.
  compileSdk = 37

  defaultConfig {
    // Permanent: Google Play never lets this change after the first upload. It
    // is in the client's name; the code `namespace` above isn't public.
    applicationId = "space.deeppeace.app"
    minSdk = 26
    targetSdk = 36

    versionCode = deepVersionCode
    versionName = deepVersion

    testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"

    // The two documents a subscription screen must link — iOS's TERMS_URL and
    // PRIVACY_URL in Deep/Config/Base.xcconfig, the same in every environment.
    // Config rather than a literal in a screen, so onboarding's agreement and
    // the paywall's fine print can never link different pages.
    buildConfigField("String", "TERMS_URL", "\"https://deeppeace.space/terms\"")
    buildConfigField("String", "PRIVACY_URL", "\"https://deeppeace.space/privacy\"")
    // What the lounge's share pill sends; the manifest's App Link opens it.
    buildConfigField("String", "LOUNGE_URL", "\"https://deeppeace.space/lounge\"")
  }

  // One dimension, four environments — the Gradle shape of the xcconfig chain in
  // Deep/Config. applicationIdSuffix mirrors BUNDLE_ID_SUFFIX so all four builds
  // sit on one device at once.
  flavorDimensions += "environment"

  productFlavors {
    create("dev") {
      dimension = "environment"
      applicationIdSuffix = ".dev"
      buildConfigField("String", "APP_ENV", "\"dev\"")
      buildConfigField("String", "API_BASE_URL", "\"http://$devApiHost\"")
      buildConfigField("String", "REVENUECAT_API_KEY", "\"$revenueCatTestStoreKey\"")
      resValue("string", "app_name", "DEEP Dev")
    }
    create("staging") {
      dimension = "environment"
      applicationIdSuffix = ".staging"
      buildConfigField("String", "APP_ENV", "\"staging\"")
      buildConfigField("String", "API_BASE_URL", "\"$cloudRunApi\"")
      buildConfigField("String", "REVENUECAT_API_KEY", "\"\"")
      resValue("string", "app_name", "DEEP Staging")
    }
    create("pilot") {
      dimension = "environment"
      applicationIdSuffix = ".pilot"
      buildConfigField("String", "APP_ENV", "\"pilot\"")
      buildConfigField("String", "API_BASE_URL", "\"$cloudRunApi\"")
      buildConfigField("String", "REVENUECAT_API_KEY", "\"\"")
      resValue("string", "app_name", "DEEP Pilot")
    }
    create("prod") {
      dimension = "environment"
      buildConfigField("String", "APP_ENV", "\"prod\"")
      buildConfigField("String", "API_BASE_URL", "\"$cloudRunApi\"")
      buildConfigField("String", "REVENUECAT_API_KEY", "\"$revenueCatPlayKey\"")
      resValue("string", "app_name", "DEEP")
    }
  }

  signingConfigs {
    // Both halves, or neither: a keystore whose password isn't in this
    // build's environment (an ordinary `./gradlew` on the machine that holds
    // the key) gets the same debug fallback as no keystore at all.
    val password = providers.environmentVariable("DEEP_ANDROID_KEYSTORE_PASSWORD").orNull
      ?: keystore?.getProperty("storePassword")
    if (keystore != null && password != null) {
      create("release") {
        storeFile = rootProject.file(keystore.getProperty("storeFile"))
        storePassword = password
        keyAlias = keystore.getProperty("keyAlias")
        keyPassword = password
      }
    }
  }

  buildTypes {
    debug {
      isMinifyEnabled = false
    }
    release {
      isMinifyEnabled = true
      isShrinkResources = true
      proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
      signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
    }
  }

  buildFeatures {
    compose = true
    // Both are off by default in AGP 9 and must be opted into. buildConfig backs
    // APP_ENV and API_BASE_URL; resValues backs the per-flavor app_name, which is
    // how DEEP Dev and DEEP Staging tell themselves apart on the launcher.
    buildConfig = true
    resValues = true
  }

  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
  }

  packaging {
    resources.excludes += "/META-INF/{AL2.0,LGPL2.1}"
  }

  // The per-app language (API 33+) lists the locales DEEP ships: generated
  // from the values-xx folders, with res/resources.properties naming the
  // default folder's locale. That is what puts English and ไทย in the
  // system's per-app language settings beside the in-app picker.
  androidResources {
    generateLocaleConfig = true
  }
}

// AGP 9 has built-in Kotlin support, so kotlinOptions inside `android` is gone and
// this top-level block is where the compiler is configured. jvmTarget is inherited
// from android.compileOptions.targetCompatibility and must not be set again.
kotlin {
  compilerOptions {
    freeCompilerArgs.add("-Xjvm-default=all")
  }
}

// The Android twin of the "Check dev API host" build phase in the Xcode project.
//
// Same philosophy: fail at build time with the fix in the message, rather than
// install an app whose every request times out. The iOS phase catches a Dev build
// for a device still pointing at localhost. The equivalent mistakes here are a
// shipping flavor pointing at a dev host, and a dev flavor with no host at all.
// A typed task with declared inputs rather than a `doLast` closure. A closure in
// a Kotlin build script captures the script object itself, which the
// configuration cache cannot serialise; properties set at configuration time and
// read in a @TaskAction carry only the values.
abstract class CheckApiHosts : DefaultTask() {

  @get:Input
  abstract val devUrl: Property<String>

  @get:Input
  abstract val shippingUrl: Property<String>

  @TaskAction
  fun check() {
    val dev = devUrl.get()
    val shipping = shippingUrl.get()
    val problems = mutableListOf<String>()

    if (dev.removePrefix("http://").isEmpty()) {
      problems += "The dev flavor has no API host."
    }
    if (dev.contains("localhost") || dev.contains("127.0.0.1")) {
      problems +=
        "dev points at $dev, which neither the emulator nor a device can reach. " +
          "The emulator needs 10.0.2.2; a physical device needs this Mac's " +
          "address. Run ./scripts/dev-setup.sh from the repo root, then build again."
    }
    if (!shipping.startsWith("https://")) {
      problems +=
        "staging, pilot and prod point at $shipping, which is not https. A " +
          "shipping build must not use cleartext; only the dev flavor may."
    }

    if (problems.isNotEmpty()) {
      throw GradleException(
        "Build environment misconfigured:\n" + problems.joinToString("\n") { "  - $it" }
      )
    }
  }
}

val checkApiHosts = tasks.register<CheckApiHosts>("checkApiHosts") {
  group = "verification"
  description = "Fails if any flavor's API base URL is unusable for that environment."
  devUrl.set("http://$devApiHost")
  shippingUrl.set(cloudRunApi)
}

tasks.named("preBuild") { dependsOn(checkApiHosts) }

// The Dev flavor's network security config, generated so it always names the host
// the Dev build actually talks to.
//
// Cleartext is permitted per domain, and a raw IP is a domain like any other. The
// fixed entries cover the emulator's route, loopback and mDNS names. The configured
// devApiHost is added on top, because dev-setup.sh writes this Mac's LAN IP there
// and no checked-in allow-list can know that address. Left out, every request
// from that build is refused as cleartext, silently, before it leaves the device.
//
// Only the dev variants get this resource, and only the dev manifest points at it,
// so no shipping flavor can gain cleartext permission.
abstract class DevNetworkSecurityConfig : DefaultTask() {

  @get:Input
  abstract val apiHost: Property<String>

  @get:OutputDirectory
  abstract val outputDir: DirectoryProperty

  @TaskAction
  fun generate() {
    val host = apiHost.get()
    val fixed = listOf("10.0.2.2", "localhost", "127.0.0.1")
    // A .local host is already covered by the mDNS entry below.
    val extra = host.takeUnless { it in fixed || it.endsWith(".local") || it.isEmpty() }
    val domains = (fixed + listOfNotNull(extra)).joinToString("\n") { domain ->
      "    <domain includeSubdomains=\"false\">${domain.replace("&", "&amp;").replace("<", "&lt;")}</domain>"
    }

    val file = outputDir.get().file("xml/network_security_config.xml").asFile
    file.parentFile.mkdirs()
    file.writeText(
      """
      |<?xml version="1.0" encoding="utf-8"?>
      |<!--
      |  Generated by the dev*NetworkSecurityConfig tasks in app/build.gradle.kts.
      |  Edit deep.devApiHost in android/local.properties, not this file.
      |
      |  Cleartext is allowed only for the hosts a Dev build legitimately talks to:
      |  the emulator's route to this Mac (10.0.2.2), plain loopback, mDNS names on
      |  the local network, and the host this build was configured with.
      |
      |  Everything else stays https-only, even in Dev.
      |-->
      |<network-security-config>
      |  <domain-config cleartextTrafficPermitted="true">
      |$domains
      |    <!-- Bonjour / mDNS names, e.g. Terminox-MBP.local -->
      |    <domain includeSubdomains="true">local</domain>
      |  </domain-config>
      |</network-security-config>
      |
      """.trimMargin()
    )
  }
}

androidComponents {
  onVariants(selector().withFlavor("environment" to "dev")) { variant ->
    val generate =
      tasks.register<DevNetworkSecurityConfig>("${variant.name}NetworkSecurityConfig") {
        apiHost.set(devApiHostName)
      }
    variant.sources.res?.addGeneratedSourceDirectory(generate, DevNetworkSecurityConfig::outputDir)
  }
}

dependencies {
  // The pure-logic module: breath engine, garden growth, practice arithmetic,
  // the reminder schedule, continent ordering, and the token refresher. No
  // Android dependency, so its tests run on plain JUnit Platform in a second.
  implementation(project(":core:model"))

  implementation(platform(libs.androidx.compose.bom))

  implementation(libs.androidx.core.ktx)
  implementation(libs.androidx.core.splashscreen)
  implementation(libs.androidx.activity.compose)
  implementation(libs.androidx.navigation.compose)
  implementation(libs.androidx.lifecycle.runtime.ktx)
  implementation(libs.androidx.lifecycle.runtime.compose)
  // Process-wide foreground: the rewards sync re-pulls the garden and the
  // practice journal on every return to the app, not on every activity start.
  implementation(libs.androidx.lifecycle.process)

  implementation(libs.androidx.compose.ui)
  implementation(libs.androidx.compose.ui.graphics)
  implementation(libs.androidx.compose.foundation)
  implementation(libs.androidx.compose.material3)
  implementation(libs.androidx.compose.ui.tooling.preview)
  debugImplementation(libs.androidx.compose.ui.tooling)

  implementation(libs.okhttp)
  implementation(libs.okhttp.logging)
  implementation(libs.retrofit)
  implementation(libs.retrofit.serialization)
  implementation(libs.kotlinx.serialization.json)
  implementation(libs.kotlinx.coroutines.android)

  implementation(libs.androidx.datastore.preferences)

  // The home hero's looping video and DEEP Sound's audio share one player.
  implementation(libs.androidx.media3.exoplayer)
  // DEEP Sound: the session and service that keep audio playing in the
  // background, and the data source that streams it over our own OkHttp pool.
  implementation(libs.androidx.media3.session)
  implementation(libs.androidx.media3.datasource.okhttp)

  implementation(libs.coil.compose)
  implementation(libs.coil.network.okhttp)

  // DEEP Premium: RevenueCat over Play Billing, as RevenueCat over StoreKit on
  // iOS. Only RevenueCatSubscriptionStore touches it.
  implementation(libs.revenuecat.purchases)
}
