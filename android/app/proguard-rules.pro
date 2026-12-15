# 릴리스 빌드(R8 축소)에서 ML Kit 문서 스캐너가 NullPointerException으로 실패해
# 일반 카메라로 대체되던 문제(2026-12-15) → ML Kit / Play 서비스 ML Kit 내부 클래스를 보존.
-keep class com.google.mlkit.** { *; }
-keep class com.google.android.gms.internal.mlkit_** { *; }
-keep class com.google.android.gms.common.internal.** { *; }
-keep class com.google_mlkit_document_scanner.** { *; }
-keep class com.google_mlkit_commons.** { *; }
-dontwarn com.google.mlkit.**
-dontwarn com.google.android.gms.internal.mlkit_**
