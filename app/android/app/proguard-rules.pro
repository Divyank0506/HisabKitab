# Keep HisabKitab home widget receiver and plugin classes
-keep class com.example.money_manager.HisabKitabWidgetProvider { *; }
-keep class es.antonborri.home_widget.** { *; }

# Keep flutter_local_notifications and Gson models
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*
