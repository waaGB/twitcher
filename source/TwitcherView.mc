import Toybox.Graphics;
import Toybox.WatchUi;
import Toybox.Lang;
import Toybox.Position;
import Toybox.Communications;
import Toybox.PersistedContent;
import Toybox.Timer;
import Toybox.Math;
import Toybox.Application;
import Toybox.System;

class TwitcherView extends WatchUi.View {

    const CAP = 24;
    const MAX_TRIES = 12;
    const NOTES_CAP = 10;
    const EASE = 0.18;

    const MARQ_GAP   = 44;
    const MARQ_PAUSE = 26;
    const MARQ_STEP  = 2;

    const TEAL       = 0x005555;
    const ORANGE     = 0xAA5500;
    const TEAL_MUTE  = 0x66BBBB;
    const AMBER_MUTE = 0xFFBB66;

    hidden var rowText = new [24];
    hidden var rowIcon = new [24];
    hidden var rowKind = new [24];
    hidden var rowSci  = new [24];
    hidden var rowCount = new [24];
    hidden var rowDate = new [24];
    hidden var rowLoc  = new [24];
    hidden var rows = 0;

    hidden var nName = new [12];
    hidden var nSci  = new [12];
    hidden var nCnt  = new [12];
    hidden var nDate = new [12];
    hidden var nLoc  = new [12];
    hidden var nearbyN = 0;

    hidden var status = "Locating...";
    hidden var timer = null;
    hidden var done = false;
    hidden var art = null;
    hidden var lastLat = null;
    hidden var lastLng = null;
    hidden var scroll = 0;
    hidden var visible = 5;
    hidden var tries = 0;
    hidden var colourMode = true;

    hidden var sel = -1;
    hidden var detail = -1;
    hidden var page = 0;
    hidden var detailFrom = 0;
    hidden var heroOn = false;
    hidden var heroShift = 0;
    hidden var touchUi = false;
    hidden var flash = null;
    hidden var mainCache = null;
    hidden var lastRowH = 32;
    hidden var lastW = 240;
    hidden var lastH = 240;
    hidden var heroCredit = "";

    hidden var colourT = 0.0;
    hidden var fadeTimer = null;

    hidden var marqOff = 0;
    hidden var marqMax = 0;
    hidden var marqTimer = null;

    function initialize() {
        View.initialize();
    }

    function onLayout(dc as Dc) as Void {
        art = {};
        art.put("gull", WatchUi.loadResource(Rez.Drawables.IconGull));
        art.put("duck", WatchUi.loadResource(Rez.Drawables.IconDuck));
        art.put("wader", WatchUi.loadResource(Rez.Drawables.IconWader));
        art.put("passerine", WatchUi.loadResource(Rez.Drawables.IconPasserine));
        art.put("corvid", WatchUi.loadResource(Rez.Drawables.IconCorvid));
        art.put("pigeon", WatchUi.loadResource(Rez.Drawables.IconPigeon));
        art.put("raptor", WatchUi.loadResource(Rez.Drawables.IconRaptor));
        art.put("heron", WatchUi.loadResource(Rez.Drawables.IconHeron));
        art.put("bird", WatchUi.loadResource(Rez.Drawables.IconBird));
        art.put("hero_na", WatchUi.loadResource(Rez.Drawables.HeroNA));
        art.put("hero_sa", WatchUi.loadResource(Rez.Drawables.HeroSA));
        art.put("hero_eu", WatchUi.loadResource(Rez.Drawables.HeroEU));
        art.put("hero_af", WatchUi.loadResource(Rez.Drawables.HeroAF));
        art.put("hero_as", WatchUi.loadResource(Rez.Drawables.HeroAS));
        art.put("hero_oc", WatchUi.loadResource(Rez.Drawables.HeroOC));
        art.put("hero_an", WatchUi.loadResource(Rez.Drawables.HeroAN));

        heroCredit = WatchUi.loadResource(Rez.Strings.HeroCredit);

        colourMode = false;
        try {
            var s = System.getDeviceSettings();
            if (s has :requiresBurnInProtection && s.requiresBurnInProtection == true) {
                colourMode = true;
            }
        } catch (e) {
            colourMode = false;
        }

        if (colourMode) {
            var want = prop("useColour");
            if (want != null && want == false) {
                colourMode = false;
            }
        }

        touchUi = prop("touchUi") == true;
        heroOn = colourMode;

        var rowH = rowHeight(dc);
        visible = (dc.getHeight() * 0.66).toNumber() / rowH;

        if (visible > 7) {
            visible = 7;
        }
        if (visible < 3) {
            visible = 3;
        }
    }

    hidden function rowHeight(dc) {
        var h = dc.getFontHeight(Graphics.FONT_XTINY) + 6;
        if (touchUi) {
            h = h + 14;
        }
        if (h < 32) {
            h = 32;
        }
        if (touchUi && h < 46) {
            h = 46;
        }
        return h;
    }

    function onShow() as Void {
        Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
        startTimer();
        fetchNearby();
    }

    hidden function startTimer() {
        tries = 0;
        if (timer != null) {
            timer.stop();
        }
        timer = new Timer.Timer();
        timer.start(method(:tick), 5000, true);
    }

    function onPosition(loc as Position.Info) as Void {
        if (!done) {
            fetchNearby();
        }
    }

    function tick() as Void {
        tries = tries + 1;
        heroShift = heroShift + 1;
        WatchUi.requestUpdate();

        if (tries > MAX_TRIES) {
            if (rows == 0) {
                status = "No GPS. MENU to retry";
            }
            finish();
            return;
        }

        if (!done) {
            fetchNearby();
        }
    }

    function refresh() as Void {
        rows = 0;
        nearbyN = 0;
        scroll = 0;
        sel = -1;
        detail = -1;
        page = 0;
        detailFrom = 0;
        flash = null;
        heroOn = colourMode;
        done = false;
        status = "Refreshing...";

        colourT = 0.0;
        stopFade();
        stopMarq();

        Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
        startTimer();

        WatchUi.requestUpdate();
        fetchNearby();
    }

    hidden function isBird(i) {
        if (i < 0 || i >= rows) {
            return false;
        }
        return rowKind[i].equals("bird") || rowKind[i].equals("birdalt");
    }

    hidden function isSelectable(i) {
        if (i < 0 || i >= rows) {
            return false;
        }
        var k = rowKind[i];
        return k.equals("bird") || k.equals("birdalt") ||
               k.equals("birdnote") || k.equals("notes") || k.equals("back");
    }

    function moveSel(n) as Void {
        if (detail >= 0) {
            return;
        }
        if (heroOn && colourMode && rows == 0) {
            heroOn = false;
            WatchUi.requestUpdate();
            return;
        }
        if (rows == 0) {
            return;
        }

        var i = sel;

        while (true) {
            i = i + n;
            if (i < 0 || i >= rows) {
                return;
            }
            if (isSelectable(i)) {
                break;
            }
        }

        sel = i;

        if (sel < scroll + 1) {
            scroll = sel - 1;
        }
        if (sel > scroll + visible - 2) {
            scroll = sel - visible + 2;
        }

        var maxScroll = rows - visible;
        if (maxScroll < 0) {
            maxScroll = 0;
        }
        if (scroll > maxScroll) {
            scroll = maxScroll;
        }
        if (scroll < 0) {
            scroll = 0;
        }

        startFade();
        WatchUi.requestUpdate();
    }

    hidden function stopMarq() {
        if (marqTimer != null) {
            marqTimer.stop();
            marqTimer = null;
        }
        marqOff = 0;
        marqMax = 0;
    }

    function marqTick() as Void {
        marqOff = marqOff + MARQ_STEP;

        if (marqOff > marqMax) {
            marqOff = -(MARQ_PAUSE * MARQ_STEP);
        }

        WatchUi.requestUpdate();
    }

    hidden function loadNotes() {
        var v = null;
        try {
            v = Application.Storage.getValue("notes");
        } catch (e) {
            v = null;
        }
        if (v instanceof Lang.Array) {
            return v;
        }
        return new [0];
    }

    hidden function saveNotes(notes) {
        try {
            Application.Storage.setValue("notes", notes);
        } catch (e) {
        }
    }

    hidden function noteIndexOf(notes, name) {
        for (var i = 0; i < notes.size(); i++) {
            var d = notes[i];
            if (d instanceof Lang.Dictionary) {
                var n = d.get("name");
                if (n != null && n.equals(name)) {
                    return i;
                }
            }
        }
        return -1;
    }

    hidden function notesCount() {
        return loadNotes().size();
    }

    hidden function refreshNotesRow() {
        if (page != 0) {
            return;
        }
        for (var i = 0; i < rows; i++) {
            if (rowKind[i].equals("notes")) {
                rowText[i] = "NOTES (" + notesCount() + ")";
                return;
            }
        }
        if (rows < CAP) {
            addRow("NOTES (" + notesCount() + ")", null, "notes", "", "", "", "");
        }
    }

    hidden function cacheMain() {
        mainCache = new [rows];
        for (var i = 0; i < rows; i++) {
            mainCache[i] = {
                "text" => rowText[i], "icon" => rowIcon[i], "kind" => rowKind[i],
                "sci" => rowSci[i], "cnt" => rowCount[i],
                "date" => rowDate[i], "loc" => rowLoc[i]
            };
        }
    }

    hidden function restoreMain() {
        rows = 0;
        if (mainCache != null) {
            for (var i = 0; i < mainCache.size(); i++) {
                var d = mainCache[i];
                addRow(d.get("text"), d.get("icon"), d.get("kind"),
                    d.get("sci"), d.get("cnt"), d.get("date"), d.get("loc"));
            }
        }
    }

    function showNotes() as Void {
        cacheMain();
        rows = 0;
        scroll = 0;
        sel = -1;
        detail = -1;
        flash = null;
        page = 1;

        addRow("NOTES", null, "head", "", "", "", "");

        var notes = loadNotes();
        for (var i = 0; i < notes.size(); i++) {
            var d = notes[i];
            var name = str(d.get("name"));
            addRow(name, groupFor(name), "birdnote",
                str(d.get("sci")), str(d.get("cnt")),
                str(d.get("date")), str(d.get("loc")));
        }

        if (notes.size() == 0) {
            addRow("Nothing saved yet", null, "foot", "", "", "", "");
        }

        addRow("BACK", null, "back", "", "", "", "");

        for (var i = 0; i < rows; i++) {
            if (isSelectable(i)) {
                sel = i;
                break;
            }
        }

        WatchUi.requestUpdate();
    }

    function showMain() as Void {
        page = 0;
        detail = -1;
        detailFrom = 0;
        flash = null;
        sel = -1;
        scroll = 0;
        restoreMain();

        for (var i = 0; i < rows; i++) {
            if (isBird(i)) {
                sel = i;
                break;
            }
        }

        WatchUi.requestUpdate();
    }

    function onSelectPressed() as Void {
        if (rows == 0) {
            if (heroOn && colourMode) {
                heroOn = false;
                WatchUi.requestUpdate();
            }
            return;
        }
        if (detail >= 0 || sel < 0 || sel >= rows) {
            return;
        }

        var k = rowKind[sel];

        if (k.equals("notes")) {
            showNotes();
            return;
        }
        if (k.equals("back")) {
            showMain();
            return;
        }
        if (isBird(sel) || k.equals("birdnote")) {
            detail = sel;
            detailFrom = page;
            flash = null;
            marqOff = -(MARQ_PAUSE * MARQ_STEP);
            marqMax = 0;

            if (marqTimer == null) {
                marqTimer = new Timer.Timer();
                marqTimer.start(method(:marqTick), 50, true);
            }

            WatchUi.requestUpdate();
        }
    }

    function onBackPressed() as Boolean {
        if (detail >= 0) {
            detail = -1;
            flash = null;
            stopMarq();
            WatchUi.requestUpdate();
            return true;
        }
        if (page == 1) {
            showMain();
            return true;
        }
        return false;
    }

    function onMenuPressed() as Boolean {
        if (detail >= 0) {
            var name = rowText[detail];
            var notes = loadNotes();
            var idx = noteIndexOf(notes, name);

            if (idx >= 0) {
                var nn = new [0];
                for (var i = 0; i < notes.size(); i++) {
                    if (i != idx) {
                        nn.add(notes[i]);
                    }
                }
                saveNotes(nn);
                flash = "Removed from notes";

                if (detailFrom == 1) {
                    detail = -1;
                    stopMarq();
                    showNotes();
                    return true;
                }
                refreshNotesRow();
            } else {
                if (notes.size() >= NOTES_CAP) {
                    flash = "Notes full (" + NOTES_CAP + " max)";
                } else {
                    notes.add({
                        "name" => name, "sci" => rowSci[detail],
                        "cnt" => rowCount[detail], "date" => rowDate[detail],
                        "loc" => rowLoc[detail]
                    });
                    saveNotes(notes);
                    flash = "Added to notes";
                    refreshNotesRow();
                }
            }

            WatchUi.requestUpdate();
            return true;
        }

        if (page == 1) {
            return true;
        }

        refresh();
        return true;
    }

    function tapAt(y) as Void {
        if (!touchUi || rows == 0 || detail >= 0) {
            return;
        }
        if (heroOn && colourMode) {
            heroOn = false;
            WatchUi.requestUpdate();
            return;
        }

        var rowH = lastRowH;
        var shown = visible;
        if (shown > rows) {
            shown = rows;
        }
        var cy = lastH / 2;
        var startY = cy - ((shown * rowH) / 2);
        var i = ((y - startY).toNumber() / rowH);
        if (i < 0) {
            i = 0;
        }
        var idx = scroll + i;
        if (idx >= rows) {
            idx = rows - 1;
        }
        if (idx < 0 || !isSelectable(idx)) {
            return;
        }

        if (idx == sel) {
            onSelectPressed();
            return;
        }

        sel = idx;
        if (sel < scroll + 1) {
            scroll = sel - 1;
        }
        if (sel > scroll + visible - 2) {
            scroll = sel - visible + 2;
        }
        var maxScroll = rows - visible;
        if (maxScroll < 0) {
            maxScroll = 0;
        }
        if (scroll > maxScroll) {
            scroll = maxScroll;
        }
        if (scroll < 0) {
            scroll = 0;
        }
        startFade();
        WatchUi.requestUpdate();
    }

    hidden function altStart() {
        for (var i = 0; i < rows; i++) {
            if (rowKind[i].equals("headalt")) {
                return i;
            }
        }
        return -1;
    }

    hidden function altProgress() {
        var alt = altStart();

        if (alt < 0) {
            return 0.0;
        }

        var p = (scroll + visible - alt).toFloat() / visible.toFloat();

        if (p < 0.0) {
            p = 0.0;
        }
        if (p > 1.0) {
            p = 1.0;
        }
        return p;
    }

    hidden function stopFade() {
        if (fadeTimer != null) {
            fadeTimer.stop();
            fadeTimer = null;
        }
    }

    hidden function startFade() {
        if (!colourMode) {
            colourT = altProgress();
            return;
        }

        if (fadeTimer == null) {
            fadeTimer = new Timer.Timer();
            fadeTimer.start(method(:fadeTick), 33, true);
        }
    }

    function fadeTick() as Void {
        var target = altProgress();
        var diff = target - colourT;

        if (diff < 0.004 && diff > -0.004) {
            colourT = target;
            stopFade();
        } else {
            colourT = colourT + (diff * EASE);
        }

        WatchUi.requestUpdate();
    }

    hidden function blend(a, b, t) {
        var ar = (a >> 16) & 0xFF;
        var ag = (a >> 8) & 0xFF;
        var ab = a & 0xFF;

        var br = (b >> 16) & 0xFF;
        var bg = (b >> 8) & 0xFF;
        var bb = b & 0xFF;

        var r = (ar + ((br - ar) * t)).toNumber();
        var g = (ag + ((bg - ag) * t)).toNumber();
        var bl = (ab + ((bb - ab) * t)).toNumber();

        if (r < 0) { r = 0; }
        if (r > 255) { r = 255; }
        if (g < 0) { g = 0; }
        if (g > 255) { g = 255; }
        if (bl < 0) { bl = 0; }
        if (bl > 255) { bl = 255; }

        return (r << 16) | (g << 8) | bl;
    }

    hidden function prop(key) {
        var v = null;
        try {
            v = Application.Properties.getValue(key);
        } catch (e) {
            v = null;
        }
        return v;
    }

    hidden function cleanKey() {
        var v = prop("apiKey");
        if (v == null) {
            return "";
        }

        var s = v.toString();
        var out = "";

        for (var i = 0; i < s.length(); i++) {
            var c = s.substring(i, i + 1);
            if (!c.equals(" ") && !c.equals("\n") && !c.equals("\r") && !c.equals("\t")) {
                out = out + c;
            }
        }
        return out;
    }

    hidden function num(key, fallback, lo, hi) {
        var v = prop(key);
        var n = fallback;

        if (v != null) {
            try {
                n = v.toNumber();
            } catch (e) {
                n = fallback;
            }
        }

        if (n == null) {
            n = fallback;
        }
        if (n < lo) {
            n = lo;
        }
        if (n > hi) {
            n = hi;
        }
        return n;
    }

    hidden function normalize(name) {
        var n = name.toLower();
        var out = " ";
        for (var i = 0; i < n.length(); i++) {
            var c = n.substring(i, i + 1);
            if (c.equals("-") || c.equals("'") || c.equals("/")) {
                out = out + " ";
            } else {
                out = out + c;
            }
        }
        return out + " ";
    }

    hidden function hasWord(hay, words) {
        for (var i = 0; i < words.size(); i++) {
            if (hay.find(" " + words[i] + " ") != null) {
                return true;
            }
        }
        return false;
    }

    hidden function groupFor(name) {
        var n = normalize(name);

        if (hasWord(n, ["eagle", "hawk", "sparrowhawk", "goshawk", "falcon",
                        "kestrel", "buzzard", "harrier", "kite", "merlin",
                        "osprey", "owl", "peregrine", "hobby", "boobook",
                        "caracara", "vulture", "condor", "kookaburra",
                        "kingfisher"])) {
            return "raptor";
        }
        if (hasWord(n, ["gull", "tern", "kittiwake", "skua", "noddy",
                        "albatross", "petrel", "shearwater", "gannet",
                        "booby", "frigatebird", "jaeger"])) {
            return "gull";
        }
        if (hasWord(n, ["duck", "mallard", "teal", "wigeon", "goose", "swan",
                        "shelduck", "pochard", "gadwall", "shoveler", "eider",
                        "scoter", "merganser", "goosander", "grebe", "coot",
                        "moorhen", "cormorant", "shag", "pintail", "pelican",
                        "swamphen", "gallinule", "darter", "bufflehead",
                        "canvasback", "goldeneye", "loon"])) {
            return "duck";
        }
        if (hasWord(n, ["sandpiper", "plover", "godwit", "curlew", "redshank",
                        "greenshank", "dunlin", "turnstone", "oystercatcher",
                        "avocet", "snipe", "lapwing", "stint", "whimbrel",
                        "sanderling", "ruff", "knot", "stilt", "dowitcher",
                        "yellowlegs", "willet", "killdeer", "phalarope",
                        "dotterel", "tattler"])) {
            return "wader";
        }
        if (hasWord(n, ["heron", "egret", "bittern", "stork", "spoonbill",
                        "crane", "ibis", "brolga", "jabiru"])) {
            return "heron";
        }
        if (hasWord(n, ["crow", "rook", "jackdaw", "magpie", "jay", "raven",
                        "chough", "currawong", "butcherbird", "treepie",
                        "nutcracker"])) {
            return "corvid";
        }
        if (hasWord(n, ["pigeon", "dove", "bronzewing"])) {
            return "pigeon";
        }
        if (hasWord(n, ["warbler", "tit", "finch", "chaffinch", "greenfinch",
                        "goldfinch", "sparrow", "wagtail", "pipit", "thrush",
                        "robin", "wren", "starling", "blackbird", "chat",
                        "bunting", "lark", "skylark", "swallow", "martin",
                        "swift", "dunnock", "goldcrest", "nuthatch",
                        "treecreeper", "flycatcher", "redstart", "wheatear",
                        "shrike", "blackcap", "chiffchaff", "whitethroat",
                        "honeyeater", "fairywren", "thornbill", "silvereye",
                        "friarbird", "wattlebird", "miner", "whistler",
                        "fantail", "gerygone", "scrubwren", "cuckooshrike",
                        "woodswallow", "figbird", "oriole", "cardinal",
                        "chickadee", "junco", "towhee", "vireo", "waxwing",
                        "phoebe", "kinglet", "bushtit", "titmouse",
                        "grackle"])) {
            return "passerine";
        }
        return "bird";
    }

    hidden function request(path, cb) {
        var key = cleanKey();

        if (key.length() < 4) {
            status = "No API Key\nSee Store Description";
            finish();
            return false;
        }

        var info = Position.getInfo();
        var pos = null;

        if (info != null) {
            pos = info.position;
        }

        if (pos == null) {
            if (rows == 0) {
                status = "Waiting for GPS";
            }
            WatchUi.requestUpdate();
            return false;
        }

        var deg = pos.toDegrees();

        if (deg[0] == 0 && deg[1] == 0) {
            if (rows == 0) {
                status = "Waiting for GPS";
            }
            WatchUi.requestUpdate();
            return false;
        }

        if (deg[0] < -90 || deg[0] > 90 || deg[1] < -180 || deg[1] > 180) {
            if (rows == 0) {
                status = "Waiting for GPS";
            }
            WatchUi.requestUpdate();
            return false;
        }

        lastLat = deg[0];
        lastLng = deg[1];

        var params = {};
        params.put("lat", deg[0].format("%.4f"));
        params.put("lng", deg[1].format("%.4f"));
        params.put("dist", num("searchRadius", 15, 1, 50).format("%d"));
        params.put("back", num("daysBack", 7, 1, 30).format("%d"));
        params.put("maxResults", "10");
        params.put("cat", "species");

        var headers = {};
        headers.put("X-eBirdApiToken", key);

        var options = {};
        options.put(:method, Communications.HTTP_REQUEST_METHOD_GET);
        options.put(:headers, headers);
        options.put(:responseType, Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON);

        Communications.makeWebRequest("https://api.ebird.org/v2/" + path,
            params, options, cb);
        return true;
    }

    function fetchNearby() as Void {
        if (request("data/obs/geo/recent", method(:onNearby))) {
            if (rows == 0) {
                status = "Loading...";
            }
            WatchUi.requestUpdate();
        }
    }

    hidden function str(v) {
        if (v == null) {
            return "";
        }
        return v.toString();
    }

    hidden function isHybrid(name) {
        if (name.find(" x ") != null) {
            return true;
        }
        if (name.find(" sp.") != null) {
            return true;
        }
        if (name.find("/") != null) {
            return true;
        }
        return false;
    }

    function onNearby(responseCode as Number, data as Null or Dictionary or String or PersistedContent.Iterator) as Void {
        if (responseCode == 200) {
            nearbyN = 0;

            if (data instanceof Lang.Array) {
                for (var i = 0; i < data.size(); i++) {
                    if (nearbyN < 12) {
                        var obs = data[i];
                        var valid = obs["obsValid"];

                        if (valid != null && valid == true) {
                            var name = obs["comName"];

                            if (name != null && !isHybrid(name)) {
                                var dup = false;
                                for (var j = 0; j < nearbyN; j++) {
                                    if (nName[j].equals(name)) {
                                        dup = true;
                                    }
                                }
                                if (!dup) {
                                    nName[nearbyN] = name;
                                    nSci[nearbyN]  = str(obs["sciName"]);
                                    nCnt[nearbyN]  = str(obs["howMany"]);
                                    nDate[nearbyN] = str(obs["obsDt"]);
                                    nLoc[nearbyN]  = str(obs["locName"]);
                                    nearbyN = nearbyN + 1;
                                }
                            }
                        }
                    }
                }
            }

            if (nearbyN > 0) {
                build(null, 0);
                WatchUi.requestUpdate();
                request("data/obs/geo/recent/notable", method(:onNotable));
            } else {
                status = "No birds";
                finish();
            }
            return;
        }

        if (responseCode == 403) {
            status = "Bad API key";
            finish();
            return;
        }

        if (responseCode == 400) {
            status = "Bad request";
            finish();
            return;
        }

        if (rows == 0) {
            status = "No phone link (" + responseCode + ")";
        }
        WatchUi.requestUpdate();
    }

    function onNotable(responseCode as Number, data as Null or Dictionary or String or PersistedContent.Iterator) as Void {
        build((responseCode == 200) ? data : null, 8);
        finish();
    }

    hidden function build(notableData, cap) {
        rows = 0;

        if (nearbyN > 0) {
            addRow("NEARBY", null, "head", "", "", "", "");

            for (var i = 0; i < nearbyN; i++) {
                addRow(nName[i], groupFor(nName[i]), "bird",
                    nSci[i], nCnt[i], nDate[i], nLoc[i]);
            }
        }

        var added = 0;

        if (notableData instanceof Lang.Array && cap > 0) {
            for (var i = 0; i < notableData.size(); i++) {
                if (added < cap) {
                    var obs = notableData[i];
                    var valid = obs["obsValid"];

                    if (valid != null && valid == true) {
                        var name = obs["comName"];

                        if (name != null && !isHybrid(name)) {
                            var dup = false;
                            for (var j = 0; j < rows; j++) {
                                if (isBird(j) && rowText[j].equals(name)) {
                                    dup = true;
                                }
                            }

                            if (!dup) {
                                if (added == 0) {
                                    addRow("UNUSUAL", null, "headalt", "", "", "", "");
                                }
                                addRow(name, groupFor(name), "birdalt",
                                    str(obs["sciName"]), str(obs["howMany"]),
                                    str(obs["obsDt"]), str(obs["locName"]));
                                added = added + 1;
                            }
                        }
                    }
                }
            }
        }

        if (rows > 0) {
            status = null;
            heroOn = false;

            if (nearbyN > 0) {
                try {
                    Application.Storage.setValue("lastTop", nName[0]);
                } catch (e) {
                }
            }

            if (lastLat != null) {
                addRow(lastLat.format("%.3f") + ", " + lastLng.format("%.3f"),
                    null, "foot", "", "", "", "");
            }
            addRow("eBird / Cornell Lab", null, "foot", "", "", "", "");
            addRow("MENU to refresh", null, "foot", "", "", "", "");
            addRow("NOTES (" + notesCount() + ")", null, "notes", "", "", "", "");

            if (sel < 0) {
                for (var i = 0; i < rows; i++) {
                    if (isBird(i)) {
                        sel = i;
                        break;
                    }
                }
            }
        }
    }

    hidden function addRow(text, icon, kind, sci, cnt, date, loc) {
        if (rows < CAP) {
            rowText[rows]  = text;
            rowIcon[rows]  = icon;
            rowKind[rows]  = kind;
            rowSci[rows]   = sci;
            rowCount[rows] = cnt;
            rowDate[rows]  = date;
            rowLoc[rows]   = loc;
            rows = rows + 1;
        }
    }

    hidden function finish() {
        done = true;
        if (timer != null) {
            timer.stop();
        }
        WatchUi.requestUpdate();
    }

    hidden function fit(dc, text, maxW) {
        if (dc.getTextWidthInPixels(text, Graphics.FONT_XTINY) <= maxW) {
            return text;
        }
        var s = text;
        while (s.length() > 2) {
            s = s.substring(0, s.length() - 1);
            if (dc.getTextWidthInPixels(s + ".", Graphics.FONT_XTINY) <= maxW) {
                return s + ".";
            }
        }
        return s;
    }

    hidden function marquee(dc, text, cx, y, maxW, colour, fh) {
        if (text.equals("")) {
            return;
        }

        var tw = dc.getTextWidthInPixels(text, Graphics.FONT_XTINY);

        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);

        if (tw <= maxW) {
            dc.drawText(cx, y, Graphics.FONT_XTINY, text,
                Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }

        var cycle = tw + MARQ_GAP;
        if (cycle > marqMax) {
            marqMax = cycle;
        }

        var off = marqOff;
        if (off < 0) {
            off = 0;
        }
        off = off % cycle;

        var left = cx - (maxW / 2);

        dc.setClip(left, y - 2, maxW, fh + 4);

        dc.drawText(left - off, y, Graphics.FONT_XTINY, text,
            Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(left - off + cycle, y, Graphics.FONT_XTINY, text,
            Graphics.TEXT_JUSTIFY_LEFT);

        dc.clearClip();
    }

    hidden function drawDetail(dc, cx, cy, fh, muted) {
        var i = detail;
        var lh = fh + 4;
        var maxW = (dc.getWidth() * 0.74).toNumber();

        var y = cy - (lh * 2) - 10;

        marquee(dc, rowText[i], cx, y, maxW, Graphics.COLOR_WHITE, fh);

        y = y + lh + 4;

        marquee(dc, rowSci[i], cx, y, maxW, muted, fh);

        y = y + lh + 6;

        var line = "";
        if (!rowCount[i].equals("")) {
            line = rowCount[i] + " seen";
        }
        if (!rowDate[i].equals("")) {
            var d = rowDate[i];
            if (d.length() > 10) {
                d = d.substring(0, 10);
            }
            if (line.equals("")) {
                line = d;
            } else {
                line = line + "  -  " + d;
            }
        }

        marquee(dc, line, cx, y, maxW, Graphics.COLOR_WHITE, fh);

        y = y + lh;

        marquee(dc, rowLoc[i], cx, y, maxW, muted, fh);

        var hintY = cy + (lh * 2) + 6;
        var h1 = flash;
        if (h1 == null) {
            if (detailFrom == 1 || noteIndexOf(loadNotes(), rowText[i]) >= 0) {
                h1 = "MENU: Remove from notes";
            } else {
                h1 = "MENU: Add to notes";
            }
        }

        dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, hintY, Graphics.FONT_XTINY, h1,
            Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(cx, hintY + lh, Graphics.FONT_XTINY, "BACK",
            Graphics.TEXT_JUSTIFY_CENTER);
    }

    hidden function continentKey() {
        if (lastLat == null || lastLng == null) {
            return "na";
        }
        var lat = lastLat;
        var lng = lastLng;

        if (lat < -60) {
            return "an";
        }
        if (lng >= -170 && lng < -30) {
            if (lat >= 8) {
                return "na";
            }
            return "sa";
        }
        if (lng >= -30 && lng < 60) {
            if (lat >= 15) {
                return "eu";
            }
            return "af";
        }
        if (lng >= 60 && lng < 180) {
            if (lat <= -10 && lng >= 110) {
                return "oc";
            }
            return "as";
        }
        return "na";
    }

    hidden function heroIconFor(key) {
        if (key.equals("eu")) { return "passerine"; }
        if (key.equals("af")) { return "wader"; }
        if (key.equals("as")) { return "heron"; }
        if (key.equals("oc")) { return "duck"; }
        if (key.equals("sa")) { return "raptor"; }
        if (key.equals("an")) { return "bird"; }
        return "bird";
    }

    hidden function heroAccentFor(key) {
        if (key.equals("eu")) { return 0x2E6B4F; }
        if (key.equals("af")) { return 0x8A6D1F; }
        if (key.equals("as")) { return 0x7A2E4D; }
        if (key.equals("oc")) { return 0x1F5F8A; }
        if (key.equals("sa")) { return 0x8A3B1F; }
        if (key.equals("an")) { return 0x666666; }
        return 0x3A6EA5;
    }

    hidden function greeting() {
        var hr = System.getClockTime().hour;
        if (hr < 12) {
            return "Good morning";
        }
        if (hr < 18) {
            return "Good afternoon";
        }
        return "Good evening";
    }

    hidden function drawHero(dc, muted) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var cy = h / 2;
        var key = continentKey();

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_BLACK);
        dc.clear();

        var off = (heroShift % 2 == 0) ? 3 : -3;
        var hero = art.get("hero_" + key);
        var havePhoto = false;
        var winTop = 0;
        var winH = 0;

        if (hero != null) {
            try {
                var m = (w * 0.09).toNumber();
                var winW = w - (2 * m);
                winH = winW;
                var maxWinH = (h * 0.60).toNumber();
                if (winH > maxWinH) {
                    winH = maxWinH;
                }
                winTop = ((h - winH) / 2) - (h * 0.05).toNumber();
                if (winTop < 4) {
                    winTop = 4;
                }
                var r = (winW * 0.14).toNumber();

                dc.setClip(m, winTop, winW, winH);
                dc.drawScaledBitmap(m + off - 3, winTop + off - 3, winW + 6, winH + 6, hero);
                dc.clearClip();

                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(m, winTop, r, r);
                dc.fillRectangle(w - m - r, winTop, r, r);
                dc.fillRectangle(m, winTop + winH - r, r, r);
                dc.fillRectangle(w - m - r, winTop + winH - r, r, r);

                dc.setPenWidth(2);
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.drawRoundedRectangle(m, winTop, winW, winH, r);
                dc.setPenWidth(1);

                havePhoto = true;
            } catch (e) {
                havePhoto = false;
            }
        }

        if (!havePhoto) {
            var side = w < h ? w : h;
            var box = (side * 0.62).toNumber();

            dc.setColor(heroAccentFor(key), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx, cy - (h * 0.06).toNumber(), (box / 2) + 10);

            var bmp = art.get(heroIconFor(key));
            if (bmp != null) {
                try {
                    dc.drawScaledBitmap(cx - box / 2 + off,
                        cy - (h * 0.06).toNumber() - box / 2 + off, box, box, bmp);
                } catch (e) {
                    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                    dc.drawBitmap(cx - 15 + off, cy - 60 + off, bmp);
                }
            }
        }

        var msg = status;
        if (msg == null) {
            msg = "Waiting for GPS";
        }

        var g = greeting();
        var font = Graphics.FONT_LARGE;
        if (dc.getTextWidthInPixels(g, font) > w - 24) {
            font = Graphics.FONT_MEDIUM;
        }

        var gY = cy + (h * 0.14).toNumber();
        if (havePhoto) {
            gY = winTop + winH + 8;
        }
        var fh = dc.getFontHeight(Graphics.FONT_XTINY);
        var gH = dc.getFontHeight(font);

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + 1, gY + 1, font, g, Graphics.TEXT_JUSTIFY_CENTER);
        dc.drawText(cx, gY + dc.getFontHeight(font) + 7, Graphics.FONT_XTINY,
            msg, Graphics.TEXT_JUSTIFY_CENTER);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, gY, font, g, Graphics.TEXT_JUSTIFY_CENTER);

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + 1, gY + gH + 7, Graphics.FONT_XTINY,
            msg, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, gY + gH + 6, Graphics.FONT_XTINY,
            msg, Graphics.TEXT_JUSTIFY_CENTER);

        dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx + 1, h - fh - 7, Graphics.FONT_XTINY,
            "DOWN for list", Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h - fh - 8, Graphics.FONT_XTINY, "DOWN for list",
            Graphics.TEXT_JUSTIFY_CENTER);

        if (heroCredit != null && !heroCredit.equals("")) {
            var cw = dc.getTextWidthInPixels(heroCredit, Graphics.FONT_XTINY);
            if (cw > w - 8) {
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(0, h - 2 * fh - 10, w, fh + 4);
                dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            } else {
                dc.setColor(Graphics.COLOR_BLACK, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx + 1, h - 2 * fh - 9, Graphics.FONT_XTINY,
                    heroCredit, Graphics.TEXT_JUSTIFY_CENTER);
                dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            }
            dc.drawText(cx, h - 2 * fh - 10, Graphics.FONT_XTINY,
                heroCredit, Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    function onUpdate(dc as Dc) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var fh = dc.getFontHeight(Graphics.FONT_XTINY);
        var w = dc.getWidth();

        lastW = dc.getWidth();
        lastH = dc.getHeight();

        var muted = Graphics.COLOR_LT_GRAY;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        if (heroOn && colourMode && page == 0 && detail < 0 && rows == 0) {
            drawHero(dc, muted);
            return;
        }

        if (colourMode) {
            muted = blend(TEAL_MUTE, AMBER_MUTE, colourT);
            dc.setColor(blend(TEAL, ORANGE, colourT), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(cx, cy, cx + 2);
        }

        if (rows == 0) {
            var msg = status;
            if (msg == null) {
                msg = "...";
            }

            var bmp = art.get("duck");
            if (bmp != null) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.drawBitmap(cx - 15, cy - fh - 44, bmp);
            }

            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy, Graphics.FONT_XTINY, msg,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

            dc.setColor(colourMode ? TEAL_MUTE : Graphics.COLOR_DK_GRAY,
                Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, cy + fh + 12, Graphics.FONT_XTINY,
                "eBird / Cornell Lab", Graphics.TEXT_JUSTIFY_CENTER);
            return;
        }

        if (detail >= 0) {
            drawDetail(dc, cx, cy, fh, muted);
            return;
        }

        var rowH = rowHeight(dc);
        lastRowH = rowH;
        var shown = visible;
        if (shown > rows) {
            shown = rows;
        }

        var startY = cy - ((shown * rowH) / 2);
        var r = cx - 6;

        for (var i = 0; i < shown; i++) {
            var idx = scroll + i;
            if (idx >= rows) {
                break;
            }

            var y = startY + (i * rowH);

            var dyTop = (y - cy).abs();
            var dyBot = (y + rowH - cy).abs();
            var dy = dyTop > dyBot ? dyTop : dyBot;

            var half = 0;
            if (dy < r) {
                half = Math.sqrt((r * r) - (dy * dy)).toNumber();
            }

            var left = cx - half;

            if (half < 20) {
                continue;
            }

            var kind = rowKind[idx];

            if (kind.equals("foot")) {
                dc.setColor(muted, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, y + 3, Graphics.FONT_XTINY, rowText[idx],
                    Graphics.TEXT_JUSTIFY_CENTER);

            } else if (kind.equals("headalt") && !colourMode) {
                dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
                dc.fillRectangle(cx - (half / 2), y + 2, half, 1);
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, y + 6, Graphics.FONT_XTINY, rowText[idx],
                    Graphics.TEXT_JUSTIFY_CENTER);

            } else if (kind.equals("head") || kind.equals("headalt")) {
                dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                dc.drawText(cx, y + 3, Graphics.FONT_XTINY, rowText[idx],
                    Graphics.TEXT_JUSTIFY_CENTER);

            } else {
                var textX = left + 36;
                var maxW = (cx + half) - textX;

                var bmp = art.get(rowIcon[idx]);
                if (bmp != null) {
                    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                    dc.drawBitmap(left, y + 1, bmp);
                }

                if (idx == sel) {
                    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                    dc.fillRectangle(textX - 6, y + 4, 2, rowH - 8);
                }

                dc.setColor(idx == sel ? Graphics.COLOR_WHITE : muted,
                    Graphics.COLOR_TRANSPARENT);

                dc.drawText(textX, y + 3, Graphics.FONT_XTINY,
                    fit(dc, rowText[idx], maxW), Graphics.TEXT_JUSTIFY_LEFT);
            }
        }

        if (rows > visible) {
            var arcR = cx - 4;
            var span = 70;
            var top = span / 2;

            var frac = visible.toFloat() / rows.toFloat();
            var thumbSpan = (span * frac).toNumber();
            if (thumbSpan < 8) {
                thumbSpan = 8;
            }

            var pos = scroll.toFloat() / (rows - visible).toFloat();
            var thumbStart = top - ((span - thumbSpan) * pos).toNumber();

            dc.setPenWidth(4);

            dc.setColor(colourMode ? muted : Graphics.COLOR_DK_GRAY,
                Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, arcR, Graphics.ARC_CLOCKWISE, top, top - span);

            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawArc(cx, cy, arcR, Graphics.ARC_CLOCKWISE,
                thumbStart, thumbStart - thumbSpan);

            dc.setPenWidth(1);
        }
    }

    function onHide() as Void {
        Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
        stopFade();
        stopMarq();
        if (timer != null) {
            timer.stop();
        }
    }
}