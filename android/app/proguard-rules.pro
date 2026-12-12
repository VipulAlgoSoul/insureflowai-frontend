# Release shrinking (R8) rules.
#
# google_mlkit_text_recognition references the optional Chinese, Devanagari,
# Japanese and Korean recognisers. The app only bundles the Latin one (OCR of
# Indian policy documents in English), so those classes are absent on purpose.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
