import QtQuick
import qs.services
import qs.components

// Details for a game: backdrop, cover, chips, title, details, description and its
// actions (Play / Install, the source's own action, Favorite).
TvPage {
    id: root

    property var card: null
    readonly property var game: card?.item ?? null
    readonly property bool favorite: (TvConfig.data.favorites ?? []).indexOf(card?.id ?? "") >= 0

    signal play(var card)
    signal secondary(var card)

    backdrop: card ? (card.hero || card.cover || "") : ""
    backLabel: qsTr("Back")

    readonly property var actions: {
        const a = [{ id: "play", label: card?.cta ?? qsTr("Play"), primary: true, button: "accept" }];
        if (card?.secondary)
            a.push({ id: "secondary", label: card.secondary.label, button: "details" });
        a.push({ id: "favorite", label: root.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites"), icon: root.favorite ? "favorite" : "favorite_border" });
        if (game?.source === "steam")
            a.push({ id: "store", label: qsTr("Store page"), icon: "storefront" });
        return a;
    }
    property int index: 0

    hints: [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Back") }
    ]

    function run(id: string): void {
        if (id === "play")
            root.play(root.card);
        else if (id === "secondary")
            root.secondary(root.card);
        else if (id === "favorite") {
            const f = (TvConfig.data.favorites ?? []).slice();
            const i = f.indexOf(root.card.id);
            if (i >= 0)
                f.splice(i, 1);
            else
                f.push(root.card.id);
            TvConfig.data.favorites = f;
            TvConfig.save();
        } else if (id === "store" && root.game)
            Launcher.launch(Object.assign({}, root.game, { id: root.game.id + ":store", launch: ["xdg-open", "steam://store/" + root.game.appid] }), { loose: true });
    }

    function nav(a: string): bool {
        switch (a) {
        case "left":
            root.index = Math.max(0, root.index - 1);
            return true;
        case "right":
            root.index = Math.min(root.actions.length - 1, root.index + 1);
            return true;
        case "accept":
            root.run(root.actions[root.index].id);
            return true;
        case "details":
            if (root.card?.secondary)
                root.secondary(root.card);
            return true;
        case "up":
        case "down":
            return true;
        }
        return false;
    }

    Row {
        x: 96
        y: 236
        spacing: 64

        Tile {
            width: 300
            height: 450
            radius: 28
            title: root.card?.title ?? ""
            cover: root.card?.cover ?? ""
            pixelScale: root.pixelScale
            anchors.top: parent.top
        }

        Column {
            width: 1000
            spacing: 18

            Row {
                spacing: 10

                Chip {
                    text: root.card?.kind ?? ""
                    accent: true
                }

                Chip {
                    text: root.card?.sourceLabel ?? ""
                }

                Chip {
                    visible: root.favorite
                    text: qsTr("Favorite")
                }
            }

            TText {
                width: parent.width
                text: root.card?.title ?? ""
                font.pixelSize: 80
                font.weight: 700
                font.letterSpacing: -2.4
                wrapMode: Text.Wrap
                maximumLineCount: 2
                lineHeight: 1
            }

            TText {
                width: parent.width
                text: root.card?.meta ?? ""
                font.pixelSize: 22
                color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
            }

            TText {
                width: 820
                visible: text !== ""
                text: root.card?.description ?? ""
                font.pixelSize: 22
                lineHeight: 1.45
                wrapMode: Text.Wrap
                maximumLineCount: 6
                color: Qt.alpha(Colours.palette.m3onSurface, 0.86)
            }

            Item {
                width: 1
                height: 14
            }

            Row {
                spacing: 16

                Repeater {
                    model: root.actions

                    PillButton {
                        required property var modelData
                        required property int index

                        text: modelData.label
                        primary: modelData.primary ?? false
                        button: modelData.button ?? ""
                        icon: modelData.icon ?? ""
                        focused: root.index === index
                        onClicked: {
                            root.index = index;
                            root.run(modelData.id);
                        }
                    }
                }
            }
        }
    }
}
