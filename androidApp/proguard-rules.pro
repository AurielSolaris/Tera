# PDFBox's optional JPEG 2000 renderer is outside the text extraction path.
-dontwarn com.gemalto.jp2.JP2Decoder

# Keep the JNI entry point's class and native method names.
-keepclasseswithmembernames class tera.android.PngImages {
    native <methods>;
}
