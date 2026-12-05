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

function onAdded(w) {
    if (!w || !(w.normalWindow || w.dialog) || w.specialWindow)
        return;
    callDBus(SERVICE, PATH, IFACE, "Place", String(w.internalId), w.pid || 0,
        String(w.resourceClass || ""), String(w.caption || ""),
        function (move, outputName, fullscreen) {
            if (!move)
                return;
            const out = outputNamed(outputName);
            if (out && w.output !== out)
                workspace.sendClientToScreen(w, out);
            if (fullscreen && w.fullScreenable)
                w.fullScreen = true;
            workspace.activeWindow = w;
        });
}

function onRemoved(w) {
    if (w)
        callDBus(SERVICE, PATH, IFACE, "Closed", String(w.internalId));
}

workspace.windowAdded.connect(onAdded);
workspace.windowRemoved.connect(onRemoved);
