# google_mlkit_text_recognition references the optional script modules below.
# Only the bundled Latin model is used, so R8 can ignore the missing classes.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**

# ML Kit finds its parts through the manifest: MlKitComponentDiscoveryService
# lists CommonComponentRegistrar, VisionCommonRegistrar and TextRegistrar as
# meta-data, and ComponentDiscovery creates each one by reflection with its
# no-argument constructor. firebase-components 16.1.0 only ships
# `-keep class * implements ComponentRegistrar` (class name, no members), and
# AGP 9 runs R8 in full mode, where that rule no longer keeps the default
# constructor. R8 removed the constructors, the registrars failed to load,
# MlKitContext had no SharedPrefManager, and text recognition crashed with a
# NullPointerException in the release build only. Keep just the constructors.
-keepclassmembers class * implements com.google.firebase.components.ComponentRegistrar {
    public <init>();
}
