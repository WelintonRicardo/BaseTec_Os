import java.io.StringReader
import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
    id("dev.flutter.flutter-gradle-plugin")
}

// Avisos push (FCM): só liga se o arquivo google-services.json estiver em
// android/app/ (baixado do console do Firebase). Sem ele o app compila igual,
// só que sem push no Android.
if (file("google-services.json").exists()) {
    apply(plugin = "com.google.gms.google-services")
}

// Assinatura de produção: lida de android/key.properties (arquivo que fica
// SÓ no seu computador; nunca vai para o chat nem para o repositório).
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    // Aceita UTF-8 e também UTF-16 (o PowerShell antigo grava assim com ">").
    val bytes = keystorePropertiesFile.readBytes()
    val conteudo =
        if (bytes.size >= 2 && bytes[0] == 0xFF.toByte() && bytes[1] == 0xFE.toByte())
            String(bytes, Charsets.UTF_16LE)
        else
            String(bytes, Charsets.UTF_8)
    keystoreProperties.load(StringReader(conteudo.replace("\uFEFF", "")))
}

fun chave(nome: String): String =
    keystoreProperties.getProperty(nome)?.trim()
        ?: throw GradleException(
            "android/key.properties: falta a linha '$nome=...'. " +
                "Use exatamente: storePassword, keyPassword, keyAlias, storeFile."
        )

android {
    namespace = "com.basetec.basetec_os"

    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    defaultConfig {
        applicationId = "com.basetec.basetec_os"

        minSdk = flutter.minSdkVersion
        targetSdk = 36

        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    compileOptions {
        // Alguns pacotes (ex.: ota_update) exigem desugaring das bibliotecas Java.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        if (keystorePropertiesFile.exists()) {
            create("release") {
                keyAlias = chave("keyAlias")
                keyPassword = chave("keyPassword")
                storeFile = file(chave("storeFile"))
                storePassword = chave("storePassword")
            }
        }
    }

    buildTypes {
        release {

            // Com key.properties usa a chave de produção; sem ele cai na chave
            // de depuração (o publicar.ps1 se recusa a publicar assim).
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release")
            else
                signingConfigs.getByName("debug")

            isMinifyEnabled = false
            isShrinkResources = false
        }
    }

    packaging {
        resources {
            excludes += "/META-INF/{AL2.0,LGPL2.1}"
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
