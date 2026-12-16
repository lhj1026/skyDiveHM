#include <chrono>
#include <napi/native_api.h>
#include <multimodalinput/oh_input_manager.h>
#include <window_manager/oh_window.h>

// WindowManager only dispatches to a window owned by this process. No global input API.
static napi_value Touch(napi_env env, napi_callback_info info)
{
    size_t count = 4;
    napi_value args[4];
    int32_t v[4] {};
    if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 4) {
        napi_throw_type_error(env, nullptr, "Expected window, phase, x and y");
        return nullptr;
    }
    for (int i = 0; i < 4; ++i) {
        if (napi_get_value_int32(env, args[i], &v[i]) != napi_ok || v[i] < 0) {
            napi_throw_range_error(env, nullptr, "Invalid touch argument");
            return nullptr;
        }
    }
    auto *event = OH_Input_CreateTouchEvent();
    if (!event) {
        napi_throw_error(env, nullptr, "Cannot allocate touch event");
        return nullptr;
    }
    using namespace std::chrono;
    OH_Input_SetTouchEventAction(event, v[1]);
    OH_Input_SetTouchEventFingerId(event, 0);
    OH_Input_SetTouchEventWindowId(event, v[0]);
    OH_Input_SetTouchEventDisplayX(event, v[2]);
    OH_Input_SetTouchEventDisplayY(event, v[3]);
    OH_Input_SetTouchEventActionTime(event, duration_cast<microseconds>(steady_clock::now().time_since_epoch()).count());
    int32_t code = OH_WindowManager_InjectTouchEvent(v[0], event, v[2], v[3]);
    OH_Input_DestroyTouchEvent(&event);
    napi_value out;
    napi_create_int32(env, code, &out);
    return out;
}

napi_value StartVideo(napi_env, napi_callback_info);
napi_value VideoStat(napi_env, napi_callback_info);
napi_value StopVideo(napi_env, napi_callback_info);
void CleanupVideo(void *);
static napi_value Init(napi_env env, napi_value exports)
{
    napi_property_descriptor desc = {"touch", nullptr, Touch, nullptr, nullptr, nullptr, napi_default, nullptr};
    napi_define_properties(env, exports, 1, &desc);
    napi_property_descriptor video[] = {
        {"startVideo", nullptr, StartVideo, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"videoStat", nullptr, VideoStat, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"stopVideo", nullptr, StopVideo, nullptr, nullptr, nullptr, napi_default, nullptr}
    };
    napi_define_properties(env, exports, 3, video);
    napi_add_env_cleanup_hook(env, CleanupVideo, nullptr);
    return exports;
}

static napi_module module = {1, 0, nullptr, Init, "skytouch", nullptr, {nullptr}};
extern "C" __attribute__((constructor)) void RegisterSkyTouch() { napi_module_register(&module); }
