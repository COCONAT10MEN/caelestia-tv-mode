import QtQuick
import qs.services
import qs.components

// Details for a game: backdrop, cover, chips, title, details, description and its
// actions (Play / Install, the source's own action, Favorite).
TvPage {
    id: root

    property var card: null
    // The card as it is now: an edit made from here shows up straight away.
    readonly property var c: {
        const _ = [History.items, Overrides.items, Media.items];
        if (!root.card)
            return null;
        if (root.card.type === "media") {
            const m = Media.find(root.card.id);
            return m ? Object.assign(Media.card(m), { type: "media" }) : root.card;
        }
        if (root.card.type === "app")
            return Apps.all.find(a => a.id === root.card.id) ?? root.card;
        const g = Library.find(root.card.id);
        return g ? Shared.gameCard(g) : root.card;
    }
    readonly property var game: card?.item ?? null
    readonly property bool favorite: (TvConfig.data.favorites ?? []).indexOf(card?.id ?? "") >= 0

    signal play(var card)
    signal playFromStart(var card)
    signal secondary(var card)
    signal edit(var card)

    readonly property bool isMedia: card?.type === "media"
    readonly property bool isApp: card?.type === "app"
    property bool confirmRemove: false

    backdrop: c ? (c.hero || c.cover || "") : ""
    backLabel: qsTr("Back")

    readonly property var actions: {
        const a = [{ id: "play", label: card?.cta ?? qsTr("Play"), primary: true, button: "accept" }];
        if (root.isMedia) {
            if ((card?.progress ?? 0) > 0)
                a.push({ id: "restart", label: qsTr("Start over"), icon: "restart_alt" });
            a.push({ id: "favorite", label: root.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites"), icon: root.favorite ? "favorite" : "favorite_border" });
            a.push({ id: "edit", label: qsTr("Edit"), icon: "edit" });
            a.push({ id: "remove", label: root.confirmRemove ? qsTr("Press again to remove") : qsTr("Remove"), icon: "delete" });
            return a;
        }
        if (root.isApp) {
            const app = Apps.all.find(x => x.id === card.id) ?? card;
            if (!app.favouriteByRegex)
                a.push({ id: "appFavourite", label: app.favourite ? qsTr("Remove from Favorites") : qsTr("Add to Favorites"), icon: app.favourite ? "favorite" : "favorite_border" });
            a.push({ id: "appPin", label: app.pinned ? qsTr("Unpin from Home") : qsTr("Pin to Home"), icon: "push_pin" });
            a.push({ id: "edit", label: qsTr("Edit"), icon: "edit" });
            return a;
        }
        const upd = root.c?.update ?? null;
        if (upd && root.game?.source === "steam")
            a.push({ id: "update", label: upd.state === "required" ? qsTr("Update") : Library.updateLabel(root.c.item ?? root.c), icon: upd.state === "required" ? "download" : "downloading" });
        if (card?.secondary)
            a.push({ id: "secondary", label: card.secondary.label, button: "details" });
        a.push({ id: "favorite", label: root.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites"), icon: root.favorite ? "favorite" : "favorite_border" });
        if (game?.source === "steam")
            a.push({ id: "store", label: qsTr("Store page"), icon: "storefront" });
        a.push({ id: "edit", label: qsTr("Edit"), icon: "edit" });
        return a;
    }
    property int index: 0

    hints: [
        { button: "accept", label: qsTr("Select") },
        { button: "back", label: qsTr("Back") }
    ]

    function run(id: string): void {
        if (id !== "remove")
            root.confirmRemove = false;
        if (id === "edit")
            root.edit(root.card);
        else if (id === "restart")
            root.playFromStart(root.card);
        else if (id === "remove") {
            if (root.confirmRemove) {
                Media.remove(root.card.id);
                root.closed();
            } else {
                root.confirmRemove = true;
            }
        } else if (id === "play")
            root.play(root.card);
        else if (id === "appFavourite" || id === "appPin") {
            const app = Apps.all.find(x => x.id === root.card.id);
            if (app && id === "appFavourite")
                Apps.setFavourite(app, !app.favourite);
            else if (app)
                Apps.setPinned(app, !app.pinned);
            root.index = 0;
        }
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
        } else if (id === "update" && root.game)
            Launcher.openSteam(root.game, (root.c?.update?.state ?? "required") === "required" ? "game" : "downloads");
        else if (id === "store" && root.game)
            Launcher.launch(Object.assign({}, root.game, { id: root.game.id + ":store", launch: ["xdg-open", "steam://store/" + root.game.appid] }), { loose: true });
    }

    function nav(a: string): bool {
        switch (a) {
        case "left":
            root.confirmRemove = false;
            root.index = Math.max(0, root.index - 1);
            return true;
        case "right":
            root.confirmRemove = false;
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
            title: root.c?.title ?? ""
            cover: root.c?.cover ?? ""
            icon: root.c?.icon ?? ""
            pixelScale: root.pixelScale
            anchors.top: parent.top
        }

        Column {
            width: 1000
            spacing: 18

            Row {
                spacing: 10

                Chip {
                    text: root.c?.kind ?? ""
                    accent: true
                }

                Chip {
                    text: root.c?.sourceLabel ?? ""
                }

                Chip {
                    visible: root.favorite
                    text: qsTr("Favorite")
                }
            }

            TText {
                width: parent.width
                text: root.c?.title ?? ""
                font.pixelSize: 80
                font.weight: 700
                font.letterSpacing: -2.4
                wrapMode: Text.Wrap
                maximumLineCount: 2
                lineHeight: 1
            }

            TText {
                width: parent.width
                text: root.c?.meta ?? ""
                font.pixelSize: 22
                color: Qt.alpha(Colours.palette.m3onSurface, 0.78)
            }

            TText {
                width: 820
                visible: text !== ""
                text: root.c?.description ?? ""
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
