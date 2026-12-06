// Caelestia TV Mode: asks TV mode (helpers/windows.py, over D-Bus) about each new
// window. Only windows TV mode itself just launched are moved to the TV; everything
// else is left exactly where it is. Unloaded when TV mode exits.
const SERVICE = "%SERVICE%";
const PATH = "/org/caelestia/TvMode";
const IFACE = "org.caelestia.TvMode";

function outputNamed(name) {
    const screens = workspace.screens;
    for (let i = 0; i < screens.length; i++) {
        if (screens[i].name === name)
            return screens[i];
    }
    return null;
}

// mode: 0 leave the size alone, 1 fullscreen, 2 maximized.
function place(method, w) {
    if (!w || !(w.normalWindow || w.dialog) || w.specialWindow)
        return;
    callDBus(SERVICE, PATH, IFACE, method, String(w.internalId), w.pid || 0,
        String(w.resourceClass || ""), String(w.caption || ""),
        function (move, outputName, mode) {
            if (!move)
                return;
            const out = outputNamed(outputName);
            if (out && w.output !== out)
                workspace.sendClientToScreen(w, out);
            if (w.minimized)
                w.minimized = false;
            // Above TV mode and everything else until it closes.
            if (mode === 0)
                w.keepAbove = true;
            if (mode === 1 && w.fullScreenable)
                w.fullScreen = true;
            else if (mode === 2 && w.maximizable)
                w.setMaximize(true, true);
            workspace.activeWindow = w;
        });
}

function onAdded(w) {
    place("Place", w);
}

// A window that already existed, brought forward by what TV mode just started
// (Steam showing its Downloads page, say).
function onActivated(w) {
    if (w)
        place("Activated", w);
}

function onRemoved(w) {
    if (w)
        callDBus(SERVICE, PATH, IFACE, "Closed", String(w.internalId));
}

workspace.windowAdded.connect(onAdded);
workspace.windowActivated.connect(onActivated);
workspace.windowRemoved.connect(onRemoved);
