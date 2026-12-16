#pragma once

// Called on the capture thread, timestamps in monotonic milliseconds.
// Selection is a budget hint only. It never authorizes an action or network transfer.
struct FrameGate {
    long long last = -1;
    long long pending = -1;
    int selected = 0;

    bool offer(long long now, int motion, int difference, bool useful, bool urgent = false)
    {
        if (!useful) {
            pending = -1;
            return false;
        }
        if (last >= 0 && !urgent) {
            // Compare against the last selection so slow cumulative changes count.
            if (difference < 4) {
                pending = -1;
                return false;
            }
            if (pending < 0) pending = now;
            // First settled frame, or one preview per 500 ms during prolonged motion.
            if (now - last < 120 || (motion > 3 && now - pending < 500)) return false;
        }
        pending = -1;
        last = now;
        ++selected;
        return true;
    }
};
