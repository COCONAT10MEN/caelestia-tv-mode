// Home Link's parts that are plain functions, taken out of the QML files and run on their
// own: the QR code, taking in progress from a phone, and adding a phone's videos to the
// library. Run after changing them: node tools/test-link.mjs (the QR part needs zbarimg)
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

// `name` from a QML file, with `root` as what it sees around it.
function take(file, name, root) {
    const text = readFileSync(new URL("../app/" + file, import.meta.url), "utf8");
    const [, head, body] = new RegExp(`\\n    function ${name}\\((.*?)\\): \\w+ \\{\\n([^]*?)\\n    \\}\\n`).exec(text);
    const args = head.split(",").map(a => a.split(":")[0].trim());
    return new Function("root", "save", ...args, body).bind(null, root, { restart: () => root.saved = true });
}

// ------------------------------------------------------------------ LinkQr.encode
const encode = take("ui/LinkQr.qml", "encode", {});
const dir = mkdtempSync(join(tmpdir(), "tv-link-"));
try {
    for (const text of ["http://192.168.1.5:8722/?code=123456", "http://192.168.100.200:8722/?code=000000", "x".repeat(42), "x".repeat(43), "http://my-computer.local/?" + "y".repeat(80)]) {
        const grid = encode(text), n = grid.length + 8, px = 6;
        assert.ok(grid.every(r => r.length === grid.length && r.every(v => v === 0 || v === 1)), "every module is set");
        const rows = Array.from({ length: n * px }, (_, y) => Array.from({ length: n * px }, (_, x) => grid[Math.floor(y / px) - 4]?.[Math.floor(x / px) - 4] ?? 0).join(" "));
        writeFileSync(join(dir, "qr.pbm"), `P1\n${n * px} ${n * px}\n${rows.join("\n")}\n`);
        const r = spawnSync("zbarimg", ["-q", "--raw", "-Sdisable", "-Sqrcode.enable", join(dir, "qr.pbm")], { encoding: "utf8" });
        if (r.error) {
            console.log("zbarimg isn't installed: the QR codes weren't read");
            break;
        }
        assert.equal(r.stdout.trimEnd(), text);
    }
    assert.deepEqual(encode("x".repeat(107)), [], "too long: nothing, not a broken code");
} finally {
    rmSync(dir, { recursive: true });
}

// ------------------------------------------------------------------ History.merge
const now = Math.floor(Date.now() / 1000);
const history = (items, loaded = true) => {
    const root = { items, loaded, early: {}, saved: false, lastPlayed: id => root.items[id]?.lastPlayed ?? 0 };
    return Object.assign(root, { merge: take("services/History.qml", "merge", root) });
};
let h = history({ a: { lastPlayed: 100, position: 5, duration: 50, watched: false, kept: 1 }, b: { lastPlayed: 200, position: 9, duration: 50, watched: true } });
assert.deepEqual(h.merge({ a: { at: 150, position: 20, duration: 50, watched: false }, b: { at: 199, position: 1, duration: 50, watched: false }, c: { at: now + 9999, position: 3, duration: 4, watched: true } }), ["a", "c"]);
assert.deepEqual(h.items.a, { lastPlayed: 150, position: 20, duration: 50, watched: false, kept: 1 });
assert.equal(h.items.b.position, 9, "older than ours: ours stays");
assert.ok(h.items.c.lastPlayed <= now + 1, "a clock that's ahead can't win for ever");
assert.ok(h.saved);
h = history({ a: { lastPlayed: 100, position: 5, duration: 50, watched: false } });
assert.deepEqual(h.merge({ a: { at: 100, position: 1 }, x: null, y: { position: 2 } }), []);
assert.ok(!h.saved, "nothing new: nothing written");
h = history({}, false);
assert.deepEqual(h.merge({ a: { at: 5, position: 1 } }), []);
assert.ok(h.early.a && !h.saved && !h.items.a, "the file isn't read yet: kept for then");

// ------------------------------------------------------------------ Media.withShared
const ep = (id, number, source = "local") => ({ id, number, source });
const withShared = take("services/Media.qml", "withShared", { episodes: m => (m.seasons ?? []).flatMap(s => s.episodes) });
const show = { id: "s:1", kind: "show", seasons: [{ number: 1, episodes: [ep("s:1:1:1", 1), ep("s:1:1:3", 3)] }] };
const film = { id: "m:1", kind: "movie" };
const before = JSON.stringify([show, film]);
const out = withShared([show, film], [
    { id: "s:1", kind: "show", seasons: [{ number: 1, episodes: [ep("s:1:1:2", 2, "device"), ep("s:1:1:3", 3, "device")] }, { number: 2, episodes: [ep("s:1:2:1", 1, "device")] }] },
    { id: "m:1", kind: "movie", source: "device" },
    { id: "d:x:1", kind: "movie", source: "device" }
]);
assert.deepEqual(out.map(m => m.id), ["s:1", "m:1", "d:x:1"]);
assert.deepEqual(out[0].seasons.map(s => s.episodes.map(e => e.id)), [["s:1:1:1", "s:1:1:2", "s:1:1:3"], ["s:1:2:1"]]);
assert.equal(out[0].seasons[0].episodes[2].source, "local", "here too: played from here");
assert.equal(out[1], film, "a movie that's here stays as it is");
assert.equal(JSON.stringify([show, film]), before, "the library itself isn't touched");
// A combined show: the other's season 1 is its season 2.
const both = { id: "s:1", kind: "show", parts: [{ id: "s:1" }, { id: "s:2" }], seasons: [{ number: 1, part: "s:1", own: 1, episodes: [ep("s:1:1:1", 1)] }, { number: 2, part: "s:2", own: 1, episodes: [ep("s:2:1:1", 1)] }] };
assert.deepEqual(withShared([both], [{ id: "s:2", kind: "show", seasons: [{ number: 1, episodes: [ep("s:2:1:2", 2, "device")] }] }])[0].seasons.map(s => s.episodes.length), [1, 2]);

console.log("ok");
