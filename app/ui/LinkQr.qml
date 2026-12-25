import QtQuick
import qs.services

// A QR code of `text` in black, with the quiet edge it needs, for a white card. Drawn to
// whole pixels, so it's sharp at any scale. At most `size` wide.
// shortcut: two sizes of code, up to 106 bytes (an address with a pairing code is about
// 40); something longer needs a version made of several blocks.
Item {
    id: root

    property string text
    property real size: 420
    readonly property var grid: root.text ? root.encode(root.text) : []
    readonly property int modules: root.grid.length + 8
    readonly property int px: Math.max(1, Math.floor(root.size * TvState.pixelScale / root.modules))

    implicitWidth: root.modules * root.px / TvState.pixelScale
    implicitHeight: implicitWidth

    function encode(text: string): var {
        const bytes = [];
        for (const c of unescape(encodeURIComponent(text)))
            bytes.push(c.charCodeAt(0));
        // Version 3 with level M, or 5 with level L: each one block, with 26 bytes of
        // error correction. `form`: that level with mask 0, as the standard spells it.
        const v = bytes.length <= 42 ? { n: 29, data: 44, mark: 22, form: 0b101010000010010 } : { n: 37, data: 108, mark: 30, form: 0b111011111000100 };
        if (bytes.length > v.data - 2)
            return [];

        // The data: byte mode, its length, the bytes, and the standard's filler.
        const bits = [];
        const push = (x, len) => {
            for (let i = len - 1; i >= 0; i--)
                bits.push(x >> i & 1);
        };
        push(4, 4);
        push(bytes.length, 8);
        bytes.forEach(b => push(b, 8));
        push(0, 4);
        const all = [];
        for (let i = 0; i < bits.length; i += 8)
            all.push(parseInt(bits.slice(i, i + 8).join(""), 2));
        for (let i = 0; all.length < v.data; i++)
            all.push(i % 2 ? 0x11 : 0xec);

        // Reed-Solomon over GF(256).
        const mul = (a, b) => {
            let r = 0;
            for (; b; b >>= 1) {
                if (b & 1)
                    r ^= a;
                a = a << 1 ^ (a & 128 ? 0x11d : 0);
            }
            return r;
        };
        let gen = [1];
        for (let i = 0, a = 1; i < 26; i++, a = mul(a, 2)) {
            const next = gen.concat([0]);
            gen.forEach((g, k) => next[k + 1] ^= mul(g, a));
            gen = next;
        }
        const rest = all.concat(new Array(26).fill(0));
        for (let i = 0; i < all.length; i++) {
            const f = rest[i];
            gen.forEach((g, k) => rest[i + k] ^= mul(g, f));
        }
        const code = all.concat(rest.slice(all.length));

        // The fixed parts: three corners, the small mark, the dotted lines, the format.
        const n = v.n, m = Array.from({ length: n }, () => new Array(n).fill(-1));
        const square = (r, c, rad) => {
            for (let y = -rad; y <= rad; y++)
                for (let x = -rad; x <= rad; x++) {
                    const d = Math.max(Math.abs(x), Math.abs(y));
                    if (m[r + y]?.[c + x] !== undefined)
                        m[r + y][c + x] = d === 4 || d === 2 && rad === 4 || d === 1 && rad === 2 ? 0 : 1;
                }
        };
        square(3, 3, 4);
        square(3, n - 4, 4);
        square(n - 4, 3, 4);
        square(v.mark, v.mark, 2);
        for (let i = 8; i < n - 8; i++)
            m[6][i] = m[i][6] = i % 2 ? 0 : 1;
        m[n - 8][8] = 1;
        for (let i = 0; i < 15; i++) {
            const b = v.form >> i & 1;
            if (i < 8)
                m[8][n - 1 - i] = m[i < 6 ? i : i + 1][8] = b;
            else
                m[n - 15 + i][8] = m[8][i === 8 ? 7 : 14 - i] = b;
        }

        // The bytes, up and down two columns at a time from the bottom right, with every
        // other module flipped (mask 0).
        let k = 0;
        for (let right = n - 1, up = true; right > 0; right -= 2, up = !up) {
            if (right === 6)
                right = 5;
            for (let i = 0; i < n; i++)
                for (const c of [right, right - 1]) {
                    const r = up ? n - 1 - i : i;
                    if (m[r][c] !== -1)
                        continue;
                    const b = k < code.length * 8 ? code[k >> 3] >> 7 - (k & 7) & 1 : 0;
                    k++;
                    m[r][c] = b ^ ((r + c) % 2 === 0 ? 1 : 0);
                }
        }
        return m;
    }

    Image {
        anchors.fill: parent
        smooth: false
        sourceSize: Qt.size(root.modules * root.px, root.modules * root.px)
        source: {
            let d = "";
            root.grid.forEach((row, y) => row.forEach((on, x) => d += on ? `M${x + 4} ${y + 4}h1v1h-1z` : ""));
            return d ? `data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' viewBox='0 0 ${root.modules} ${root.modules}' shape-rendering='crispEdges'><path d='${d}'/></svg>` : "";
        }
    }
}
