import QtQuick
import Quickshell.Io
import TvMpv
import qs.services

// The video itself: libmpv through the TvMpv module (player/, built on this machine).
// Kept in its own file so TV mode still loads if the module isn't built yet.
MpvItem {
    id: root

    // Left alone, libmpv tries every way of sharing frames with the graphics card before
    // the first one, holding the whole screen still for half a second. With only an
    // NVIDIA driver loaded there is one that works.
    // shortcut: other cards still try them all, name theirs once it's been timed on one.
    Component.onCompleted: {
        // Made for an old laptop: links at 1080p, in what its graphics chip can decode
        // where there's a choice, and less kept in memory.
        if (Os.enabled) {
            root.setProperty("ytdl-format", "bestvideo[height<=1080][vcodec^=avc1]+bestaudio/bestvideo[height<=1080]+bestaudio/best");
            root.setProperty("demuxer-max-bytes", "96MiB");
        }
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
