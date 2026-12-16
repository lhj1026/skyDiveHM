#include "../entry/src/main/cpp/frame_gate.h"

// Synthetic 30 FPS trace. Host test has no capture, compression or network calls.
extern "C" __declspec(dllexport) int replay(int scenario, int frames) {
    FrameGate gate;
    int change = 0;
    for (int i = 0; i < frames; ++i) {
        int motion = 0;
        if (scenario == 1) motion = 900;
        if (scenario == 2 && i % 30 == 15) motion = 5;
        if (scenario == 3) motion = 1;
        if (scenario == 4 && i % 30 < 9) motion = 600;
        if (motion > 1) change = motion;
        if (gate.offer(i * 1000LL / 30, motion, change, scenario != 5)) change = 0;
    }
    return gate.selected;
}
