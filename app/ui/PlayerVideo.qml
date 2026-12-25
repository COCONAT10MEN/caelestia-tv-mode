import QtQuick
import Quickshell.Io
import TvMpv

// The video itself: libmpv through the TvMpv module (player/, built on this machine).
// Kept in its own file so TV mode still loads if the module isn't built yet.
MpvItem {
    id: root

    // Left alone, libmpv tries every way of sharing frames with the graphics card before
    // the first one, holding the whole screen still for half a second. With only an
    // NVIDIA driver loaded there is one that works.
    // shortcut: other cards still try them all, name theirs once it's been timed on one.
    Component.onCompleted: {
        if (nvidia.text() !== "" && amd.text() === "" && intel.text() === "" && xe.text() === "")
            root.setProperty("gpu-hwdec-interop", "cuda");
    }

    readonly property list<QtObject> drivers: [
        FileView {
            id: nvidia

            path: "/proc/driver/nvidia/version"
            blockLoading: true
            printErrors: false
        },
        FileView {
            id: amd

            path: "/sys/module/amdgpu/refcnt"
            blockLoading: true
            printErrors: false
        },
        FileView {
            id: intel

            path: "/sys/module/i915/refcnt"
            blockLoading: true
            printErrors: false
        },
        FileView {
            id: xe

            path: "/sys/module/xe/refcnt"
            blockLoading: true
            printErrors: false
        }
    ]
}
