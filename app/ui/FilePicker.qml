pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.services
import qs.components

// Choose a file or a folder, a bit like Dolphin: places and drives on the left (your
// Dolphin places too), back / forward / up and the path on top, a list or a grid with
// thumbnails, sorting, hidden files, search, and the details of what's selected on
// the right. All of it works with the controller, the keyboard and the mouse.
//   A open / choose · B up · X use this folder · Y search · ≡ view, sort, hidden ...
//   LB / RB back / forward · LT / RT a page up / down
// Keyboard: type to search, Ctrl+L type a path, Ctrl+H hidden files, Alt+← → ↑, F5.
TvPage {
    id: root

    // "video", "image", "subtitle" or "folder"
    property string mode: "video"
    property string folder: Quickshell.env("HOME") + "/Videos"
    // Shown as the page title instead of the default.
    property string title: ""
    property bool didPick: false

    signal picked(string path)
    // Closed without choosing anything.
    signal cancelled

    Component.onDestruction: if (!root.didPick) root.cancelled()

    readonly property string home: Quickshell.env("HOME")
    readonly property var cfg: TvConfig.data

    readonly property var videoExt: ["mkv", "mp4", "m4v", "avi", "mov", "webm", "wmv", "flv", "ts", "m2ts", "mts", "mpg", "mpeg", "ogv", "3gp", "vob", "divx", "rmvb"]
    readonly property var imageExt: ["jpg", "jpeg", "png", "webp", "avif", "gif", "bmp", "tif", "tiff", "jxl", "heic"]
    readonly property var subExt: ["aqt", "ass", "ass2", "dfxp", "gz", "idx", "js", "json", "json3", "jss", "lrc", "mks", "mpl", "mpl2", "pjs", "rt", "sami", "sbv", "scc", "smi", "smil", "srt", "srv1", "srv2", "srv3", "ssa", "stl", "sub", "sup", "ttml", "ttxt", "txt", "usf", "vtt", "webvtt", "xml", "ytt", "zip"]
    readonly property var audioExt: ["mp3", "flac", "m4a", "aac", "ogg", "oga", "opus", "wav", "wma", "alac", "aiff", "aif", "ape", "wv", "mka"]
    // Files, never a whole folder.
    property bool filesOnly: root.mode === "image" || root.mode === "subtitle" || root.mode === "settings"
    readonly property var modeExt: root.mode === "video" ? root.videoExt : root.mode === "image" ? root.imageExt : root.mode === "subtitle" ? root.subExt : root.mode === "settings" ? ["json"] : []
    // "Show every file" for odd extensions.
    property bool allTypes: false

    // ------------------------------------------------------------------ state

    // "main" | "side" | "tools"
    property string zone: "main"
    property int index: 0
    property int sideIndex: 0
    property int toolIndex: 0
    property var backStack: []
    property var forwardStack: []
    property string search: ""
    // "" | "search" | "path"
    property string typingMode: ""
    property string draft: ""
    readonly property bool typing: typingMode !== ""
    property var menu: null
    property int menuIndex: 0
    property string toast: ""

    readonly property bool grid: root.cfg.pickerView === "grid"
    readonly property int cols: root.grid ? 5 : 1

    // Every file and folder here: { name, path, dir, size, modified, ext }.
    property var entries: []
    readonly property var shown: root.search ? root.entries.filter(e => e.name.toLowerCase().includes(root.search.toLowerCase())) : root.entries
    readonly property var current: root.shown[root.index] ?? null

    function pick(path: string): void {
        root.didPick = true;
        root.remember(root.dir(path));
        root.picked(path);
        root.dismiss();
    }

    function dir(p: string): string {
        return root.isFile(p) ? p.replace(/\/[^/]+$/, "") || "/" : p;
    }

    function isFile(p: string): bool {
        return root.entries.some(e => e.path === p && !e.dir);
    }

    function remember(p: string): void {
        if (!p || p === root.home)
            return;
        const list = [p].concat((root.cfg.pickerRecent ?? []).filter(x => x !== p)).slice(0, 6);
        root.cfg.pickerRecent = list;
        TvConfig.save();
    }

    function shortPath(p: string): string {
        return p.startsWith(root.home) ? "~" + p.slice(root.home.length) : p;
    }

    // Go somewhere (history kept for back / forward).
    function go(p: string, land: string): void {
        p = (p || "/").replace(/^~(?=\/|$)/, root.home);
        if (p.length > 1)
            p = p.replace(/\/+$/, "");
        if (p === root.folder)
            return;
        root.backStack = root.backStack.concat([root.folder]).slice(-50);
        root.forwardStack = [];
        root.landOn = land ?? "";
        root.folder = p;
    }

    function back(): void {
        if (!root.backStack.length)
            return;
        const p = root.backStack[root.backStack.length - 1];
        root.backStack = root.backStack.slice(0, -1);
        root.forwardStack = root.forwardStack.concat([root.folder]);
        root.landOn = root.folder.slice(root.folder.lastIndexOf("/") + 1);
        root.folder = p;
    }

    function forward(): void {
        if (!root.forwardStack.length)
            return;
        const p = root.forwardStack[root.forwardStack.length - 1];
        root.forwardStack = root.forwardStack.slice(0, -1);
        root.backStack = root.backStack.concat([root.folder]);
        root.landOn = "";
        root.folder = p;
    }

    function up(): bool {
        if (root.folder === "/" || root.folder === "")
            return false;
        const was = root.folder;
        root.go(root.folder.replace(/\/[^/]+\/?$/, "") || "/", was.slice(was.lastIndexOf("/") + 1));
        return true;
    }

    // Open or choose what's selected.
    function open(i: int): void {
        const e = root.shown[i];
        if (!e)
            return;
        if (e.dir) {
            root.go(e.path, "");
        } else if (root.mode !== "folder") {
            if (root.allTypes || root.modeExt.includes(e.ext))
                root.pick(e.path);
            else
                root.showToast(qsTr("Not a file this can use"));
        }
    }

    function showToast(t: string): void {
        root.toast = t;
        toastTimer.restart();
    }

    Timer {
        id: toastTimer

        interval: 2200
        onTriggered: root.toast = ""
    }

    // Where the selection lands after a folder loads: the folder we came out of.
    property string landOn: ""

    onFolderChanged: {
        root.search = "";
        root.index = 0;
    }

    // A start folder that does not exist (no ~/Videos): fall back to home.
    Timer {
        running: true
        interval: 500
        onTriggered: if (fm.status !== FolderListModel.Ready && root.folder !== root.home) root.folder = root.home
    }

    // ------------------------------------------------------------------ files

    FolderListModel {
        id: fm

        folder: "file://" + root.folder
        showDirsFirst: true
        showFiles: root.mode !== "folder"
        showHidden: root.cfg.pickerHidden
        showDotAndDotDot: false
        caseSensitive: false
        sortCaseSensitive: false
        sortField: root.cfg.pickerSort === "date" ? FolderListModel.Time : root.cfg.pickerSort === "size" ? FolderListModel.Size : root.cfg.pickerSort === "type" ? FolderListModel.Type : FolderListModel.Name
        sortReversed: root.cfg.pickerSortDesc
        nameFilters: root.allTypes || root.mode === "folder" ? [] : root.modeExt.map(e => "*." + e)
        onCountChanged: rebuild.restart()
        onStatusChanged: rebuild.restart()
    }

    Timer {
        id: rebuild

        interval: 30
        onTriggered: {
            const out = [];
            for (let i = 0; i < fm.count; i++) {
                const name = String(fm.get(i, "fileName"));
                out.push({
                    name: name,
                    path: String(fm.get(i, "filePath")),
                    dir: !!fm.get(i, "fileIsDir"),
                    size: Number(fm.get(i, "fileSize")) || 0,
                    modified: fm.get(i, "fileModified"),
                    ext: name.includes(".") ? name.slice(name.lastIndexOf(".") + 1).toLowerCase() : ""
                });
            }
            root.entries = out;
            if (root.landOn) {
                const k = root.shown.findIndex(e => e.name === root.landOn);
                root.index = Math.max(0, k);
                root.landOn = "";
            } else if (root.index >= root.shown.length) {
                root.index = Math.max(0, root.shown.length - 1);
            }
        }
    }

    function reload(): void {
        const f = root.folder;
        fm.folder = "";
        fm.folder = "file://" + f;
    }

    function iconFor(e: var): string {
        if (!e)
            return "draft";
        if (e.dir)
            return "folder";
        if (root.videoExt.includes(e.ext))
            return "movie";
        if (root.imageExt.includes(e.ext))
            return "image";
        if (root.audioExt.includes(e.ext))
            return "music_note";
        if (["srt", "ass", "ssa", "vtt", "sub", "idx", "sup", "ttml", "dfxp", "sbv", "smi", "lrc", "srv3", "json3"].includes(e.ext))
            return "subtitles";
        if (["zip", "gz", "7z", "rar", "tar", "xz", "zst", "bz2"].includes(e.ext))
            return "folder_zip";
        if (e.ext === "pdf")
            return "picture_as_pdf";
        if (["txt", "md", "json", "xml", "nfo", "log", "ini", "conf"].includes(e.ext))
            return "description";
        return "draft";
    }

    function kindOf(e: var): string {
        if (!e)
            return "";
        if (e.dir)
            return qsTr("Folder");
        const i = root.iconFor(e);
        const k = i === "movie" ? qsTr("Video") : i === "image" ? qsTr("Picture") : i === "music_note" ? qsTr("Audio") : i === "subtitles" ? qsTr("Subtitles") : i === "folder_zip" ? qsTr("Archive") : i === "picture_as_pdf" ? qsTr("PDF") : i === "description" ? qsTr("Text") : qsTr("File");
        return e.ext ? k + " · " + e.ext.toUpperCase() : k;
    }

    function fmtSize(b: real): string {
        if (b < 1024)
            return qsTr("%1 B").arg(b);
        const u = ["KB", "MB", "GB", "TB"];
        let i = -1;
        do {
            b /= 1024;
            i++;
        } while (b >= 1024 && i < u.length - 1)
        return (b >= 100 ? b.toFixed(0) : b.toFixed(1)) + " " + u[i];
    }

    function fmtDate(d: var): string {
        if (!d || isNaN(d.getTime?.()))
            return "";
        const now = new Date();
        if (d.toDateString() === now.toDateString())
            return qsTr("Today, %1").arg(Qt.formatTime(d, "HH:mm"));
        const y = new Date(now.getTime() - 86400000);
        if (d.toDateString() === y.toDateString())
            return qsTr("Yesterday, %1").arg(Qt.formatTime(d, "HH:mm"));
        return Qt.formatDate(d, d.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy");
    }

    // Pictures show themselves; videos show the thumbnail Dolphin made, when there is one.
    function thumbFor(e: var, large: bool): string {
        if (!e || e.dir)
            return "";
        if (root.imageExt.includes(e.ext))
            return "file://" + e.path;
        if (root.videoExt.includes(e.ext)) {
            const uri = "file://" + encodeURI(e.path).replace(/#/g, "%23").replace(/\?/g, "%3F");
            return "file://" + root.home + "/.cache/thumbnails/" + (large ? "large/" : "normal/") + Qt.md5(uri) + ".png";
        }
        return "";
    }

    // ------------------------------------------------------------------ places

    // Your Dolphin places (~/.local/share/user-places.xbel), else the usual folders.
    property var userPlaces: []

    FileView {
        path: root.home + "/.local/share/user-places.xbel"
        printErrors: false
        onLoaded: {
            const t = text();
            const out = [];
            const re = /<bookmark href="file:\/\/([^"]+)"[^>]*>\s*<title>([^<]*)<\/title>([\s\S]*?)<\/bookmark>/g;
            let m;
            while ((m = re.exec(t)) !== null) {
                if (/<bh:isHidden>true|IsHidden>true/i.test(m[3]))
                    continue;
                const p = decodeURIComponent(m[1]);
                const icon = /<bookmark:icon name="([^"]+)"/.exec(m[3])?.[1] ?? "";
                out.push({ label: m[2].replace(/&amp;/g, "&"), path: p, icon: root.placeIcon(p, icon) });
            }
            root.userPlaces = out;
        }
    }

    function placeIcon(p: string, kde: string): string {
        if (p === root.home)
            return "home";
        const n = p.slice(p.lastIndexOf("/") + 1).toLowerCase();
        if (n === "desktop")
            return "desktop_windows";
        if (n === "documents")
            return "description";
        if (n === "downloads")
            return "download";
        if (n === "music")
            return "music_note";
        if (n === "pictures")
            return "photo_library";
        if (n === "videos")
            return "video_library";
        if (kde.includes("network"))
            return "lan";
        return "folder";
    }

    readonly property var defaultPlaces: [
        { label: qsTr("Home"), path: root.home, icon: "home" },
        ...(Os.enabled ? [] : [{ label: qsTr("Desktop"), path: root.home + "/Desktop", icon: "desktop_windows" }]),
        { label: qsTr("Documents"), path: root.home + "/Documents", icon: "description" },
        { label: qsTr("Downloads"), path: root.home + "/Downloads", icon: "download" },
        { label: qsTr("Music"), path: root.home + "/Music", icon: "music_note" },
        { label: qsTr("Pictures"), path: root.home + "/Pictures", icon: "photo_library" },
        { label: qsTr("Videos"), path: root.home + "/Videos", icon: "video_library" }
    ]

    // Drives: what's mounted, with the room left.
    property var drives: []

    Process {
        running: true
        command: ["findmnt", "-J", "-o", "TARGET,FSTYPE,LABEL,SIZE,AVAIL", "-t", "ext4,ext3,btrfs,xfs,f2fs,ntfs,ntfs3,vfat,exfat,fuseblk,zfs,bcachefs"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                const walk = list => {
                    for (const f of list ?? []) {
                        const t = f.target;
                        if (t === "/" || /^\/(mnt|media|run\/media)\//.test(t))
                            out.push({ label: t === "/" ? qsTr("This PC") : (f.label || t.slice(t.lastIndexOf("/") + 1)), path: t, icon: /^\/(media|run\/media)\//.test(t) ? "usb" : "hard_drive", sub: f.avail && f.size ? qsTr("%1 free of %2").arg(f.avail).arg(f.size) : "" });
                        walk(f.children);
                    }
                };
                try {
                    walk(JSON.parse(text).filesystems);
                } catch (e) {}
                root.drives = out;
            }
        }
    }

    readonly property var sideRows: {
        const r = [];
        const add = (head, list) => {
            if (!list.length)
                return;
            r.push({ head: true, label: head });
            for (const p of list)
                r.push(p);
        };
        const mine = [];
        if (root.cfg.showsFolder)
            mine.push({ label: qsTr("TV shows"), path: root.cfg.showsFolder, icon: "live_tv" });
        if (root.cfg.moviesFolder)
            mine.push({ label: qsTr("Movies"), path: root.cfg.moviesFolder, icon: "movie" });
        add(qsTr("PLACES"), (root.userPlaces.length ? root.userPlaces : root.defaultPlaces).concat(mine));
        add(qsTr("DRIVES"), root.drives);
        add(qsTr("RECENT"), (root.cfg.pickerRecent ?? []).map(p => ({ label: p.slice(p.lastIndexOf("/") + 1) || p, path: p, icon: "history", sub: root.shortPath(p.replace(/\/[^/]+$/, "")) })));
        return r;
    }

    function sideStep(d: int): void {
        for (let k = root.sideIndex + d; k >= 0 && k < root.sideRows.length; k += d)
            if (!root.sideRows[k].head) {
                root.sideIndex = k;
                return;
            }
    }

    // ------------------------------------------------------------------ toolbar

    readonly property var crumbs: {
        const out = [];
        let p = root.folder;
        let label = "";
        if (p.startsWith(root.home)) {
            out.push({ label: qsTr("Home"), path: root.home });
            p = p.slice(root.home.length);
            label = root.home;
        } else {
            out.push({ label: "/", path: "/" });
            label = "";
        }
        for (const part of p.split("/").filter(x => x)) {
            label += "/" + part;
            out.push({ label: part, path: label });
        }
        return out;
    }

    readonly property var tools: [
        { id: "back", icon: "arrow_back", enabled: root.backStack.length > 0, tip: qsTr("Back") },
        { id: "forward", icon: "arrow_forward", enabled: root.forwardStack.length > 0, tip: qsTr("Forward") },
        { id: "up", icon: "arrow_upward", enabled: root.folder !== "/", tip: qsTr("Up") }
    ].concat(root.crumbs.map((c, i) => ({ id: "crumb", crumb: c, last: i === root.crumbs.length - 1, enabled: true }))).concat([
        { id: "search", icon: "search", enabled: true, tip: qsTr("Search") },
        { id: "view", icon: root.grid ? "view_list" : "grid_view", enabled: true, tip: root.grid ? qsTr("List") : qsTr("Grid") },
        { id: "more", icon: "tune", enabled: true, tip: qsTr("View options") }
    ])

    function runTool(t: var): void {
        if (!t?.enabled)
            return;
        switch (t.id) {
        case "back":
            root.back();
            break;
        case "forward":
            root.forward();
            break;
        case "up":
            root.up();
            break;
        case "crumb":
            root.go(t.crumb.path, "");
            break;
        case "search":
            root.startTyping("search");
            break;
        case "view":
            root.setView(root.grid ? "list" : "grid");
            break;
        case "more":
            root.openMenu();
            break;
        }
    }

    function setView(v: string): void {
        root.cfg.pickerView = v;
        TvConfig.save();
    }

    // ------------------------------------------------------------------ menu (≡)

    function openMenu(): void {
        const s = root.cfg.pickerSort;
        const e = [
            { id: "view", icon: root.grid ? "view_list" : "grid_view", label: root.grid ? qsTr("Show as a list") : qsTr("Show as a grid") },
            { id: "sort", icon: "sort", label: qsTr("Sort by"), value: s === "date" ? qsTr("Date") : s === "size" ? qsTr("Size") : s === "type" ? qsTr("Type") : qsTr("Name") },
            { id: "order", icon: root.cfg.pickerSortDesc ? "arrow_downward" : "arrow_upward", label: qsTr("Order"), value: root.cfg.pickerSortDesc ? (s === "name" || s === "type" ? qsTr("Z to A") : s === "date" ? qsTr("Newest first") : qsTr("Largest first")) : (s === "name" || s === "type" ? qsTr("A to Z") : s === "date" ? qsTr("Oldest first") : qsTr("Smallest first")) },
            { id: "hidden", icon: root.cfg.pickerHidden ? "visibility" : "visibility_off", label: qsTr("Hidden files"), value: root.cfg.pickerHidden ? qsTr("Shown") : qsTr("Hidden") }
        ];
        if (root.mode !== "folder")
            e.push({ id: "types", icon: "filter_alt", label: qsTr("File types"), value: root.allTypes ? qsTr("Every file") : root.mode === "video" ? qsTr("Videos") : root.mode === "image" ? qsTr("Pictures") : qsTr("Subtitles") });
        e.push({ id: "path", icon: "keyboard", label: qsTr("Go to a folder by typing its path") });
        e.push({ id: "reload", icon: "refresh", label: qsTr("Refresh") });
        root.menu = e;
        root.menuIndex = Math.min(root.menuIndex, e.length - 1);
    }

    function runMenu(i: int, dir: int): void {
        const e = root.menu?.[i];
        if (!e)
            return;
        const sorts = ["name", "date", "size", "type"];
        switch (e.id) {
        case "view":
            root.setView(root.grid ? "list" : "grid");
            break;
        case "sort":
            root.cfg.pickerSort = sorts[(sorts.indexOf(root.cfg.pickerSort) + (dir || 1) + 4) % 4];
            // Dates and sizes: newest and largest first is what's usually wanted.
            root.cfg.pickerSortDesc = root.cfg.pickerSort === "date" || root.cfg.pickerSort === "size";
            TvConfig.save();
            break;
        case "order":
            root.cfg.pickerSortDesc = !root.cfg.pickerSortDesc;
            TvConfig.save();
            break;
        case "hidden":
            root.cfg.pickerHidden = !root.cfg.pickerHidden;
            TvConfig.save();
            break;
        case "types":
            root.allTypes = !root.allTypes;
            break;
        case "path":
            root.menu = null;
            root.startTyping("path");
            return;
        case "reload":
            root.menu = null;
            root.reload();
            return;
        }
        root.openMenu();
    }

    // ------------------------------------------------------------------ typing

    function startTyping(m: string): void {
        root.typingMode = m;
        root.draft = m === "path" ? root.shortPath(root.folder) + "/" : root.search;
        keyboard.text = root.draft;
        keyboard.row = 1;
        keyboard.col = 0;
    }

    function typeText(t: string): void {
        keyboard.type(t);
    }

    function finishTyping(ok: bool): void {
        const m = root.typingMode;
        root.typingMode = "";
        if (m === "search") {
            root.search = ok ? root.draft.trim() : "";
            root.index = 0;
            root.zone = "main";
        } else if (m === "path" && ok) {
            const p = root.draft.trim().replace(/^~(?=\/|$)/, root.home);
            if (p) {
                pathCheck.target = p;
                pathCheck.command = ["test", "-d", p];
                pathCheck.running = true;
            }
        }
    }

    // Live search while typing.
    onDraftChanged: if (typingMode === "search") {
        search = draft.trim();
        index = 0;
    }

    Process {
        id: pathCheck

        property string target

        onExited: code => {
            if (code === 0)
                root.go(pathCheck.target, "");
            else
                root.showToast(qsTr("There's no folder at %1").arg(pathCheck.target));
        }
    }

    // ------------------------------------------------------------------ input

    backLabel: qsTr("Back")
    scrim: "none"
    hints: {
        if (root.typing)
            return [{ button: "options", label: qsTr("Done") }, { button: "back", label: qsTr("Cancel") }];
        if (root.menu)
            return [{ button: "accept", label: qsTr("Change") }, { button: "back", label: qsTr("Close") }];
        const h = [];
        if (root.zone === "tools")
            h.push({ button: "accept", label: qsTr("Select") });
        else if (root.zone === "side")
            h.push({ button: "accept", label: qsTr("Open") });
        else if (root.current)
            h.push({ button: "accept", label: root.current.dir ? qsTr("Open") : qsTr("Choose") });
        if (!root.filesOnly)
            h.push({ button: "x", label: qsTr("Use this folder") });
        h.push({ button: "details", label: qsTr("Search") });
        h.push({ button: "options", label: qsTr("View") });
        h.push({ button: "back", label: root.search ? qsTr("Clear search") : qsTr("Up") });
        return h;
    }

    function key(event: var): bool {
        if (root.typing || root.menu)
            return false;
        const ctrl = event.modifiers & Qt.ControlModifier;
        const alt = event.modifiers & Qt.AltModifier;
        if (ctrl && event.key === Qt.Key_H) {
            root.cfg.pickerHidden = !root.cfg.pickerHidden;
            TvConfig.save();
            return true;
        }
        if (ctrl && (event.key === Qt.Key_L || event.key === Qt.Key_G)) {
            root.startTyping("path");
            return true;
        }
        if (ctrl && event.key === Qt.Key_F) {
            root.startTyping("search");
            return true;
        }
        if (alt && event.key === Qt.Key_Left) {
            root.back();
            return true;
        }
        if (alt && event.key === Qt.Key_Right) {
            root.forward();
            return true;
        }
        if (alt && event.key === Qt.Key_Up) {
            root.up();
            return true;
        }
        if (event.key === Qt.Key_F5) {
            root.reload();
            return true;
        }
        if (event.key === Qt.Key_Home && !ctrl) {
            root.index = 0;
            root.zone = "main";
            return true;
        }
        if (event.key === Qt.Key_End) {
            root.index = Math.max(0, root.shown.length - 1);
            root.zone = "main";
            return true;
        }
        // Typing a letter starts a search (the letters the controller keys use excepted).
        const t = event.text;
        if (!ctrl && !alt && t.length === 1 && /^[A-Za-z0-9._\-\u00C0-\u024F]$/.test(t) && !/[xyioXYIO]/.test(t)) {
            root.startTyping("search");
            root.typeText(t);
            return true;
        }
        return false;
    }

    function nav(a: string): bool {
        if (root.typing) {
            if (a === "back") {
                root.finishTyping(false);
                return true;
            }
            if (a === "options") {
                root.finishTyping(true);
                return true;
            }
            keyboard.nav(a);
            return true;
        }
        if (root.menu) {
            switch (a) {
            case "up":
                root.menuIndex = Math.max(0, root.menuIndex - 1);
                break;
            case "down":
                root.menuIndex = Math.min(root.menu.length - 1, root.menuIndex + 1);
                break;
            case "left":
            case "right":
                if (root.menu[root.menuIndex]?.value !== undefined)
                    root.runMenu(root.menuIndex, a === "right" ? 1 : -1);
                break;
            case "accept":
                root.runMenu(root.menuIndex, 1);
                break;
            case "back":
            case "options":
                root.menu = null;
                break;
            }
            return true;
        }
        switch (a) {
        case "prevTab":
            root.back();
            return true;
        case "nextTab":
            root.forward();
            return true;
        case "options":
            root.openMenu();
            return true;
        case "details":
            root.startTyping("search");
            return true;
        case "x":
            if (!root.filesOnly)
                root.pick(root.folder);
            return true;
        case "back":
            if (root.search) {
                root.search = "";
                return true;
            }
            if (root.zone !== "main") {
                root.zone = "main";
                return true;
            }
            return root.up();
        }
        if (root.zone === "tools")
            return root.navTools(a);
        if (root.zone === "side")
            return root.navSide(a);
        return root.navMain(a);
    }

    function navTools(a: string): bool {
        switch (a) {
        case "left":
            root.toolIndex = Math.max(0, root.toolIndex - 1);
            return true;
        case "right":
            root.toolIndex = Math.min(root.tools.length - 1, root.toolIndex + 1);
            return true;
        case "down":
            root.zone = "main";
            return true;
        case "accept":
            root.runTool(root.tools[root.toolIndex]);
            return true;
        case "up":
            return true;
        }
        return false;
    }

    function navSide(a: string): bool {
        switch (a) {
        case "up":
            {
                const was = root.sideIndex;
                root.sideStep(-1);
                if (root.sideIndex === was) {
                    root.zone = "tools";
                    root.toolIndex = 0;
                }
                return true;
            }
        case "down":
            root.sideStep(1);
            return true;
        case "right":
            root.zone = "main";
            return true;
        case "accept":
            {
                const p = root.sideRows[root.sideIndex];
                if (p && !p.head) {
                    root.go(p.path, "");
                    root.zone = "main";
                }
                return true;
            }
        case "left":
            return true;
        }
        return false;
    }

    function navMain(a: string): bool {
        const n = root.shown.length;
        const c = root.cols;
        switch (a) {
        case "up":
            if (root.index - c >= 0) {
                root.index -= c;
            } else {
                root.zone = "tools";
                root.toolIndex = root.tools.findIndex(t => t.last) >= 0 ? root.tools.findIndex(t => t.last) : 0;
            }
            return true;
        case "down":
            if (root.index + c < n)
                root.index += c;
            else if (c > 1 && Math.floor(root.index / c) < Math.floor((n - 1) / c))
                root.index = n - 1;
            return true;
        case "left":
            if (c > 1 && root.index % c > 0) {
                root.index--;
                return true;
            }
            root.zone = "side";
            {
                const k = root.sideRows.findIndex(p => !p.head && p.path === root.folder);
                if (k >= 0)
                    root.sideIndex = k;
                else if (root.sideRows[root.sideIndex]?.head ?? true)
                    root.sideStep(1);
            }
            return true;
        case "right":
            if (c > 1 && root.index % c < c - 1 && root.index < n - 1)
                root.index++;
            return true;
        case "prevPage":
            root.index = Math.max(0, root.index - (c > 1 ? c * 3 : 10));
            return true;
        case "nextPage":
            root.index = Math.min(Math.max(0, n - 1), root.index + (c > 1 ? c * 3 : 10));
            return true;
        case "accept":
            root.open(root.index);
            return true;
        }
        return false;
    }

    // ------------------------------------------------------------------ look

    Rectangle {
        anchors.fill: parent
        color: Colours.palette.m3surfaceContainerLowest
    }

    // Title
    TText {
        x: 96
        y: 108
        width: 1100
        elide: Text.ElideRight
        text: root.title || (root.mode === "folder" ? qsTr("Choose a folder") : root.mode === "video" ? qsTr("Choose a video or a folder") : root.mode === "subtitle" ? qsTr("Choose a subtitle file") : qsTr("Choose a picture"))
        font.pixelSize: 44
        font.weight: 700
        font.letterSpacing: -0.9
    }

    // "Use this folder", for the mouse (X on the controller).
    PillButton {
        x: 1920 - 96 - width
        y: 110
        visible: !root.filesOnly
        text: qsTr("Use this folder")
        icon: ""
        button: "x"
        primary: true
        fontSize: 20
        onClicked: root.pick(root.folder)
    }

    // Toolbar: back, forward, up, the path, search, view, options
    Item {
        id: toolbar

        x: 96
        y: 186
        width: 1728
        height: 56

        Row {
            id: toolRow

            height: parent.height
            spacing: 8

            Repeater {
                model: root.tools

                Rectangle {
                    id: tool

                    required property var modelData
                    required property int index
                    readonly property bool on: root.zone === "tools" && root.toolIndex === index && !root.typing && !root.menu
                    readonly property bool isCrumb: modelData.id === "crumb"

                    // The search box, view and options sit at the right end.
                    visible: !["search", "view", "more"].includes(modelData.id)
                    width: isCrumb ? crumbText.implicitWidth + 32 : 52
                    height: 52
                    radius: 26
                    anchors.verticalCenter: parent?.verticalCenter
                    opacity: modelData.enabled ? 1 : 0.35
                    color: on ? Colours.palette.m3secondaryContainer : isCrumb && modelData.last ? Qt.alpha(Colours.palette.m3onSurface, 0.1) : Qt.alpha(Colours.palette.m3onSurface, toolArea.containsMouse ? 0.12 : 0.04)

                    FocusRing {
                        anchors.fill: parent
                        radius: height / 2
                        shown: tool.on
                    }

                    Symbol {
                        anchors.centerIn: parent
                        visible: !tool.isCrumb
                        text: tool.modelData.icon ?? ""
                        size: 26
                        color: tool.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }

                    TText {
                        id: crumbText

                        anchors.centerIn: parent
                        visible: tool.isCrumb
                        text: tool.modelData.crumb?.label ?? ""
                        font.pixelSize: 18
                        font.weight: tool.modelData.last ? 600 : 500
                        color: tool.on ? Colours.palette.m3onSecondaryContainer : Qt.alpha(Colours.palette.m3onSurface, tool.modelData.last ? 1 : 0.75)
                    }

                    MouseArea {
                        id: toolArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: tool.modelData.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.runTool(tool.modelData)
                    }
                }
            }
        }

        // Right end: search, view, options
        Row {
            anchors.right: parent.right
            height: parent.height
            spacing: 8

            Rectangle {
                id: searchBox

                readonly property int at: root.tools.findIndex(t => t.id === "search")
                readonly property bool on: root.zone === "tools" && root.toolIndex === at && !root.typing && !root.menu

                anchors.verticalCenter: parent.verticalCenter
                width: 340
                height: 52
                radius: 26
                color: root.typingMode === "search" ? Colours.palette.m3surfaceContainerHigh : on ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, searchArea.containsMouse ? 0.12 : 0.06)
                border.width: root.typingMode === "search" ? 2 : 0
                border.color: Colours.palette.m3primary

                FocusRing {
                    anchors.fill: parent
                    radius: height / 2
                    shown: searchBox.on
                }

                Symbol {
                    x: 16
                    anchors.verticalCenter: parent.verticalCenter
                    text: "search"
                    size: 24
                    color: Qt.alpha(Colours.palette.m3onSurface, 0.75)
                }

                TText {
                    x: 50
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 66
                    elide: Text.ElideLeft
                    text: root.search || (root.typingMode === "search" ? "" : qsTr("Search this folder"))
                    font.pixelSize: 18
                    color: root.search ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.5)
                }

                MouseArea {
                    id: searchArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.IBeamCursor
                    onClicked: root.startTyping("search")
                }
            }

            Repeater {
                model: root.tools.filter(t => t.id === "view" || t.id === "more")

                Rectangle {
                    id: rt

                    required property var modelData
                    readonly property int at: root.tools.findIndex(t => t.id === modelData.id)
                    readonly property bool on: root.zone === "tools" && root.toolIndex === at && !root.typing && !root.menu

                    anchors.verticalCenter: parent?.verticalCenter
                    width: 52
                    height: 52
                    radius: 26
                    color: on ? Colours.palette.m3secondaryContainer : Qt.alpha(Colours.palette.m3onSurface, rtArea.containsMouse ? 0.12 : 0.06)

                    FocusRing {
                        anchors.fill: parent
                        radius: height / 2
                        shown: rt.on
                    }

                    Symbol {
                        anchors.centerIn: parent
                        text: rt.modelData.icon
                        size: 26
                        color: rt.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }

                    MouseArea {
                        id: rtArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runTool(rt.modelData)
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ sidebar
    ListView {
        id: sideList

        x: 96 - 8
        y: 266
        width: 336
        height: 1080 - y - 110
        clip: true
        layer.enabled: true
        layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
        layer.effect: EdgeFade {
            view: sideList
        }
        spacing: 2
        leftMargin: 8
        rightMargin: 8
        model: root.sideRows
        currentIndex: root.sideIndex
        highlight: Item {}
        highlightFollowsCurrentItem: true
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 80
        preferredHighlightEnd: height - 80
        highlightMoveDuration: 200

        delegate: Item {
            id: srow

            required property var modelData
            required property int index
            readonly property bool on: root.zone === "side" && root.sideIndex === index && !root.typing && !root.menu
            readonly property bool here: !modelData.head && modelData.path === root.folder

            width: sideList.width - 16
            height: modelData.head ? 40 : (modelData.sub ? 60 : 50)

            TText {
                visible: !!srow.modelData.head
                x: 14
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                text: srow.modelData.label
                font.pixelSize: 13
                font.weight: 700
                font.letterSpacing: 1.3
                color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
            }

            Rectangle {
                anchors.fill: parent
                visible: !srow.modelData.head
                radius: 16
                color: srow.on ? Colours.palette.m3secondaryContainer : srow.here ? Qt.alpha(Colours.palette.m3primary, 0.16) : sArea.containsMouse ? Qt.alpha(Colours.palette.m3onSurface, 0.08) : "transparent"

                FocusRing {
                    anchors.fill: parent
                    radius: 20
                    shown: srow.on
                }

                Symbol {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: srow.modelData.icon ?? "folder"
                    size: 24
                    fill: srow.here ? 1 : 0
                    color: srow.on ? Colours.palette.m3onSecondaryContainer : srow.here ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.8)
                }

                Column {
                    x: 52
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 62

                    TText {
                        width: parent.width
                        elide: Text.ElideRight
                        text: srow.modelData.label ?? ""
                        font.pixelSize: 18
                        font.weight: srow.here ? 600 : 500
                        color: srow.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }

                    TText {
                        width: parent.width
                        visible: !!srow.modelData.sub
                        elide: Text.ElideMiddle
                        text: srow.modelData.sub ?? ""
                        font.pixelSize: 13
                        color: Qt.alpha(srow.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface, 0.6)
                    }
                }

                MouseArea {
                    id: sArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.sideIndex = srow.index;
                        root.go(srow.modelData.path, "");
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ files
    Item {
        id: main

        x: 456
        y: 266
        width: 1000
        // While typing, the results stay above the keyboard.
        height: root.typing ? typeBox.y - y - 24 : 1080 - y - 110
        z: root.typing ? 10 : 0

        // Column heads (list), click to sort
        Item {
            id: heads

            width: parent.width
            height: 34
            visible: !root.grid

            Repeater {
                model: [
                    { id: "name", label: qsTr("Name"), x: 76 },
                    { id: "size", label: qsTr("Size"), x: main.width - 330 },
                    { id: "date", label: qsTr("Modified"), x: main.width - 190 }
                ]

                Item {
                    id: head

                    required property var modelData

                    x: modelData.x
                    width: headRow.implicitWidth
                    height: 30

                    Row {
                        id: headRow

                        spacing: 4

                        TText {
                            text: head.modelData.label
                            font.pixelSize: 14
                            font.weight: root.cfg.pickerSort === head.modelData.id ? 700 : 500
                            color: Qt.alpha(Colours.palette.m3onSurface, root.cfg.pickerSort === head.modelData.id ? 0.9 : 0.5)
                        }

                        Symbol {
                            visible: root.cfg.pickerSort === head.modelData.id
                            text: root.cfg.pickerSortDesc ? "arrow_downward" : "arrow_upward"
                            size: 16
                            color: Qt.alpha(Colours.palette.m3onSurface, 0.8)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (root.cfg.pickerSort === head.modelData.id)
                                root.cfg.pickerSortDesc = !root.cfg.pickerSortDesc;
                            else {
                                root.cfg.pickerSort = head.modelData.id;
                                root.cfg.pickerSortDesc = head.modelData.id === "date" || head.modelData.id === "size";
                            }
                            TvConfig.save();
                        }
                    }
                }
            }
        }

        ListView {
            id: list

            // 6 px around the rows inside the clip: the focus ring sits outside a row.
            x: -6
            y: heads.height - 6
            width: parent.width + 12
            height: parent.height - y + 6
            leftMargin: 6
            rightMargin: 6
            topMargin: 6
            bottomMargin: 6
            visible: !root.grid
            clip: true
            layer.enabled: true
            layer.textureSize: Qt.size(Math.ceil(width * TvState.pixelScale), Math.ceil(height * TvState.pixelScale))
            layer.effect: EdgeFade {
                view: list
            }
            spacing: 4
            model: root.grid ? [] : root.shown
            currentIndex: root.index
            highlight: Item {}
            highlightFollowsCurrentItem: true
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: 120
            preferredHighlightEnd: height - 120
            highlightMoveDuration: 160
            boundsBehavior: Flickable.StopAtBounds

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index
                readonly property bool on: root.index === index && root.zone === "main" && !root.typing && !root.menu
                readonly property bool sel: root.index === index
                readonly property bool usable: modelData.dir || root.mode === "folder" || root.allTypes || root.modeExt.includes(modelData.ext)

                width: list.width - 12
                height: 58
                radius: 16
                color: row.on ? Colours.palette.m3secondaryContainer : row.sel ? Qt.alpha(Colours.palette.m3onSurface, 0.1) : rowArea.containsMouse ? Qt.alpha(Colours.palette.m3onSurface, 0.06) : "transparent"

                FocusRing {
                    anchors.fill: parent
                    radius: 20
                    shown: row.on
                }

                // Icon, or the picture / video thumbnail
                Item {
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44
                    height: 44

                    Symbol {
                        anchors.centerIn: parent
                        visible: rowThumb.status !== Image.Ready
                        text: root.iconFor(row.modelData)
                        size: 28
                        fill: row.modelData.dir ? 1 : 0
                        color: row.on ? Colours.palette.m3onSecondaryContainer : row.modelData.dir ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.7)
                    }

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: 8
                        color: "transparent"
                        visible: rowThumb.status === Image.Ready

                        Image {
                            id: rowThumb

                            anchors.fill: parent
                            source: root.thumbFor(row.modelData, false)
                            sourceSize.width: Math.ceil(88 * root.pixelScale)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                    }
                }

                TText {
                    x: 76
                    anchors.verticalCenter: parent.verticalCenter
                    width: main.width - 330 - 76 - 20
                    elide: Text.ElideMiddle
                    text: row.modelData.name
                    font.pixelSize: 20
                    font.weight: row.sel ? 600 : 400
                    color: row.on ? Colours.palette.m3onSecondaryContainer : Qt.alpha(Colours.palette.m3onSurface, row.usable ? 1 : 0.45)
                }

                TText {
                    x: main.width - 330
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.dir ? "" : root.fmtSize(row.modelData.size)
                    font.pixelSize: 16
                    color: Qt.alpha(row.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface, 0.6)
                }

                TText {
                    x: main.width - 190
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.fmtDate(row.modelData.modified)
                    font.pixelSize: 16
                    color: Qt.alpha(row.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface, 0.6)
                }

                MouseArea {
                    id: rowArea

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        const again = root.index === row.index && root.zone === "main";
                        root.index = row.index;
                        root.zone = "main";
                        if (again)
                            root.open(row.index);
                    }
                    onDoubleClicked: root.open(row.index)
                }
            }
        }

        GridView {
            id: gridView

            width: parent.width
            height: parent.height
            visible: root.grid
            clip: true
            cellWidth: width / root.cols
            cellHeight: 214
            model: root.grid ? root.shown : []
            currentIndex: root.index
            highlight: Item {}
            highlightFollowsCurrentItem: true
            highlightRangeMode: GridView.ApplyRange
            preferredHighlightBegin: 60
            preferredHighlightEnd: height - 220
            highlightMoveDuration: 180
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: cell

                required property var modelData
                required property int index
                readonly property bool on: root.index === index && root.zone === "main" && !root.typing && !root.menu
                readonly property bool sel: root.index === index

                width: gridView.cellWidth
                height: gridView.cellHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: 20
                    color: cell.on ? Colours.palette.m3secondaryContainer : cell.sel ? Qt.alpha(Colours.palette.m3onSurface, 0.1) : cellArea.containsMouse ? Qt.alpha(Colours.palette.m3onSurface, 0.06) : "transparent"

                    FocusRing {
                        anchors.fill: parent
                        radius: 24
                        shown: cell.on
                    }

                    Item {
                        id: cellArt

                        x: 14
                        y: 14
                        width: parent.width - 28
                        height: 124

                        Symbol {
                            anchors.centerIn: parent
                            visible: cellThumb.status !== Image.Ready
                            text: root.iconFor(cell.modelData)
                            size: 72
                            fill: cell.modelData.dir ? 1 : 0
                            color: cell.on ? Colours.palette.m3onSecondaryContainer : cell.modelData.dir ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.65)
                        }

                        ClippingRectangle {
                            anchors.fill: parent
                            radius: 12
                            color: "transparent"
                            visible: cellThumb.status === Image.Ready

                            Image {
                                id: cellThumb

                                anchors.fill: parent
                                source: root.thumbFor(cell.modelData, true)
                                sourceSize.width: Math.ceil(cellArt.width * root.pixelScale)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                            }
                        }
                    }

                    TText {
                        x: 10
                        y: cellArt.y + cellArt.height + 10
                        width: parent.width - 20
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WrapAnywhere
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        text: cell.modelData.name
                        font.pixelSize: 16
                        font.weight: cell.sel ? 600 : 400
                        color: cell.on ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
                    }

                    MouseArea {
                        id: cellArea

                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const again = root.index === cell.index && root.zone === "main";
                            root.index = cell.index;
                            root.zone = "main";
                            if (again)
                                root.open(cell.index);
                        }
                        onDoubleClicked: root.open(cell.index)
                    }
                }
            }
        }

        // Empty folder / nothing found
        Column {
            y: 60
            width: parent.width
            spacing: 10
            visible: root.shown.length === 0 && fm.status === FolderListModel.Ready

            Symbol {
                text: root.search ? "search_off" : "folder_open"
                size: 56
                color: Qt.alpha(Colours.palette.m3onSurface, 0.45)
            }

            TText {
                text: root.search ? qsTr("Nothing here matches “%1”").arg(root.search) : root.mode === "folder" ? qsTr("No folders here") : qsTr("Nothing here that fits")
                font.pixelSize: 26
                font.weight: 600
            }

            TText {
                width: parent.width
                wrapMode: Text.Wrap
                text: root.search ? qsTr("Press %1 to clear the search.").arg(Input.glyph("back")) : root.mode === "folder" ? qsTr("Press %1 to use this folder.").arg(Input.glyph("x")) : root.allTypes ? "" : qsTr("Only %1 are shown. Press %2 → File types to see every file.").arg(root.mode === "video" ? qsTr("videos") : root.mode === "image" ? qsTr("pictures") : qsTr("subtitle files")).arg(Input.glyph("options"))
                font.pixelSize: 18
                color: Qt.alpha(Colours.palette.m3onSurface, 0.6)
            }
        }
    }

    // ------------------------------------------------------------------ details
    Item {
        x: 1488
        y: 266
        width: 336
        height: 1080 - y - 110
        visible: root.current !== null

        Rectangle {
            id: preview

            width: parent.width
            height: 236
            radius: 24
            color: Qt.alpha(Colours.palette.m3onSurface, 0.06)

            Symbol {
                anchors.centerIn: parent
                visible: bigThumb.status !== Image.Ready
                text: root.iconFor(root.current)
                size: 110
                fill: root.current?.dir ? 1 : 0
                color: root.current?.dir ? Colours.palette.m3primary : Qt.alpha(Colours.palette.m3onSurface, 0.55)
            }

            ClippingRectangle {
                anchors.fill: parent
                radius: 24
                color: "transparent"
                visible: bigThumb.status === Image.Ready

                Image {
                    id: bigThumb

                    anchors.fill: parent
                    source: root.thumbFor(root.current, true)
                    sourceSize.width: Math.ceil(336 * root.pixelScale)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                }
            }
        }

        Column {
            y: preview.height + 22
            width: parent.width
            spacing: 6

            TText {
                width: parent.width
                text: root.current?.name ?? ""
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 3
                elide: Text.ElideRight
                font.pixelSize: 22
                font.weight: 700
            }

            TText {
                text: root.kindOf(root.current)
                font.pixelSize: 16
                color: Colours.palette.m3primary
            }

            Item {
                width: 1
                height: 8
            }

            Repeater {
                model: [
                    { k: qsTr("Size"), v: root.current && !root.current.dir ? root.fmtSize(root.current.size) : "" },
                    { k: qsTr("Modified"), v: root.current ? (root.current.modified ? Qt.formatDateTime(root.current.modified, "d MMM yyyy, HH:mm") : "") : "" },
                    { k: qsTr("In"), v: root.shortPath(root.folder) }
                ].filter(x => x.v)

                Column {
                    id: fact

                    required property var modelData

                    width: parent.width
                    bottomPadding: 6

                    TText {
                        text: fact.modelData.k.toUpperCase()
                        font.pixelSize: 12
                        font.weight: 700
                        font.letterSpacing: 1.2
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
                    }

                    TText {
                        width: parent.width
                        text: fact.modelData.v
                        wrapMode: Text.WrapAnywhere
                        maximumLineCount: 3
                        elide: Text.ElideMiddle
                        font.pixelSize: 17
                        color: Qt.alpha(Colours.palette.m3onSurface, 0.85)
                    }
                }
            }
        }

        TText {
            anchors.bottom: parent.bottom
            width: parent.width
            wrapMode: Text.Wrap
            text: (root.shown.length === 1 ? qsTr("1 item") : qsTr("%1 items").arg(root.shown.length)) + (root.search ? qsTr(" matching") : "") + (root.cfg.pickerHidden ? qsTr(" · hidden files shown") : "")
            font.pixelSize: 15
            color: Qt.alpha(Colours.palette.m3onSurface, 0.5)
        }
    }

    // ------------------------------------------------------------------ menu (≡)
    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colours.palette.m3scrim, 0.45)
        visible: root.menu !== null || root.typing
        z: 9

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onClicked: {
                if (root.typing)
                    root.finishTyping(root.typingMode === "search");
                else
                    root.menu = null;
            }
            onWheel: wheel => wheel.accepted = true
        }
    }

    Rectangle {
        z: 10
        anchors.right: parent.right
        anchors.rightMargin: 96
        y: 250
        width: 580
        height: menuCol.implicitHeight + 48
        radius: 32
        color: Colours.palette.m3surfaceContainer
        visible: root.menu !== null

        Column {
            id: menuCol

            x: 20
            y: 24
            width: parent.width - 40
            spacing: 4

            TText {
                x: 14
                bottomPadding: 10
                text: qsTr("View")
                font.pixelSize: 26
                font.weight: 700
            }

            Repeater {
                model: root.menu ?? []

                Rectangle {
                    id: mi

                    required property var modelData
                    required property int index
                    readonly property bool on: root.menuIndex === index

                    width: parent.width
                    height: 60
                    radius: 20
                    color: on ? Colours.palette.m3surfaceContainerHighest : "transparent"

                    FocusRing {
                        anchors.fill: parent
                        radius: 24
                        shown: mi.on
                    }

                    Symbol {
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: mi.modelData.icon
                        size: 26
                        color: Colours.palette.m3onSurface
                    }

                    TText {
                        x: 60
                        anchors.verticalCenter: parent.verticalCenter
                        text: mi.modelData.label
                        font.pixelSize: 19
                        font.weight: mi.on ? 600 : 500
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4
                        visible: mi.modelData.value !== undefined

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "chevron_left"
                            size: 24
                            color: Qt.alpha(Colours.palette.m3onSurface, mi.on ? 0.9 : 0.4)
                        }

                        TText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: mi.modelData.value ?? ""
                            font.pixelSize: 17
                            font.weight: 600
                            color: Colours.palette.m3primary
                        }

                        Symbol {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "chevron_right"
                            size: 24
                            color: Qt.alpha(Colours.palette.m3onSurface, mi.on ? 0.9 : 0.4)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: if (TvConfig.data.hoverFocus) root.menuIndex = mi.index
                        onClicked: root.runMenu(mi.index, 1)
                    }
                }
            }
        }
    }

    // ------------------------------------------------------------------ typing
    Rectangle {
        id: typeBox

        z: 10
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 110
        width: Math.max(760, keyboard.implicitWidth + 64)
        height: typeCol.implicitHeight + 56
        radius: 32
        color: Colours.palette.m3surfaceContainerHigh
        visible: root.typing

        Column {
            id: typeCol

            anchors.horizontalCenter: parent.horizontalCenter
            y: 28
            spacing: 18

            TText {
                text: root.typingMode === "path" ? qsTr("Go to a folder") : qsTr("Search this folder")
                font.pixelSize: 22
                font.weight: 600
            }

            Rectangle {
                width: Math.max(700, keyboard.implicitWidth)
                height: 60
                radius: 30
                color: Colours.palette.m3surfaceContainer
                border.width: 3
                border.color: Colours.palette.m3primary

                TText {
                    x: 24
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 48
                    elide: Text.ElideLeft
                    text: root.draft !== "" ? root.draft : (root.typingMode === "path" ? qsTr("/path/to/a/folder") : qsTr("Part of a name"))
                    font.pixelSize: 22
                    color: root.draft !== "" ? Colours.palette.m3onSurface : Qt.alpha(Colours.palette.m3onSurface, 0.5)
                }
            }

            Keyboard {
                id: keyboard

                anchors.horizontalCenter: parent.horizontalCenter
                text: root.draft
                onEdited: t => root.draft = t
                onDone: root.finishTyping(true)
            }
        }
    }

    // A short note (a path that doesn't exist ...)
    Rectangle {
        z: 11
        anchors.horizontalCenter: parent.horizontalCenter
        y: 960
        width: toastText.implicitWidth + 48
        height: 52
        radius: 26
        color: Colours.palette.m3inverseSurface
        opacity: root.toast !== "" ? 1 : 0
        visible: opacity > 0

        Behavior on opacity {
            NumberAnimation {
                duration: 180
            }
        }

        TText {
            id: toastText

            anchors.centerIn: parent
            text: root.toast
            font.pixelSize: 18
            color: Colours.palette.m3inverseOnSurface
        }
    }
}
