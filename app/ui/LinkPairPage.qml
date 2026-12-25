import QtQuick
import qs.services
import qs.components

// "Connect a phone": a QR code to point its camera at, or the address and six numbers to
// type. When a phone has used the code, the panel says so by itself.
LinkPanel {
    id: root

    property var device: null
    // The code on screen (it stays while its successor is on its way).
    property var code: null
    // Seconds without a code.
    property int waited: 0
    // It was typed wrong too often: a new one only when asked for.
    property bool dead: false
    readonly property string address: (root.code?.urls?.[0] ?? "").replace(/\/$/, "")
    property int secs: 0

    title: qsTr("Connect a phone")
    hints: root.device ? [] : (root.dead ? [{ button: "accept", label: qsTr("New code") }] : []).concat([{ button: "back", label: qsTr("Close") }])

    Component.onCompleted: {
        Link.paired = null;
        root.ask();
    }
    Component.onDestruction: if (!root.device) Link.send({ t: "pairStop" })

    function ask(): void {
        Link.send({ t: "pair" });
    }

    // (It may be starting still, or a code may have run out: asked again.)
    function tick(): void {
        const until = root.code?.until ?? 0;
        root.waited = root.code ? 0 : root.waited + 1;
        root.secs = until ? Math.max(0, Math.round((until > 1e12 ? until / 1000 : until) - Date.now() / 1000)) : 0;
        if (!root.device && !root.dead && (!root.code || until && root.secs === 0))
            root.ask();
    }

    function nav(a: string): bool {
        if (a === "back" || a === "accept" && root.device)
            root.closed();
        else if (a === "accept" && root.dead)
            root.ask();
        return true;
    }

    Timer {
        interval: 1000
        repeat: true
        running: !root.device && !root.leaving
        onTriggered: root.tick()
    }

    Connections {
        target: Link

        function onPairChanged(): void {
            if (!Link.pair || root.device)
                return;
            root.code = Link.pair;
            root.dead = false;
            root.tick();
        }

        function onPairDead(): void {
            if (root.device || root.leaving)
                return;
            root.dead = true;
            Sounds.play("warn");
        }

        function onPairedChanged(): void {
            if (!Link.paired || root.leaving)
                return;
            root.device = Link.paired;
            Sounds.play("profile");
        }
    }

    // Getting a code.
    Column {
        id: waitView

        anchors.centerIn: parent
        spacing: 26
        // (Only when it takes a while, and gone before the code comes in: they'd show
        // through each other.)
        opacity: root.waited > 0 && !root.code && !root.device ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 160
            }
        }

        LoadingDots {
            anchors.horizontalCenter: parent.horizontalCenter
        }

        TText {
            text: root.waited > 10 ? qsTr("Home Link isn't answering. TV mode keeps trying.") : qsTr("Getting a code…")
            font.pixelSize: 20
            color: Qt.alpha(Colours.palette.m3onSurface, 0.7)
        }
    }

    // Typed wrong five times.
    Column {
        id: deadView

        anchors.centerIn: parent
        spacing: 24
        opacity: root.dead && codeView.opacity === 0 ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 260
            }
        }

        Symbol {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "lock"
            size: 88
            fill: 1
            color: Colours.palette.m3primary
        }

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("That code doesn't work any more")
            font.pixelSize: 40
            font.weight: 700
        }

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("It was typed wrong five times.")
            font.pixelSize: 21
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }

        Item {
            width: 1
            height: 12
        }

        PillButton {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("New code")
            icon: "refresh"
            primary: true
            focused: true
            onClicked: root.ask()
        }
    }

    Item {
        id: codeView

        anchors.fill: parent
        opacity: root.code && !root.device && !root.dead && waitView.opacity === 0 && deadView.opacity === 0 ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 260
            }
        }

        Rectangle {
            x: 68
            y: 168
            width: 640
            height: 640
            radius: 36
            color: "white"

            LinkQr {
                anchors.centerIn: parent
                width: implicitWidth
                height: implicitHeight
                size: 640
                text: root.address ? root.address + "/?code=" + root.code.code : ""
            }
        }

        Column {
            x: 772
            y: 184
            width: root.panelWidth - x - 60
            spacing: 36

            Step {
                mark: "1"
                text: qsTr("Have the phone on your home Wi-Fi")
            }

            Step {
                mark: "2"
                text: qsTr("Point its camera at the code")
            }

            Step {
                mark: qsTr("or")
                text: qsTr("In its browser, open %1<br>and type these numbers").arg("<b>" + root.address.replace("http://", "") + "</b>")
            }

            Column {
                x: 62
                spacing: 8

                TText {
                    text: (root.code?.code ?? "").replace(/^(\d{3})/, "$1 ")
                    font.pixelSize: 92
                    font.weight: 700
                    font.letterSpacing: 4
                    font.features: ({ "tnum": 1 })
                    color: Colours.palette.m3primary
                }

                TText {
                    text: root.secs > 0 ? qsTr("A new code in %1").arg(Math.floor(root.secs / 60) + ":" + String(root.secs % 60).padStart(2, "0")) : qsTr("Getting a new code…")
                    font.pixelSize: 18
                    font.features: ({ "tnum": 1 })
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.65)
                }
            }
        }

        // Nothing at home gets through: how to let it.
        Row {
            x: 772
            y: 808 - height
            spacing: 16
            visible: Link.status?.firewall === "blocked"

            Symbol {
                text: "gpp_maybe"
                size: 30
                fill: 1
                color: Colours.palette.m3error
            }

            TText {
                width: root.panelWidth - 772 - 68 - 46
                wrapMode: Text.Wrap
                maximumLineCount: 3
                text: qsTr("This PC's firewall is blocking your phones. Run once in a terminal: %1").arg(Link.firewallCommand)
                font.pixelSize: 18
                lineHeight: 1.25
                color: Qt.alpha(Colours.palette.m3onSurface, 0.85)
            }
        }
    }

    // Connected.
    Column {
        anchors.centerIn: parent
        spacing: 24
        opacity: root.device && codeView.opacity === 0 ? 1 : 0
        visible: opacity > 0
        scale: root.device ? 1 : 0.92

        Behavior on opacity {
            NumberAnimation {
                duration: 320
            }
        }

        Behavior on scale {
            Anim {
                type: Anim.DefaultSpatial
            }
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 128
            height: 128
            radius: 64
            color: Colours.palette.m3primary

            Symbol {
                anchors.centerIn: parent
                text: "check"
                size: 76
                weight: 700
                color: Colours.palette.m3onPrimary
            }
        }

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, root.panelWidth - 136)
            text: qsTr("%1 connected").arg(root.device?.name || qsTr("A phone"))
            font.pixelSize: 48
            font.weight: 700
        }

        TText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("It can watch what's here, carry on where you stopped and control the TV.")
            font.pixelSize: 21
            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
        }

        Item {
            width: 1
            height: 12
        }

        PillButton {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("Done")
            primary: true
            focused: true
            onClicked: root.closed()
        }
    }

    component Step: Row {
        id: step

        property string mark
        property string text

        width: parent.width
        spacing: 22

        Rectangle {
            width: 40
            height: 40
            radius: 20
            color: Qt.alpha(Colours.palette.m3primary, 0.18)

            TText {
                anchors.centerIn: parent
                text: step.mark
                font.pixelSize: 20
                font.weight: 700
                color: Colours.palette.m3primary
            }
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            width: step.width - 62
            wrapMode: Text.Wrap
            textFormat: Text.StyledText
            text: step.text
            font.pixelSize: 23
            lineHeight: 1.2
        }
    }
}
