# WorkManager 2.7 (pulled in by a plugin) ships Room 2.2.5, which lacks keep
# rules for R8 full mode: WorkDatabase_Impl's constructor is removed and the
# release app crashes at startup ("Failed to create an instance of WorkDatabase").
-keep class * extends androidx.room.RoomDatabase { <init>(); }

# Native engine (libaveditor_engine) calls these by name via JNI GetMethodID.
# R8 sees no Kotlin caller and strips them → release crashes on the first
# preview frame (debug builds are not minified, so it never shows there).
-keepclassmembers class com.smartcompany.aveditor.nativevideo.EngineNative {
    void nativeOnFrame(long, int, float, java.lang.String);
    void nativeOnExportProgress(double);
}
