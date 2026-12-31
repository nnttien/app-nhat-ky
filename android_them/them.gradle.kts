
// ---- Phần thêm của MyMy ----
android {
    compileSdk = 37
    compileOptions { isCoreLibraryDesugaringEnabled = true }
    val store = System.getenv("MYMY_KEYSTORE")
    if (!store.isNullOrEmpty()) {
        signingConfigs {
            create("mymy") {
                storeFile = file(store)
                storePassword = System.getenv("MYMY_KEY_PASSWORD")
                keyAlias = "mymy"
                keyPassword = System.getenv("MYMY_KEY_PASSWORD")
            }
        }
    }
    buildTypes {
        getByName("release") {
            if (!store.isNullOrEmpty()) signingConfig = signingConfigs.getByName("mymy")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}
