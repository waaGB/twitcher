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

// Diet Twitcher: same taste, fewer bytes. For watches that give a widget only
// 64 KB of memory. monkey.jungle decides which watches get it. It looks and
// works like TwitcherView.mc does on other watches without an AMOLED screen,
// but leaves out the code they never use: colours, photos and smooth dragging.
(:diet)
class TwitcherView extends WatchUi.View {

    const MAX_TRIES = 12;
    const NOTES_CAP = 10;

    const MARQ_GAP   = 44;
    const MARQ_PAUSE = 26;
    const MARQ_STEP  = 2;

    // What each row holds.
    const TEXT  = 0;
    const ICON  = 1;
    const KIND  = 2;
    const SCI   = 3;
    const COUNT = 4;
    const DATE  = 5;
    const PLACE = 6;

    // The kinds of row. Rows from K_BIRD upwards can be selected.
    const K_HEAD = 0;
    const K_ALT  = 1;
    const K_FOOT = 2;
    const K_BIRD = 3;
    const K_NOTES = 4;
    const K_BACK = 5;
    const K_CLEAR = 6;

    hidden var list = new [0];
    hidden var aside = null;     // the main list, while Notes is open
    hidden var art = null;
    hidden var noteN = 0;
    hidden var asking = false;   // CLEAR ALL has been pressed once

    hidden var status = "Locating...";
    hidden var menuName = "MENU";
    hidden var timer = null;
    hidden var done = false;
    hidden var busy = false;
    hidden var settled = false;  // the GPS has had its say, so it can rest
    hidden var moved = false;    // the list is for a place you've left
    hidden var tries = 0;
    hidden var lastLat = null;
    hidden var lastLng = null;

    hidden var touchUi = false;
    hidden var scroll = 0;
    hidden var visible = 5;
    hidden var sel = -1;
    hidden var lastH = 240;
    hidden var lastFh = 20;

    hidden var bird = null;      // the row whose species page is open
    hidden var onBackButton = false;
    hidden var saved = false;
    hidden var flash = null;

    hidden var marqOff = 0;
    hidden var marqMax = 0;
    hidden var marqTimer = null;

    function initialize() {
        View.initialize();
    }

    function onLayout(dc as Dc) as Void {
        // groupFor returns a place in this list.
        art = [
            WatchUi.loadResource(Rez.Drawables.IconBird),
            WatchUi.loadResource(Rez.Drawables.IconRaptor),
            WatchUi.loadResource(Rez.Drawables.IconGull),
            WatchUi.loadResource(Rez.Drawables.IconDuck),
            WatchUi.loadResource(Rez.Drawables.IconWader),
            WatchUi.loadResource(Rez.Drawables.IconHeron),
            WatchUi.loadResource(Rez.Drawables.IconCorvid),
            WatchUi.loadResource(Rez.Drawables.IconPigeon),
            WatchUi.loadResource(Rez.Drawables.IconPasserine)
        ];

        // On watches with an UP button, MENU means holding it down.
        if ((System.getDeviceSettings().inputButtons & System.BUTTON_INPUT_UP) != 0) {
            menuName = "Hold UP";
        }

        touchUi = prop("touchUi") == true;
        noteN = loadNotes().size();

        visible = (dc.getHeight() * 0.66).toNumber() / rowHeight(dc);
        if (visible > 7) {
            visible = 7;
        }
        if (visible < 3) {
            visible = 3;
        }
    }

    hidden function rowHeight(dc) {
        var h = dc.getFontHeight(Graphics.FONT_XTINY) + (touchUi ? 20 : 6);
        var least = touchUi ? 46 : 32;
        return h < least ? least : h;
    }

    // The delegate can't read hidden variables, so it asks here.
    function isTouch() as Boolean {
        return touchUi;
    }

    function onShow() as Void {
        if (list.size() == 0) {
            done = false;
            settled = false;
        }
        if (!done || !settled) {
            startLooking();
        }
        if (!done) {
            fetchNearby();
        }
        if (bird != null) {
            startMarq();
        }
    }

    // Switches the GPS on, with a timer in case it has nothing to say.
    hidden function startLooking() {
        Position.enableLocationEvents(Position.LOCATION_CONTINUOUS, method(:onPosition));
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
        checkFix(loc);
    }

    function tick() as Void {
        tries = tries + 1;
        WatchUi.requestUpdate();

        if (tries > MAX_TRIES) {
            if (list.size() == 0 && lastLat == null) {
                status = "No GPS\n" + menuName + " to retry";
            }
            settled = true;
            finish();
            return;
        }

        if (!done) {
            fetchNearby();
        }
        checkFix(Position.getInfo());
    }

    // The first list uses whatever position the watch already has, so it's
    // quick, but that can be an old one. This keeps an eye on the GPS until it
    // has a proper fix, and loads the list again if you're somewhere else.
    hidden function checkFix(info) {
        if (!done || settled || lastLat == null) {
            return;
        }
        var deg = degrees(info);
        if (deg == null) {
            return;
        }

        // Moving a fifth of the search radius or so is enough to matter.
        var far = num("searchRadius", 15, 1, 50).toNumber() * 0.002;
        if ((deg[0] - lastLat).abs() > far || (deg[1] - lastLng).abs() > far) {
            lastLat = deg[0];
            lastLng = deg[1];
            moved = true;
        }
        if (info.accuracy != null && info.accuracy >= 3) {
            settled = true;
            finish();
        }
        reload();
    }

    // Loads the list for the new place. If a species or your notes are open,
    // it waits until you're back on the list.
    hidden function reload() {
        if (moved && aside == null && bird == null) {
            load();
        }
    }

    // Empties the list and fills it again.
    hidden function load() {
        list = new [0];
        done = false;
        moved = false;
        status = "Refreshing...";
        toTop();
        startLooking();
        fetchNearby();
    }

    // The list has loaded, or can't be. The GPS carries on until it's settled.
    hidden function finish() {
        done = true;
        if (settled) {
            if (timer != null) {
                timer.stop();
            }
            Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
        }
        WatchUi.requestUpdate();
    }

    function onHide() as Void {
        Position.enableLocationEvents(Position.LOCATION_DISABLE, method(:onPosition));
        stopMarq();
        if (timer != null) {
            timer.stop();
        }
    }

    // ---- Moving about ----

    hidden function isSelectable(i) {
        return i >= 0 && i < list.size() && list[i][KIND] >= K_BIRD;
    }

    // UP and DOWN. With roll, going past either end carries on at the other.
    function moveSel(n, roll) as Void {
        if (bird != null) {
            onBackButton = n > 0;
            flash = null;
            WatchUi.requestUpdate();
            return;
        }
        stopAsking();

        var i = sel + n;
        while (i >= 0 && i < list.size() && !isSelectable(i)) {
            i = i + n;
        }

        if (i >= 0 && i < list.size()) {
            sel = i;
        } else if (roll) {
            selectEnd(n < 0);
        } else {
            return;
        }

        fitScroll();
        WatchUi.requestUpdate();
    }

    // Selects the first row that can be selected, or the last one.
    hidden function selectEnd(last) {
        var i = last ? list.size() - 1 : 0;
        var n = last ? -1 : 1;

        while (i >= 0 && i < list.size() && !isSelectable(i)) {
            i = i + n;
        }
        if (i >= 0 && i < list.size()) {
            sel = i;
        }
    }

    // Scrolls just enough to keep the selected row in view.
    hidden function fitScroll() {
        if (sel < scroll + 1) {
            scroll = sel - 1;
        }
        if (sel > scroll + visible - 2) {
            scroll = sel - visible + 2;
        }
        if (scroll > list.size() - visible) {
            scroll = list.size() - visible;
        }
        if (scroll < 0) {
            scroll = 0;
        }
    }

    // Back to the top of whichever list is showing.
    hidden function toTop() {
        bird = null;
        flash = null;
        scroll = 0;
        sel = -1;
        selectEnd(false);
        WatchUi.requestUpdate();
    }

    function onSelectPressed() as Void {
        if (bird != null) {
            if (onBackButton) {
                onBackPressed();
            } else {
                onMenuPressed();
            }
            return;
        }
        if (!isSelectable(sel)) {
            return;
        }

        var kind = list[sel][KIND];

        if (kind == K_NOTES) {
            showNotes();
        } else if (kind == K_CLEAR) {
            clearNotes();
        } else if (kind == K_BACK) {
            showMain();
        } else {
            bird = list[sel];
            onBackButton = false;
            saved = noteIndexOf(loadNotes(), bird[TEXT]) >= 0;
            flash = null;
            startMarq();
            WatchUi.requestUpdate();
        }
    }

    function onBackPressed() as Boolean {
        if (bird != null) {
            bird = null;
            flash = null;
            stopMarq();
            WatchUi.requestUpdate();
            reload();
            return true;
        }
        if (asking) {
            stopAsking();
            WatchUi.requestUpdate();
            return true;
        }
        if (aside != null) {
            showMain();
            return true;
        }
        return false;
    }

    function onMenuPressed() as Boolean {
        if (bird != null) {
            toggleNote();
        } else if (aside == null) {
            refresh();
        }
        return true;
    }

    function refresh() as Void {
        stopMarq();
        settled = false;
        load();
    }

    // With touch-friendly rows on, a tap picks a row and a second one opens it.
    function tapAt(y) as Void {
        if (bird != null) {
            var top = buttonTop();
            var bh = buttonH();
            if (y >= top && y < top + (2 * bh) + 6) {
                onBackButton = y >= top + bh + 3;
                onSelectPressed();
            }
            return;
        }
        if (list.size() == 0) {
            return;
        }

        var rowH = lastFh + 20;
        if (rowH < 46) {
            rowH = 46;
        }
        var shown = visible > list.size() ? list.size() : visible;
        var i = (y - (lastH / 2 - (shown * rowH) / 2)) / rowH;
        if (i < 0) {
            i = 0;
        }
        i = scroll + i;
        if (i >= list.size()) {
            i = list.size() - 1;
        }

        if (i == sel) {
            onSelectPressed();
        } else if (isSelectable(i)) {
            stopAsking();
            sel = i;
            fitScroll();
            WatchUi.requestUpdate();
        }
    }

    // ---- Notes ----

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

    hidden function noteIndexOf(notes, name) {
        for (var i = 0; i < notes.size(); i++) {
            var n = notes[i].get("name");
            if (n != null && n.equals(name)) {
                return i;
            }
        }
        return -1;
    }

    // Adds the open species to the notes, or takes it off.
    hidden function toggleNote() {
        var notes = loadNotes();
        var idx = noteIndexOf(notes, bird[TEXT]);

        if (idx < 0 && notes.size() >= NOTES_CAP) {
            flash = "List full (" + NOTES_CAP + ")";
            WatchUi.requestUpdate();
            return;
        }

        if (idx >= 0) {
            notes.remove(notes[idx]);
        } else {
            notes.add({
                "name" => bird[TEXT], "sci" => bird[SCI], "cnt" => bird[COUNT],
                "date" => bird[DATE], "loc" => bird[PLACE]
            });
        }
        try {
            Application.Storage.setValue("notes", notes);
        } catch (e) {
        }

        noteN = notes.size();
        saved = idx < 0;
        flash = saved ? "Added" : "Removed";

        if (aside != null) {
            // Taken off from the Notes page, so go back to what's left of it.
            stopMarq();
            showNotes();
            return;
        }
        nameNotesRow();
        WatchUi.requestUpdate();
    }

    // NOTES is always the last row of the main list.
    hidden function nameNotesRow() {
        list[list.size() - 1][TEXT] = "NOTES (" + noteN + ")";
    }

    hidden function showNotes() {
        if (aside == null) {
            aside = list;
        }
        list = new [0];
        asking = false;
        addRow("NOTES", K_HEAD);

        var notes = loadNotes();
        noteN = notes.size();
        for (var i = 0; i < notes.size(); i++) {
            var d = notes[i];
            addBird(d.get("name"), d.get("sci"), d.get("cnt"), d.get("date"), d.get("loc"));
        }
        if (noteN == 0) {
            addRow("Nothing saved yet", K_FOOT);
        } else {
            addRow("CLEAR ALL", K_CLEAR);
        }
        addRow("BACK", K_BACK);
        toTop();
    }

    // CLEAR ALL. The first press asks, and a second one clears the lot.
    hidden function clearNotes() {
        if (asking) {
            try {
                Application.Storage.setValue("notes", new [0]);
            } catch (e) {
            }
            showNotes();
            return;
        }
        asking = true;
        list[sel][TEXT] = "SURE?";
        WatchUi.requestUpdate();
    }

    // Moving away, or BACK, means no. CLEAR ALL is always the row above BACK.
    hidden function stopAsking() {
        if (asking) {
            asking = false;
            list[list.size() - 2][TEXT] = "CLEAR ALL";
        }
    }

    hidden function showMain() {
        list = aside;
        aside = null;
        asking = false;
        nameNotesRow();
        toTop();
        reload();
    }

    // ---- Building the list ----

    hidden function addRow(text, kind) {
        list.add([text, null, kind]);
    }

    hidden function addBird(name, sci, count, date, place) {
        name = str(name);
        list.add([name, groupFor(name), K_BIRD, str(sci), str(count), str(date), str(place)]);
    }

    hidden function str(v) {
        return v == null ? "" : v.toString();
    }

    hidden function isListed(name) {
        for (var i = 0; i < list.size(); i++) {
            if (list[i][KIND] == K_BIRD && list[i][TEXT].equals(name)) {
                return true;
            }
        }
        return false;
    }

    // Adds the confirmed species in a reply from eBird, up to a limit, and
    // returns how many there were. Skips hybrids and birds already listed.
    hidden function addBirds(data, heading, kind, limit) {
        var n = 0;

        if (!(data instanceof Lang.Array)) {
            return n;
        }
        for (var i = 0; i < data.size() && n < limit; i++) {
            var obs = data[i];
            var name = obs["comName"];

            if (obs["obsValid"] == true && name != null &&
                name.find(" x ") == null && name.find(" sp.") == null &&
                name.find("/") == null && !isListed(name)) {
                if (n == 0) {
                    addRow(heading, kind);
                }
                addBird(name, obs["sciName"], obs["howMany"], obs["obsDt"], obs["locName"]);
                n = n + 1;
            }
        }
        return n;
    }

    hidden function addFooters() {
        addRow(lastLat.format("%.3f") + ", " + lastLng.format("%.3f"), K_FOOT);
        addRow("eBird / Cornell Lab", K_FOOT);
        addRow(menuName + " to refresh", K_FOOT);
        addRow("", K_NOTES);
        nameNotesRow();
        status = null;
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
        var s = str(prop("apiKey"));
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
        var n = null;
        var v = prop(key);

        if (v != null) {
            try {
                n = v.toNumber();
            } catch (e) {
                n = null;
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
        return n.format("%d");
    }

    // A position as [latitude, longitude], or null if there isn't one yet.
    hidden function degrees(info) {
        if (info == null) {
            return null;
        }
        var pos = info.position;
        if (pos == null) {
            return null;
        }
        var deg = pos.toDegrees();
        if ((deg[0] == 0 && deg[1] == 0) || deg[0] < -90 || deg[0] > 90 ||
            deg[1] < -180 || deg[1] > 180) {
            return null;
        }
        return deg;
    }

    // Works out which place to ask about. Returns false if there's no telling.
    hidden function locate() {
        if (settled && lastLat != null) {
            return true;
        }
        var deg = degrees(Position.getInfo());
        if (deg == null) {
            return false;
        }
        lastLat = deg[0];
        lastLng = deg[1];
        return true;
    }

    // Asks eBird for one half of the list. The first half works out the place,
    // and the second uses the same one.
    hidden function request(path, cb, first) {
        var key = cleanKey();

        if (key.length() < 4) {
            status = "No API Key\nSee Store Description";
            settled = true;
            finish();
            return false;
        }

        if (first && !locate()) {
            if (list.size() == 0) {
                status = "Waiting for GPS";
            }
            WatchUi.requestUpdate();
            return false;
        }

        Communications.makeWebRequest("https://api.ebird.org/v2/data/obs/geo/" + path, {
            "lat" => lastLat.format("%.4f"),
            "lng" => lastLng.format("%.4f"),
            "dist" => num("searchRadius", 15, 1, 50),
            "back" => num("daysBack", 7, 1, 30),
            "maxResults" => "10",
            "cat" => "species"
        }, {
            :method => Communications.HTTP_REQUEST_METHOD_GET,
            :headers => { "X-eBirdApiToken" => key },
            :responseType => Communications.HTTP_RESPONSE_CONTENT_TYPE_JSON
        }, cb);
        return true;
    }

    function fetchNearby() as Void {
        if (!busy && request("recent", method(:onNearby), true)) {
            busy = true;
            if (list.size() == 0) {
                status = "Loading...";
            }
            WatchUi.requestUpdate();
        }
    }

    function onNearby(responseCode as Number, data as Null or Dictionary or String or PersistedContent.Iterator) as Void {
        busy = false;

        if (responseCode == 200) {
            if (list.size() == 0) {
                if (addBirds(data, "NEARBY", K_HEAD, 10) == 0) {
                    status = "No birds";
                    finish();
                    return;
                }
                try {
                    Application.Storage.setValue("lastTop", list[1][TEXT]);
                } catch (e) {
                }
                addFooters();
                toTop();
            }
            busy = request("recent/notable", method(:onNotable), false);
            return;
        }

        if (responseCode == 403) {
            status = "Bad API key";
            settled = true;
            finish();
        } else if (responseCode == 400) {
            status = "Bad request";
            settled = true;
            finish();
        } else if (list.size() == 0) {
            status = "No phone link (" + responseCode + ")";
            WatchUi.requestUpdate();
        }
    }

    function onNotable(responseCode as Number, data as Null or Dictionary or String or PersistedContent.Iterator) as Void {
        busy = false;
        if (list.size() == 0) {
            // MENU was pressed while this was on its way, so start again.
            fetchNearby();
            return;
        }

        // If Notes is open, this belongs in the list behind it.
        var notes = null;
        if (aside != null) {
            notes = list;
            list = aside;
        }

        if (responseCode == 200) {
            var onNotes = notes == null && sel == list.size() - 1;

            list = list.slice(0, list.size() - 4);
            addBirds(data, "UNUSUAL", K_ALT, 8);
            addFooters();

            if (onNotes) {
                // The list has grown, so stay on NOTES at the bottom.
                sel = list.size() - 1;
                fitScroll();
            }
        }

        if (notes != null) {
            aside = list;
            list = notes;
        }
        finish();
    }

    // ---- Choosing an icon ----

    // The words in a name, in lower case, each with a space on either side.
    hidden function wordsIn(name) {
        var n = name.toLower();
        var words = new [0];
        var word = " ";

        for (var i = 0; i < n.length(); i++) {
            var c = n.substring(i, i + 1);
            if (c.equals(" ") || c.equals("-") || c.equals("'") || c.equals("/")) {
                words.add(word + " ");
                word = " ";
            } else {
                word = word + c;
            }
        }
        words.add(word + " ");
        return words;
    }

    hidden function anyIn(words, known) {
        for (var i = 0; i < words.size(); i++) {
            if (known.find(words[i]) != null) {
                return true;
            }
        }
        return false;
    }

    // Picks an icon from words in the name. The words are the same as in
    // TwitcherView.mc, held as text because it takes much less memory.
    hidden function groupFor(name) {
        var words = wordsIn(name);

        if (anyIn(words, " eagle hawk sparrowhawk goshawk falcon kestrel buzzard harrier kite merlin osprey owl peregrine hobby boobook caracara vulture condor kookaburra kingfisher ")) {
            return 1;
        }
        if (anyIn(words, " gull tern kittiwake skua noddy albatross petrel shearwater gannet booby frigatebird jaeger ")) {
            return 2;
        }
        if (anyIn(words, " duck mallard teal wigeon goose swan shelduck pochard gadwall shoveler eider scoter merganser goosander grebe coot moorhen cormorant shag pintail pelican swamphen gallinule darter bufflehead canvasback goldeneye loon ")) {
            return 3;
        }
        if (anyIn(words, " sandpiper plover godwit curlew redshank greenshank dunlin turnstone oystercatcher avocet snipe lapwing stint whimbrel sanderling ruff knot stilt dowitcher yellowlegs willet killdeer phalarope dotterel tattler ")) {
            return 4;
        }
        if (anyIn(words, " heron egret bittern stork spoonbill crane ibis brolga jabiru ")) {
            return 5;
        }
        if (anyIn(words, " crow rook jackdaw magpie jay raven chough currawong butcherbird treepie nutcracker ")) {
            return 6;
        }
        if (anyIn(words, " pigeon dove bronzewing ")) {
            return 7;
        }
        if (anyIn(words, " warbler tit finch chaffinch greenfinch goldfinch sparrow wagtail pipit thrush robin wren starling blackbird chat bunting lark skylark swallow martin swift dunnock goldcrest nuthatch treecreeper flycatcher redstart wheatear shrike blackcap chiffchaff whitethroat ") ||
            anyIn(words, " honeyeater fairywren thornbill silvereye friarbird wattlebird miner whistler fantail gerygone scrubwren cuckooshrike woodswallow figbird oriole cardinal chickadee junco towhee vireo waxwing phoebe kinglet bushtit titmouse grackle ")) {
            return 8;
        }
        return 0;
    }

    // ---- Drawing ----

    hidden function stopMarq() {
        if (marqTimer != null) {
            marqTimer.stop();
            marqTimer = null;
        }
    }

    hidden function startMarq() {
        marqOff = -(MARQ_PAUSE * MARQ_STEP);
        marqMax = 0;
        if (marqTimer == null) {
            marqTimer = new Timer.Timer();
            marqTimer.start(method(:marqTick), 50, true);
        }
    }

    function marqTick() as Void {
        marqOff = marqOff + MARQ_STEP;
        if (marqOff > marqMax) {
            marqOff = -(MARQ_PAUSE * MARQ_STEP);
        }
        WatchUi.requestUpdate();
    }

    hidden function ink(dc, colour) {
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
    }

    // Draws centred text in the smallest font.
    hidden function centred(dc, y, text, colour) {
        ink(dc, colour);
        dc.drawText(dc.getWidth() / 2, y, Graphics.FONT_XTINY, text,
            Graphics.TEXT_JUSTIFY_CENTER);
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

    // Text that scrolls sideways if it's too wide.
    hidden function marquee(dc, y, text, colour) {
        var maxW = (dc.getWidth() * 0.74).toNumber();
        var tw = dc.getTextWidthInPixels(text, Graphics.FONT_XTINY);

        if (tw <= maxW) {
            centred(dc, y, text, colour);
            return;
        }

        var cycle = tw + MARQ_GAP;
        if (cycle > marqMax) {
            marqMax = cycle;
        }

        var left = dc.getWidth() / 2 - (maxW / 2);
        var x = left - (marqOff < 0 ? 0 : marqOff) % cycle;

        ink(dc, colour);
        dc.setClip(left, y - 2, maxW, lastFh + 4);
        dc.drawText(x, y, Graphics.FONT_XTINY, text, Graphics.TEXT_JUSTIFY_LEFT);
        dc.drawText(x + cycle, y, Graphics.FONT_XTINY, text, Graphics.TEXT_JUSTIFY_LEFT);
        dc.clearClip();
    }

    hidden function buttonH() {
        return lastFh + (touchUi ? 14 : 4);
    }

    // Four lines of text and two buttons, centred on the screen.
    hidden function detailTop() {
        return (lastH - (4 * (lastFh + 4) + 18 + 2 * buttonH())) / 2;
    }

    hidden function buttonTop() {
        return detailTop() + 4 * (lastFh + 4) + 12;
    }

    hidden function drawButton(dc, y, label, on) {
        var bw = (dc.getWidth() * 0.6).toNumber();
        var bh = buttonH();
        ink(dc, on ? Graphics.COLOR_WHITE : Graphics.COLOR_DK_GRAY);
        dc.fillRoundedRectangle(dc.getWidth() / 2 - bw / 2, y, bw, bh, bh / 2);
        centred(dc, y + (bh - lastFh) / 2, label,
            on ? Graphics.COLOR_BLACK : Graphics.COLOR_WHITE);
    }

    hidden function drawBird(dc) {
        var lh = lastFh + 4;
        var y = detailTop();

        marquee(dc, y, bird[TEXT], Graphics.COLOR_WHITE);
        y = y + lh + 4;
        marquee(dc, y, bird[SCI], Graphics.COLOR_LT_GRAY);
        y = y + lh + 6;

        var line = bird[COUNT].equals("") ? "" : bird[COUNT] + " seen";
        var date = bird[DATE];
        if (!date.equals("")) {
            if (date.length() > 10) {
                date = date.substring(0, 10);
            }
            line = line.equals("") ? date : line + "  -  " + date;
        }
        marquee(dc, y, line, Graphics.COLOR_WHITE);
        marquee(dc, y + lh, bird[PLACE], Graphics.COLOR_LT_GRAY);

        var label = flash;
        if (label == null) {
            label = saved ? "Remove" : "Add to list";
        }
        drawButton(dc, buttonTop(), label, !onBackButton);
        drawButton(dc, buttonTop() + buttonH() + 6, "Back", onBackButton);
    }

    function onUpdate(dc as Dc) as Void {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var fh = dc.getFontHeight(Graphics.FONT_XTINY);

        lastH = dc.getHeight();
        lastFh = fh;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        if (list.size() == 0) {
            ink(dc, Graphics.COLOR_WHITE);
            dc.drawBitmap(cx - 15, cy - fh - 44, art[3]);
            dc.drawText(cx, cy, Graphics.FONT_XTINY, status == null ? "..." : status,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
            centred(dc, cy + fh + 12, "eBird / Cornell Lab", Graphics.COLOR_DK_GRAY);
            return;
        }

        if (bird != null) {
            drawBird(dc);
            return;
        }

        var rowH = rowHeight(dc);
        var shown = visible > list.size() ? list.size() : visible;
        var startY = cy - ((shown * rowH) / 2);
        var r = cx - 6;
        var pad = touchUi ? (rowH - fh) / 2 : 3;

        for (var i = 0; i < shown && scroll + i < list.size(); i++) {
            var idx = scroll + i;
            var y = startY + (i * rowH);

            // How wide the screen is at the narrower end of this row.
            var dyTop = (y - cy).abs();
            var dyBot = (y + rowH - cy).abs();
            var dy = dyTop > dyBot ? dyTop : dyBot;
            var half = 0;
            if (dy < r) {
                half = Math.sqrt((r * r) - (dy * dy)).toNumber();
            }
            if (half < 20) {
                continue;
            }

            var row = list[idx];
            var kind = row[KIND];

            if (kind == K_ALT) {
                ink(dc, Graphics.COLOR_DK_GRAY);
                dc.fillRectangle(cx - (half / 2), y + 2, half, 1);
                centred(dc, y + 6, row[TEXT], Graphics.COLOR_WHITE);
            } else if (kind < K_BIRD) {
                centred(dc, y + pad, row[TEXT],
                    kind == K_HEAD ? Graphics.COLOR_WHITE : Graphics.COLOR_LT_GRAY);
            } else {
                var left = cx - half;
                var textX = left + 36;

                ink(dc, Graphics.COLOR_WHITE);
                if (row[ICON] != null) {
                    dc.drawBitmap(left, y + (touchUi ? (rowH - 30) / 2 : 1), art[row[ICON]]);
                }
                if (idx == sel) {
                    dc.fillRectangle(textX - 6, y + 4, 2, rowH - 8);
                } else {
                    ink(dc, Graphics.COLOR_LT_GRAY);
                }
                dc.drawText(textX, y + pad, Graphics.FONT_XTINY,
                    fit(dc, row[TEXT], (cx + half) - textX), Graphics.TEXT_JUSTIFY_LEFT);
            }
        }

        if (list.size() > visible) {
            var span = 70;
            var top = span / 2;

            var thumb = (span * (visible.toFloat() / list.size().toFloat())).toNumber();
            if (thumb < 8) {
                thumb = 8;
            }
            var pos = scroll.toFloat() / (list.size() - visible).toFloat();
            var from = top - ((span - thumb) * pos).toNumber();

            dc.setPenWidth(4);
            ink(dc, Graphics.COLOR_DK_GRAY);
            dc.drawArc(cx, cy, cx - 4, Graphics.ARC_CLOCKWISE, top, top - span);
            ink(dc, Graphics.COLOR_WHITE);
            dc.drawArc(cx, cy, cx - 4, Graphics.ARC_CLOCKWISE, from, from - thumb);
            dc.setPenWidth(1);
        }
    }
}
