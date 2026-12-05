import QtQuick
import QtQuick.Shapes

// Puts a TV in the badge of Caelestia's logo (Logo or AnimatedLogo) in place of the KDE
// mark, without touching Caelestia's files: it finds the badge's icon group inside
// `logo`, hides it, and draws a TV in the same spot, so the badge's circle, colours and
// wake-up animation stay Caelestia's own. If the logo ever changes shape and the icon
// group can't be found, nothing happens and the KDE mark simply stays.
QtObject {
    id: root

    property Item logo
    property Item tv: null

    // Drawn in the KDE mark's 64 x 64 box, centred in the badge's circle. One outline
    // (body and stand together) plus the screen cut out: no shared edges, so no seams.
    readonly property string path: "M18,17 L46,17 Q50,17 50,21 L50,39 Q50,43 46,43 L39,43 L39,46 Q39,47.5 37.5,47.5 L26.5,47.5 Q25,47.5 25,46 L25,43 L18,43 Q14,43 14,39 L14,21 Q14,17 18,17 Z M21.5,22 L42.5,22 Q45,22 45,24.5 L45,35.5 Q45,38 42.5,38 L21.5,38 Q19,38 19,35.5 L19,24.5 Q19,22 21.5,22 Z"

    readonly property Component shape: Component {
        Shape {
            id: tvShape

            property color colour

            width: 64
            height: 64
            transformOrigin: Item.TopLeft
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                fillColor: tvShape.colour
                strokeColor: "transparent"
                fillRule: ShapePath.OddEvenFill

                PathSvg {
                    path: root.path
                }
            }
        }
    }

    onLogoChanged: Qt.callLater(swap)

    // The KDE mark: a group scaled to 0.683 inside the 41 x 41 badge.
    function findMark(item: Item): Item {
        for (const c of item?.children ?? []) {
            if (Math.abs(c.scale - 0.683333) < 0.001 && Math.abs((c.parent?.width ?? 0) - 41) < 0.01)
                return c;
            const found = root.findMark(c);
            if (found)
                return found;
        }
        return null;
    }

    function swap(): void {
        if (!root.logo || root.tv)
            return;
        const mark = root.findMark(root.logo);
        if (!mark)
            return;
        root.tv = root.shape.createObject(mark.parent, {
            x: mark.x,
            y: mark.y,
            scale: mark.scale,
            colour: Qt.binding(() => root.logo?.badgeIconColour ?? "white")
        });
        if (root.tv)
            mark.visible = false;
        // The logo's third star sits under the badge with just its tip poking past the
        // edge; on a big logo that tip shows as a stray sliver, so it goes.
        if (root.logo.star3 !== undefined)
            root.logo.star3.visible = false;
    }
}
