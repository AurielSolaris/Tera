#include <android/bitmap.h>
#include <android/data_space.h>
#include <android/imagedecoder.h>
#include <jni.h>

#include <algorithm>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <memory>

namespace {

constexpr size_t kMaxInputBytes = 32 * 1024 * 1024;
constexpr uint64_t kMaxSourcePixels = 120'000'000;
constexpr uint64_t kMaxPixels = 24'000'000;
constexpr size_t kMaxPngBytes = kMaxPixels * 4 + 1024 * 1024;

struct Free {
    void operator()(void* pointer) const { std::free(pointer); }
};

using Buffer = std::unique_ptr<uint8_t, Free>;
using Decoder = std::unique_ptr<AImageDecoder, decltype(&AImageDecoder_delete)>;

struct PngOutput {
    Buffer bytes;
    size_t length = 0;
    size_t capacity = 0;
};

bool writePng(void* context, const void* data, size_t length) {
    auto& output = *static_cast<PngOutput*>(context);
    if (length == 0) return true;
    if (length > kMaxPngBytes - output.length) return false;
    const size_t required = output.length + length;
    if (required > output.capacity) {
        const size_t capacity = std::min(kMaxPngBytes, std::max(required, output.capacity * 2));
        auto* resized = static_cast<uint8_t*>(std::realloc(output.bytes.get(), capacity));
        if (resized == nullptr) return false;
        output.bytes.release();
        output.bytes.reset(resized);
        output.capacity = capacity;
    }
    std::memcpy(output.bytes.get() + output.length, data, length);
    output.length = required;
    return true;
}

jbyteArray fail(JNIEnv* env, const char* message) {
    if (!env->ExceptionCheck()) {
        jclass error = env->FindClass("java/io/IOException");
        if (error != nullptr) env->ThrowNew(error, message);
    }
    return nullptr;
}

PngOutput convert(JNIEnv* env, const uint8_t* source, size_t length, jint maxEdge) {
    AImageDecoder* rawDecoder = nullptr;
    if (AImageDecoder_createFromBuffer(source, length, &rawDecoder) != ANDROID_IMAGE_DECODER_SUCCESS) {
        fail(env, "Unsupported or unreadable image.");
        return {};
    }
    Decoder decoder(rawDecoder, AImageDecoder_delete);
    const auto* header = AImageDecoder_getHeaderInfo(decoder.get());
    auto width = AImageDecoderHeaderInfo_getWidth(header);
    auto height = AImageDecoderHeaderInfo_getHeight(header);
    if (width <= 0 || height <= 0) {
        fail(env, "Image dimensions are invalid.");
        return {};
    }

    if (static_cast<uint64_t>(width) * height > kMaxSourcePixels) {
        fail(env, "Source image exceeds 120 megapixels.");
        return {};
    }
    const auto largest = std::max(width, height);
    const bool resize = maxEdge > 0 && largest > maxEdge;
    if (resize) {
        const auto scale = [largest, maxEdge](int32_t edge) {
            return static_cast<int32_t>(std::max<int64_t>(1, (int64_t{edge} * maxEdge + largest / 2) / largest));
        };
        width = scale(width);
        height = scale(height);
        if (AImageDecoder_setTargetSize(decoder.get(), width, height) != ANDROID_IMAGE_DECODER_SUCCESS) {
            fail(env, "Could not resize the image.");
            return {};
        }
    }
    if (static_cast<uint64_t>(width) * height > kMaxPixels) {
        fail(env, "Image exceeds the 24-megapixel PNG limit.");
        return {};
    }

    // Scaling translucent pixels requires premultiplied alpha in Android's decoder.
    if (AImageDecoder_setAndroidBitmapFormat(decoder.get(), ANDROID_BITMAP_FORMAT_RGBA_8888)
            != ANDROID_IMAGE_DECODER_SUCCESS ||
        AImageDecoder_setDataSpace(decoder.get(), ADATASPACE_SRGB) != ANDROID_IMAGE_DECODER_SUCCESS ||
        (!resize && AImageDecoder_setUnpremultipliedRequired(decoder.get(), true)
            != ANDROID_IMAGE_DECODER_SUCCESS)) {
        fail(env, "Could not prepare the image for PNG encoding.");
        return {};
    }

    const size_t stride = static_cast<size_t>(width) * 4;
    const size_t pixelBytes = stride * height;
    Buffer pixels(static_cast<uint8_t*>(std::malloc(pixelBytes)));
    if (!pixels) {
        fail(env, "Could not allocate memory for this image.");
        return {};
    }
    if (AImageDecoder_decodeImage(decoder.get(), pixels.get(), stride, pixelBytes)
            != ANDROID_IMAGE_DECODER_SUCCESS) {
        fail(env, "Image data is invalid or incomplete.");
        return {};
    }
    decoder.reset();

    AndroidBitmapInfo info{
        static_cast<uint32_t>(width),
        static_cast<uint32_t>(height),
        static_cast<uint32_t>(stride),
        ANDROID_BITMAP_FORMAT_RGBA_8888,
        resize ? ANDROID_BITMAP_FLAGS_ALPHA_PREMUL : ANDROID_BITMAP_FLAGS_ALPHA_UNPREMUL,
    };
    PngOutput output;
    if (AndroidBitmap_compress(&info, ADATASPACE_SRGB, pixels.get(), ANDROID_BITMAP_COMPRESS_FORMAT_PNG,
                              100, &output, writePng) != ANDROID_BITMAP_RESULT_SUCCESS || output.length == 0) {
        fail(env, "Could not encode the image as PNG.");
        return {};
    }
    return output;
}

}  // namespace

extern "C" JNIEXPORT jbyteArray JNICALL
Java_tera_android_PngImages_encodeNative(JNIEnv* env, jobject, jbyteArray source, jint maxEdge) {
    if (source == nullptr || maxEdge < 0) return fail(env, "Invalid image input.");
    const auto length = env->GetArrayLength(source);
    if (length <= 0 || static_cast<size_t>(length) > kMaxInputBytes) {
        return fail(env, "Select an image between 1 byte and 32 MiB.");
    }

    Buffer input(static_cast<uint8_t*>(std::malloc(length)));
    if (!input) return fail(env, "Could not allocate memory for this image.");
    env->GetByteArrayRegion(source, 0, length, reinterpret_cast<jbyte*>(input.get()));
    if (env->ExceptionCheck()) return nullptr;

    PngOutput output = convert(env, input.get(), length, maxEdge);
    input.reset();
    if (env->ExceptionCheck()) return nullptr;
    const auto pngLength = static_cast<jsize>(output.length);
    jbyteArray png = env->NewByteArray(pngLength);
    if (png == nullptr) return nullptr;
    env->SetByteArrayRegion(png, 0, pngLength, reinterpret_cast<const jbyte*>(output.bytes.get()));
    return env->ExceptionCheck() ? nullptr : png;
}
