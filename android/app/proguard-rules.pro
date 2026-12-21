# Keep Void Singularity native classes
-keep class com.tw1st.void_singularity.** { *; }

# Keep youtubedl-android & full runtime dependency chain (prevents R8 NoClassDefFoundError)
-keep class com.yausername.** { *; }
-keep class com.fasterxml.jackson.** { *; }
-keep class org.apache.commons.** { *; }
-keep class okhttp3.** { *; }
-keep class okio.** { *; }
-keep class kotlin.Metadata { *; }
-dontwarn com.yausername.**
-dontwarn com.fasterxml.jackson.**
-dontwarn org.apache.commons.**
-dontwarn okhttp3.**
-dontwarn okio.**
-dontwarn org.codehaus.mojo.**
-dontwarn javax.xml.**
-dontwarn java.awt.**
