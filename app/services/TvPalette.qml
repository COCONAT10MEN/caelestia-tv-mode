import QtQuick

// A Material 3 palette in the names Caelestia uses (m3primary, m3onSurface ...).
// `colours` is a scheme's colour map (hex strings without "#", as in scheme.json);
// every colour eases to its new value while `animate` is on, so a palette change is a soft fade.
Item {
    id: root

    // Fade between palettes (off for the plain desktop scheme, which should land at once).
    property bool animate: true
    visible: false

    property var colours: ({})
    property int fadeMs: 600

    function pick(name: string, fallback: string): color {
        const v = root.colours ? root.colours[name] : undefined;
        return v ? "#" + String(v).replace(/^#/, "") : fallback;
    }

    property color m3primary: pick("primary", "#b9c5ff")
    property color m3onPrimary: pick("onPrimary", "#1f2a60")
    property color m3primaryContainer: pick("primaryContainer", "#36437a")
    property color m3onPrimaryContainer: pick("onPrimaryContainer", "#dde1ff")
    property color m3secondary: pick("secondary", "#c3c5dd")
    property color m3onSecondary: pick("onSecondary", "#2c2f42")
    property color m3secondaryContainer: pick("secondaryContainer", "#434659")
    property color m3onSecondaryContainer: pick("onSecondaryContainer", "#dfe1f9")
    property color m3tertiary: pick("tertiary", "#e5bad8")
    property color m3onTertiary: pick("onTertiary", "#44263e")
    property color m3tertiaryContainer: pick("tertiaryContainer", "#5d3c55")
    property color m3onTertiaryContainer: pick("onTertiaryContainer", "#ffd7f2")
    property color m3error: pick("error", "#ffb4ab")
    property color m3onError: pick("onError", "#690005")
    property color m3errorContainer: pick("errorContainer", "#93000a")
    property color m3onErrorContainer: pick("onErrorContainer", "#ffdad6")
    property color m3surface: pick("surface", "#121318")
    property color m3onSurface: pick("onSurface", "#e4e1e9")
    property color m3surfaceVariant: pick("surfaceVariant", "#46464f")
    property color m3onSurfaceVariant: pick("onSurfaceVariant", "#c6c5d0")
    property color m3surfaceDim: pick("surfaceDim", "#121318")
    property color m3surfaceBright: pick("surfaceBright", "#38393f")
    property color m3surfaceContainerLowest: pick("surfaceContainerLowest", "#0d0e13")
    property color m3surfaceContainerLow: pick("surfaceContainerLow", "#1a1b21")
    property color m3surfaceContainer: pick("surfaceContainer", "#1f1f25")
    property color m3surfaceContainerHigh: pick("surfaceContainerHigh", "#292a2f")
    property color m3surfaceContainerHighest: pick("surfaceContainerHighest", "#34343a")
    property color m3outline: pick("outline", "#90909a")
    property color m3outlineVariant: pick("outlineVariant", "#46464f")
    property color m3inverseSurface: pick("inverseSurface", "#e4e1e9")
    property color m3inverseOnSurface: pick("inverseOnSurface", "#303036")
    property color m3inversePrimary: pick("inversePrimary", "#4e5a91")
    property color m3shadow: pick("shadow", "#000000")
    property color m3scrim: pick("scrim", "#000000")
    property color m3background: pick("background", "#121318")
    property color m3onBackground: pick("onBackground", "#e4e1e9")

    Behavior on m3primary { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onPrimary { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3primaryContainer { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onPrimaryContainer { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3secondary { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onSecondary { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3secondaryContainer { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onSecondaryContainer { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3tertiary { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onTertiary { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3tertiaryContainer { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onTertiaryContainer { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3error { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3errorContainer { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onErrorContainer { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onError { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3surface { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onSurface { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3surfaceVariant { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onSurfaceVariant { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3surfaceDim { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3surfaceBright { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3surfaceContainerLowest { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3surfaceContainerLow { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3surfaceContainer { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3surfaceContainerHigh { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3surfaceContainerHighest { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3outline { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3outlineVariant { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3inverseSurface { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3inverseOnSurface { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3inversePrimary { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3shadow { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3scrim { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3background { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
    Behavior on m3onBackground { enabled: root.animate; ColorAnimation { duration: root.fadeMs; easing.type: Easing.InOutCubic } }
}
