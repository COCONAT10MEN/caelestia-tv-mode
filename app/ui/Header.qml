import QtQuick
import Quickshell
import Caelestia.Config
import qs.services
import qs.components

// The top bar: Caelestia logo + "Caelestia" + TV pill, the tab bar, then Search,
// controller battery, clock, Settings and the profile avatar.
Item {
    id: root

    // The right side, from the current screen:
    //   [{ id, type: "button" | "round" | "chip" | "avatar" | "battery" | "clock" | "label",
    //      icon, label, selected }]
    property var rightItems: []
    readonly property var focusable: rightItems.filter(i => ["button", "round", "chip", "avatar"].indexOf(i.type) >= 0)

    // Focus inside the bar: the tabs first, then the focusable right-side items.
    property int index: TvState.tab
    readonly property bool active: TvState.zone === "header"
    readonly property int tabCount: TvState.tabs.length
    readonly property int count: tabCount + focusable.length

    signal rightAction(string id)

    function isFocused(id: string): bool {
        return root.active && root.index >= root.tabCount && root.focusable[root.index - root.tabCount]?.id === id;
    }

    function nav(a: string): bool {
        switch (a) {
        case "left":
            if (root.index > 0)
                root.index--;
            if (root.index < root.tabCount)
                TvState.setTab(root.index);
            return true;
        case "right":
            if (root.index < root.count - 1)
                root.index++;
            if (root.index < root.tabCount)
                TvState.setTab(root.index);
            return true;
        case "down":
            TvState.zone = "content";
            return true;
        case "accept":
            if (root.index >= root.tabCount)
                root.rightAction(root.focusable[root.index - root.tabCount].id);
            else
                TvState.zone = "content";
            return true;
        case "back":
            if (TvState.tab !== 0) {
                TvState.setTab(0);
                root.index = 0;
            } else {
                TvState.zone = "content";
            }
            return true;
        }
        return false;
    }

    onCountChanged: if (index >= count) index = count - 1

    Connections {
        target: TvState

        function onZoneChanged(): void {
            if (TvState.zone === "header")
                root.index = TvState.tab;
        }

        function onTabChanged(): void {
            if (root.index < root.tabCount)
                root.index = TvState.tab;
        }
    }

    height: 140

    Row {
        id: brand

        x: 96
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14

        // Drawn at 4x and scaled down, so the small logo's curves come out smooth
        // instead of stair-stepped.
        Item {
            width: 40
            height: 40
            anchors.verticalCenter: parent.verticalCenter
            layer.enabled: true
            layer.smooth: true
            layer.mipmap: true
            layer.textureSize: Qt.size(Math.ceil(160 * TvState.pixelScale), Math.ceil(160 * TvState.pixelScale))

            Logo {
                id: logo

                anchors.fill: parent

                // A TV in the badge instead of the KDE mark.
                TvBadge {
                    logo: logo
                }
            }
        }

        TText {
            anchors.verticalCenter: parent.verticalCenter
            text: "Caelestia"
            font.pixelSize: 26
            font.weight: 600
            font.letterSpacing: -0.26
        }

        TvPill {
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    // Tabs.
    Rectangle {
        id: nav

        x: brand.x + brand.width + 56
        anchors.verticalCenter: parent.verticalCenter
        width: tabs.width + 12
        height: tabs.height + 12
        radius: height / 2
        color: Qt.alpha(Colours.palette.m3surfaceContainer, 0.55)

        Row {
            id: tabs

            anchors.centerIn: parent
            spacing: 4

            Repeater {
                model: TvState.tabs

                Item {
                    id: tab

                    required property var modelData
                    required property int index
                    readonly property bool current: TvState.tab === index
                    readonly property bool focused: root.active && root.index === index

                    width: content.width + 48
                    height: 54

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: tab.current ? Colours.palette.m3primaryContainer : (hover.containsMouse ? Qt.alpha(Colours.palette.m3onSurface, 0.08) : "transparent")

                        Behavior on color {
                            CAnim {}
                        }
                    }

                    FocusRing {
                        anchors.fill: parent
                        radius: height / 2
                        shown: tab.focused
                    }

                    Row {
                        id: content

                        anchors.verticalCenter: parent.verticalCenter
                        x: 20
                        spacing: 10

                        // Outlined and filled icons crossfade. Animating the font's fill
                        // axis instead left some glyphs (the controller, the screen)
                        // only partly filled.
                        Item {
                            id: tabIcon

                            property real fill: tab.current ? 1 : 0

                            anchors.verticalCenter: parent.verticalCenter
                            width: 26
                            height: 26
                            scale: 0.92 + 0.08 * fill

                            Behavior on fill {
                                Anim {
                                    type: Anim.DefaultEffects
                                }
                            }

                            Symbol {
                                anchors.centerIn: parent
                                text: tab.modelData.icon
                                size: 26
                                fill: 0
                                opacity: 1 - tabIcon.fill
                                color: Colours.palette.m3onSurface
                            }

                            Symbol {
                                anchors.centerIn: parent
                                text: tab.modelData.icon
                                size: 26
                                fill: 1
                                opacity: tabIcon.fill
                                color: Colours.palette.m3onPrimaryContainer
                            }
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            // Room for the bold label either way, so the tabs never shift.
                            width: boldLabel.advanceWidth
                            horizontalAlignment: Text.AlignHCenter
                            text: tab.modelData.label
                            font.pixelSize: 20
                            font.weight: tab.current ? 600 : 500

                            TextMetrics {
                                id: boldLabel

                                font.family: "Rubik"
                                font.pixelSize: 20
                                font.weight: 600
                                text: tab.modelData.label
                            }
                            color: tab.current ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                        }
                    }

                    MouseArea {
                        id: hover

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            TvState.setTab(tab.index);
                            TvState.zone = "content";
                        }
                    }
                }
            }
        }
    }

    // Right side.
    Row {
        anchors.right: parent.right
        anchors.rightMargin: 96
        anchors.verticalCenter: parent.verticalCenter
        spacing: 16

        Repeater {
            model: root.rightItems

            Loader {
                id: slot

                required property var modelData

                anchors.verticalCenter: parent.verticalCenter
                // No controller: the battery slot takes no room, so the row closes up.
                visible: slot.modelData.type !== "battery" || Input.pads > 0
                active: visible
                sourceComponent: {
                    switch (slot.modelData.type) {
                    case "button":
                    case "round":
                        return buttonComp;
                    case "chip":
                        return chipComp;
                    case "avatar":
                        return avatarComp;
                    case "battery":
                        return batteryComp;
                    case "clock":
                        return clockComp;
                    default:
                        return labelComp;
                    }
                }

                Component {
                    id: buttonComp

                    HeaderButton {
                        icon: slot.modelData.icon ?? ""
                        label: slot.modelData.type === "round" ? "" : (slot.modelData.label ?? "")
                        focused: root.isFocused(slot.modelData.id)
                        onClicked: root.rightAction(slot.modelData.id)
                    }
                }

                Component {
                    id: chipComp

                    Item {
                        implicitWidth: chipText.implicitWidth + 40
                        implicitHeight: chipText.implicitHeight + 20

                        Rectangle {
                            anchors.fill: parent
                            radius: height / 2
                            color: slot.modelData.selected ? Colours.palette.m3primaryContainer : Qt.alpha(Colours.palette.m3onSurface, chipArea.containsMouse ? 0.14 : 0.08)

                            Behavior on color {
                                CAnim {}
                            }
                        }

                        FocusRing {
                            anchors.fill: parent
                            radius: height / 2
                            shown: root.isFocused(slot.modelData.id)
                        }

                        TText {
                            id: chipText

                            anchors.centerIn: parent
                            text: slot.modelData.label ?? ""
                            font.pixelSize: 18
                            font.weight: 500
                            color: slot.modelData.selected ? Colours.palette.m3onPrimaryContainer : Colours.palette.m3onSurface
                        }

                        MouseArea {
                            id: chipArea

                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.rightAction(slot.modelData.id)
                        }
                    }
                }

                Component {
                    id: avatarComp

                    Item {
                        implicitWidth: 52
                        implicitHeight: 52

                        ProfileAvatar {
                            anchors.fill: parent
                            profile: Profiles.active
                            size: 52
                        }

                        FocusRing {
                            anchors.fill: parent
                            radius: width / 2
                            shown: root.isFocused(slot.modelData.id)
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.rightAction(slot.modelData.id)
                        }
                    }
                }

                Component {
                    id: batteryComp

                    Row {
                        spacing: 8
                        leftPadding: 10
                        rightPadding: 10
                        visible: Input.pads > 0

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Input.charging ? "battery_charging_full" : "stadia_controller"
                            size: 28
                            weight: 400
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: Input.battery >= 0
                            text: Input.battery + "%"
                            color: Input.battery >= 0 && Input.battery <= 15 ? Colours.palette.m3error : Qt.alpha(Colours.palette.m3onSurface, 0.8)
                        }
                    }
                }

                Component {
                    id: clockComp

                    Row {
                        rightPadding: 10
                        spacing: 6

                        SystemClock {
                            id: clock

                            precision: SystemClock.Minutes
                        }

                        TText {
                            id: clockTime

                            text: TvState.twelveHour ? ((clock.date.getHours() + 11) % 12 + 1) + Qt.formatTime(clock.date, ":mm") : Qt.formatTime(clock.date, "hh:mm")
                            font.pixelSize: 28
                            font.weight: 500
                        }

                        TText {
                            visible: TvState.twelveHour
                            anchors.baseline: clockTime.baseline
                            text: clock.date.getHours() < 12 ? Qt.locale("en_US").amText : Qt.locale("en_US").pmText
                            font.pixelSize: 18
                            font.weight: 600
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                        }
                    }
                }

                Component {
                    id: labelComp

                    Row {
                        spacing: 12

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: (slot.modelData.icon ?? "") !== ""
                            text: slot.modelData.icon ?? ""
                            size: 24
                            weight: 400
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: slot.modelData.label ?? ""
                            font.pixelSize: 17
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                        }
                    }
                }
            }
        }
    }
}
