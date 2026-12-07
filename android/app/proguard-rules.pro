# WorkManager 2.7 (pulled in by a plugin) ships Room 2.2.5, which lacks keep
# rules for R8 full mode: WorkDatabase_Impl's constructor is removed and the
# release app crashes at startup ("Failed to create an instance of WorkDatabase").
-keep class * extends androidx.room.RoomDatabase { <init>(); }
