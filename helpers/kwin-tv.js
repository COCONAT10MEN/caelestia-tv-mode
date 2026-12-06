// Caelestia TV Mode: asks TV mode (helpers/windows.py, over D-Bus) about each new
// window. Windows TV mode launched go to the TV; the TV's screen is TV mode's while it
// is open, so other windows that open there are moved to another screen, and Steam's
// library window popping up during a TV game is tucked away. Unloaded when TV mode exits.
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

function otherThan(name) {
    const screens = workspace.screens;
    for (let i = 0; i < screens.length; i++) {
        if (screens[i].name !== name)
            return screens[i];
    }
    return null;
}

// mode: 0 leave the size alone, 1 fullscreen, 2 maximized, 3 minimize (move ignored),
// 4 off the TV (to another screen).
function place(method, w) {
    if (!w || !(w.normalWindow || w.dialog) || w.specialWindow)
        return;
    callDBus(SERVICE, PATH, IFACE, method, String(w.internalId), w.pid || 0,
        String(w.resourceClass || ""), String(w.caption || ""), String(w.output ? w.output.name : ""),
        function (move, outputName, mode) {
            if (mode === 3) {
                if (w.minimizable)
                    w.minimized = true;
                return;
            }
            if (mode === 4) {
                const away = otherThan(outputName);
                if (away && w.output && w.output.name === outputName)
                    workspace.sendClientToScreen(w, away);
                return;
            }
            if (!move)
                return;
            const out = outputNamed(outputName);
            if (out && w.output !== out)
                workspace.sendClientToScreen(w, out);
            if (w.minimized)
                w.minimized = false;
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
