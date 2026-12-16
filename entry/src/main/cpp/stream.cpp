#include <napi/native_api.h>
#include <multimedia/player_framework/native_avscreen_capture.h>
#include <multimedia/player_framework/native_avbuffer.h>
#include <native_buffer/native_buffer.h>
#include <atomic>
#include <chrono>
#include <mutex>
#include <condition_variable>
#include <thread>
#include <array>
#include <cstdlib>
#include "frame_gate.h"

namespace {
using namespace std::chrono;
OH_AVScreenCapture *stream = nullptr;
std::atomic<OH_AVScreenCapture*> owner {nullptr};
std::atomic<int> state {-1}, frames {0}, changes {0};
std::mutex frameLock;
std::array<int, 32 * 48> previous {};
std::array<int, 32 * 48> baseline {};
FrameGate gate;
std::atomic<int> candidates {0};
std::mutex life;
std::condition_variable wake;
bool stopping = false;
std::thread expiry;


void State(OH_AVScreenCapture *s, OH_AVScreenCaptureStateCode code, void *)
{
    if (s != owner) return;
    if (code == 0 || code == 9 || code == 12 || code == 14) state = 0;
    else if (code < 5 || code > 7) state = code;
}
void Error(OH_AVScreenCapture *s, int32_t code, void *)
{
    if (s == owner) state = -100 - std::abs(code);
}
// Sample directly on the callback thread. No video queue or pixel buffers in ArkTS.
void Frame(OH_AVScreenCapture *s, OH_AVBuffer *buf, OH_AVScreenCaptureBufferType type, int64_t, void *)
{
    if (s != owner || state != 0 || type != OH_SCREEN_CAPTURE_BUFFERTYPE_VIDEO) return;
    std::unique_lock<std::mutex> guard(frameLock, std::try_to_lock);
    if (!guard.owns_lock()) return;
    OH_NativeBuffer *b = OH_AVBuffer_GetNativeBuffer(buf);
    if (!b) return;
    OH_NativeBuffer_Config c {};
    OH_NativeBuffer_GetConfig(b, &c);
    void *addr = nullptr;
    if (c.width > 0 && c.height > 0 && c.stride >= c.width * 4 && OH_NativeBuffer_Map(b, &addr) == 0) {
        if (addr && s == owner && state == 0) {
            int changed = 0, difference = 0, low = 255, high = 0;
            for (int y = 0; y < 48; ++y) {
                auto row = static_cast<uint8_t*>(addr) + (y * c.height / 48) * c.stride;
                for (int x = 0; x < 32; ++x) {
                    auto p = row + (x * c.width / 32) * 4;
                    int lum = (p[0] + 2 * p[1] + p[2]) / 4;
                    int &last = previous[y * 32 + x];
                    changed += std::abs(lum - last) > 16;
                    if (y >= 3 && y < 46) {
                        difference += std::abs(lum - baseline[y * 32 + x]) > 16;
                        if (lum < low) low = lum;
                        if (lum > high) high = lum;
                    }
                    last = lum;
                }
            }
            if (changed > 40) ++changes;
            const auto now = duration_cast<milliseconds>(steady_clock::now().time_since_epoch()).count();
            if (gate.offer(now, changed, difference, high - low >= 30)) {
                baseline = previous;
                candidates = gate.selected;
            }
            ++frames;
        }
        OH_NativeBuffer_Unmap(b);
    }
    OH_NativeBuffer_Unreference(b);
}
void Close()
{
    {
        std::lock_guard<std::mutex> lock(life);
        stopping = true;
    }
    wake.notify_one();
    if (expiry.joinable()) expiry.join();
    owner = nullptr;
    if (stream) {
        OH_AVScreenCapture_StopScreenCapture(stream);
        OH_AVScreenCapture_Release(stream);
        stream = nullptr;
    }
    std::lock_guard<std::mutex> guard(frameLock);
    previous.fill(0);
    baseline.fill(0);
    gate = FrameGate {};
    candidates = 0;
    state = -1;
}
napi_value Value(napi_env env, int v)
{
    napi_value n;
    napi_create_int32(env, v, &n);
    return n;
}
}
napi_value StartVideo(napi_env env, napi_callback_info info)
{
    Close();
    frames = 0;
    changes = 0;
    state = -2;
    stream = OH_AVScreenCapture_Create();
    if (!stream) return Value(env, -3);
    owner = stream;
    OH_AVScreenCaptureConfig cfg {};
    cfg.captureMode = OH_CAPTURE_HOME_SCREEN;
    cfg.dataType = OH_ORIGINAL_STREAM;
    auto &video = cfg.videoInfo.videoCapInfo;
    video.videoFrameWidth = 360;
    video.videoFrameHeight = 720;
    video.videoSource = OH_VIDEO_SOURCE_SURFACE_RGBA;
    int rc = OH_AVScreenCapture_SetStateCallback(stream, State, nullptr);
    if (!rc) rc = OH_AVScreenCapture_SetErrorCallback(stream, Error, nullptr);
    if (!rc) rc = OH_AVScreenCapture_SetDataCallback(stream, Frame, nullptr);
    if (!rc) rc = OH_AVScreenCapture_Init(stream, cfg);
    if (!rc) rc = OH_AVScreenCapture_StartScreenCapture(stream);
    if (rc) Close();
    else {
        stopping = false;
        expiry = std::thread([] {
            std::unique_lock<std::mutex> lock(life);
            if (!wake.wait_for(lock, seconds(60), [] { return stopping; })) {
                owner = nullptr;
                OH_AVScreenCapture_StopScreenCapture(stream);
                state = -1;
            }
        });
        OH_AVScreenCapture_SetMaxVideoFrameRate(stream, 30);
    }
    return Value(env, rc);
}
napi_value VideoStat(napi_env env, napi_callback_info info)
{

    napi_value a;
    napi_create_array_with_length(env, 4, &a);
    napi_set_element(env, a, 0, Value(env, state));
    napi_set_element(env, a, 1, Value(env, frames));
    napi_set_element(env, a, 2, Value(env, changes));
    napi_set_element(env, a, 3, Value(env, candidates));
    return a;
}
napi_value StopVideo(napi_env env, napi_callback_info) { Close(); return Value(env, 0); }
void CleanupVideo(void *) { Close(); }

