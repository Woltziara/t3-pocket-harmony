#include <napi/native_api.h>
#include <native_window/external_window.h>
#include <multimedia/player_framework/native_avcodec_videodecoder.h>
#include <multimedia/player_framework/native_avcapability.h>
#include <multimedia/player_framework/native_avbuffer.h>
#include <algorithm>
#include <chrono>
#include <cstdlib>
#include <cstring>
#include <memory>
#include <unordered_map>

namespace {
constexpr const char *MIME = "video/avc";

class Decoder {
public:
    OHNativeWindow *window = nullptr;
    OH_AVCodec *codec = nullptr;
    int32_t width = 0;
    int32_t height = 0;
    int32_t frames = 0;
    bool started = false;

    ~Decoder()
    {
        if (codec) {
            if (started) OH_VideoDecoder_Stop(codec);
            OH_VideoDecoder_Destroy(codec);
        }
        if (window) OH_NativeWindow_DestroyNativeWindow(window);
    }

    int Open(uint64_t id, int32_t w, int32_t h)
    {
        if (OH_NativeWindow_CreateNativeWindowFromSurfaceId(id, &window) != 0 || !window) return -1;
        codec = OH_VideoDecoder_CreateByMime(MIME);
        if (!codec) return -2;
        auto fmt = OH_AVFormat_CreateVideoFormat(MIME, w, h);
        if (!fmt) return -3;
        OH_AVFormat_SetIntValue(fmt, OH_MD_KEY_ENABLE_SYNC_MODE, 1);
        OH_AVFormat_SetIntValue(fmt, OH_MD_KEY_VIDEO_ENABLE_LOW_LATENCY, 1);
        auto result = OH_VideoDecoder_Configure(codec, fmt);
        OH_AVFormat_Destroy(fmt);
        if (result != AV_ERR_OK) return -4;
        if (OH_VideoDecoder_SetSurface(codec, window) != AV_ERR_OK) return -5;
        if (OH_VideoDecoder_Prepare(codec) != AV_ERR_OK) return -6;
        if (OH_VideoDecoder_Start(codec) != AV_ERR_OK) return -7;
        started = true;
        width = w;
        height = h;
        return 1;
    }

    // Poll only with zero timeout. ArkTS retains pending input if no slot is available.
    int Push(uint8_t *data, size_t length, int32_t kind)
    {
        uint32_t index = 0;
        auto result = OH_VideoDecoder_QueryInputBuffer(codec, &index, 0);
        if (result == AV_ERR_TRY_AGAIN_LATER) return 0;
        if (result != AV_ERR_OK) return -8;
        auto input = OH_VideoDecoder_GetInputBuffer(codec, index);
        auto target = input ? OH_AVBuffer_GetAddr(input) : nullptr;
        if (!target || OH_AVBuffer_GetCapacity(input) < static_cast<int32_t>(length)) return -9;
        std::memcpy(target, data, length);
        OH_AVCodecBufferAttr attr{};
        attr.pts = std::chrono::duration_cast<std::chrono::microseconds>(
            std::chrono::steady_clock::now().time_since_epoch()).count();
        attr.size = static_cast<int32_t>(length);
        if (kind == 1) attr.flags = AVCODEC_BUFFER_FLAGS_CODEC_DATA;
        if (kind == 2) attr.flags = AVCODEC_BUFFER_FLAGS_SYNC_FRAME;
        if (OH_AVBuffer_SetBufferAttr(input, &attr) != AV_ERR_OK ||
            OH_VideoDecoder_PushInputBuffer(codec, index) != AV_ERR_OK) return -10;
        return 1;
    }

    int Poll()
    {
        for (int i = 0; i < 8; ++i) {
            uint32_t index = 0;
            auto result = OH_VideoDecoder_QueryOutputBuffer(codec, &index, 0);
            if (result == AV_ERR_TRY_AGAIN_LATER) break;
            if (result == AV_ERR_STREAM_CHANGED || (result == AV_ERR_OK && !frames)) {
                auto fmt = OH_VideoDecoder_GetOutputDescription(codec);
                if (fmt) {
                    OH_AVFormat_GetIntValue(fmt, OH_MD_KEY_VIDEO_PIC_WIDTH, &width);
                    OH_AVFormat_GetIntValue(fmt, OH_MD_KEY_VIDEO_PIC_HEIGHT, &height);
                    OH_AVFormat_Destroy(fmt);
                }
                if (result == AV_ERR_STREAM_CHANGED) continue;
            }
            if (result != AV_ERR_OK) return -11;
            if (OH_VideoDecoder_RenderOutputBuffer(codec, index) != AV_ERR_OK) return -12;
            ++frames;
        }
        return frames;
    }
};

// A disappearing viewer cannot close the next viewer's decoder. Calls stay on the ArkUI thread.
thread_local std::unordered_map<uint32_t, std::unique_ptr<Decoder>> sessions;
thread_local uint32_t serial = 0;

napi_value Number(napi_env env, int32_t value)
{
    napi_value number = nullptr;
    napi_create_int32(env, value, &number);
    return number;
}

napi_value Open(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3];
    char id[32] = {};
    int32_t w = 0, h = 0;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != 3 ||
        napi_get_value_string_utf8(env, args[0], id, sizeof(id), nullptr) != napi_ok ||
        napi_get_value_int32(env, args[1], &w) != napi_ok || napi_get_value_int32(env, args[2], &h) != napi_ok ||
        w <= 0 || h <= 0 || w > 8192 || h > 8192 || sessions.size() >= 4) return Number(env, -1);
    auto stream = std::make_unique<Decoder>();
    int status = stream->Open(std::strtoull(id, nullptr, 10), w, h);
    if (status < 0) return Number(env, status);
    serial = serial >= INT32_MAX ? 1 : serial + 1;
    sessions.emplace(serial, std::move(stream));
    return Number(env, serial);
}

napi_value Push(napi_env env, napi_callback_info info)
{
    size_t argc = 3;
    napi_value args[3];
    uint32_t id = 0;
    int32_t tag = 0;
    napi_typedarray_type type;
    void *data = nullptr;
    size_t length = 0;
    if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc != 3 ||
        napi_get_value_uint32(env, args[0], &id) != napi_ok ||
        napi_get_typedarray_info(env, args[1], &type, &length, &data, nullptr, nullptr) != napi_ok ||
        type != napi_uint8_array || !data || length == 0 || length > 8*1024*1024 ||
        napi_get_value_int32(env, args[2], &tag) != napi_ok || !sessions.count(id)) return Number(env, -1);
    return Number(env, sessions.at(id)->Push(static_cast<uint8_t *>(data), length, tag));
}

uint32_t Handle(napi_env env, napi_callback_info info)
{
    size_t argc = 1;
    napi_value arg;
    uint32_t id = 0;
    if (napi_get_cb_info(env, info, &argc, &arg, nullptr, nullptr) == napi_ok && argc == 1)
        napi_get_value_uint32(env, arg, &id);
    return id;
}

napi_value Poll(napi_env env, napi_callback_info info)
{
    auto iter = sessions.find(Handle(env, info));
    napi_value values;
    napi_create_array(env, &values);
    if (iter != sessions.end()) {
        auto &stream = *iter->second;
        napi_set_element(env, values, 0, Number(env, stream.Poll()));
        napi_set_element(env, values, 1, Number(env, stream.width));
        napi_set_element(env, values, 2, Number(env, stream.height));
    }
    return values;
}

napi_value Close(napi_env env, napi_callback_info info)
{
    sessions.erase(Handle(env, info));
    napi_value value;
    napi_get_undefined(env, &value);
    return value;
}

napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor properties[] = {
        {"open", nullptr, Open, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"push", nullptr, Push, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"poll", nullptr, Poll, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"close", nullptr, Close, nullptr, nullptr, nullptr, napi_default, nullptr}
    };
    napi_define_properties(env, exports, 4, properties);
    return exports;
}

napi_module module = {1, 0, nullptr, Init, "devicestream", nullptr, {0}};
__attribute__((constructor)) void Register() { napi_module_register(&module); }
} // namespace
