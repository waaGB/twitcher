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

// The full version. Watches with very little memory get Diet Twitcher instead
// (TwitcherViewDiet.mc). monkey.jungle decides which.
(:full)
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

    const SHADE      = 0x080A0E;
    const CREDIT     = 0x7A7E84;
    const HERO_MS    = 800.0;
    const SLIDE_MS   = 400.0;
    const FADE_START = 0.30;
    const FADE_END   = 0.70;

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
    hidden var menuName = "MENU";
    hidden var timer = null;
    hidden var done = false;
    hidden var art = null;
    hidden var lastLat = null;
    hidden var lastLng = null;
    hidden var scroll = 0;
    hidden var visible = 5;
    hidden var tries = 0;
    hidden var amoled = false;      // these watches get the title screen
    hidden var colourMode = false;  // the list is in colour

    hidden var sel = -1;
    hidden var detail = -1;
    hidden var page = 0;
    hidden var asking = false;      // CLEAR ALL has been pressed once
    hidden var detailFrom = 0;
    hidden var heroOn = false;
    hidden var heroT = 0.0;
    hidden var heroStart = null;
    hidden var slideStart = null;   // set while the photo and list swap places
    hidden var slideOut = false;    // true if the photo is the one leaving
    hidden var slideSide = -1;      // it goes by the top (-1) or bottom (1)
    hidden var slider = null;
    hidden var softFill = false;
    hidden var creditFont = Graphics.FONT_XTINY;
    hidden var touchUi = false;
    hidden var flash = null;
    hidden var mainCache = null;
    hidden var lastRowH = 32;
    hidden var lastW = 240;
    hidden var lastH = 240;
    hidden var lastFh = 20;
    hidden var heroBmp = null;
    hidden var heroKey = "";

    hidden var colourT = 0.0;
    hidden var fadeTimer = null;

    hidden var detailSel = 0;
    hidden var detailSaved = false;
    hidden var dragLock = false;
    hidden var dragging = false;
    hidden var pull = 0;
    hidden var pullFromTop = false;
    hidden var lateData = null;
    hidden var dragOff = 0;
    hidden var busy = false;
    hidden var settled = false;     // the GPS has had its say, so it can rest
    hidden var goodFix = false;     // and what it had was a proper fix
    hidden var moved = false;       // the list is for a place you've left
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

        amoled = false;
        try {
            var s = System.getDeviceSettings();
            // On watches with an UP button, MENU means holding it down.
            if ((s.inputButtons & System.BUTTON_INPUT_UP) != 0) {
                menuName = "Hold UP";
            }
            if (s has :requiresBurnInProtection && s.requiresBurnInProtection == true) {
                amoled = true;
            }
        } catch (e) {
            amoled = false;
        }

        // The setting is only for the list. The title screen is always there.
        colourMode = amoled;
        if (amoled) {
            var want = prop("useColour");
            if (want != null && want == false) {
                colourMode = false;
            }
        }

        touchUi = prop("touchUi") == true;
        softFill = amoled && (dc has :setFill);
        if (amoled) {
            creditFont = smallFont(dc);
        }
        heroOn = amoled;

        var rowH = rowHeight(dc);
        visible = (dc.getHeight() * 0.66).toNumber() / rowH;

        if (visible > 7) {
            visible = 7;
        }
        if (visible < 3) {
            visible = 3;
        }
    }

    // A much smaller font for the photo credits. FONT_XTINY is the smallest
    // one built in, so this needs a watch with resizable fonts.
    hidden function smallFont(dc) {
        var want = (dc.getHeight() * 0.05).toNumber();
        var size = want;

        if (Graphics has :getVectorFont) {
            // Some models return a bigger font than asked for, so measure it
            // and ask again.
            for (var i = 0; i < 3; i++) {
                var f = null;
                try {
                    f = Graphics.getVectorFont({
                        :face => ["RobotoRegular", "RobotoCondensedRegular", "RobotoCondensedBold"],
                        :size => size
                    });
                } catch (e) {
                    f = null;
                }
                if (f == null) {
                    break;
                }
                var got = dc.getFontHeight(f);
                if (got <= want + 2) {
                    return f;
                }
                size = size * want / got;
            }
        }
        return Graphics.FONT_XTINY;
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

    // The delegate can't read hidden variables, so it asks here.
    function isTouch() as Boolean {
        return touchUi;
    }

    function onShow() as Void {
        if (rows == 0) {
            done = false;
            settled = false;
        }
        if (!done || !settled) {
            startLooking();
        }
        if (!done) {
            fetchNearby();
        }
        if (heroShowing()) {
            startHero();
        }
        if (detail >= 0) {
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
            if (rows == 0 && lastLat == null) {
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
        var far = num("searchRadius", 15, 1, 50) * 0.002;
        if ((deg[0] - lastLat).abs() > far || (deg[1] - lastLng).abs() > far) {
            lastLat = deg[0];
            lastLng = deg[1];
            moved = true;
        }
        if (info.accuracy != null && info.accuracy >= 3) {
            settled = true;
            goodFix = true;
            finish();
        }
        reload();
    }

    // Loads the list for the new place. If a species or your notes are open,
    // it waits until you're back on the list.
    hidden function reload() {
        if (!moved || page != 0 || detail >= 0) {
            return;
        }
        moved = false;
        clearList();
        status = "Refreshing...";
        startLooking();
        WatchUi.requestUpdate();
        fetchNearby();
    }

    hidden function clearList() {
        rows = 0;
        nearbyN = 0;
        scroll = 0;
        sel = -1;
        lateData = null;
        colourT = 0.0;
        done = false;
    }

    function refresh() as Void {
        clearList();
        detail = -1;
        page = 0;
        detailFrom = 0;
        flash = null;
        heroOn = amoled;
        settled = false;
        goodFix = false;
        moved = false;
        status = "Refreshing...";

        stopFade();
        stopMarq();
        startLooking();

        if (heroShowing()) {
            startHero();
        }

        WatchUi.requestUpdate();
        fetchNearby();
    }

    hidden function heroShowing() {
        return heroOn && page == 0 && detail < 0;
    }

    // Leaves the photo for the top of the list, or for NOTES at the bottom.
    hidden function hideHero(toNotes) {
        heroOn = false;
        startSlide(toNotes ? 1 : -1);
        selectEnd(toNotes);
        fitScroll();
        colourT = altProgress();
        WatchUi.requestUpdate();
    }

    // Goes back to the photo from the top of the list (-1) or the bottom (1).
    // Returns false if there isn't one.
    hidden function showHero(side) {
        if (!amoled || page != 0 || detail >= 0) {
            return false;
        }
        heroOn = true;
        heroT = 1.0;
        heroStart = System.getTimer();
        loadHero(continentKey());
        startSlide(side);
        WatchUi.requestUpdate();
        return true;
    }

    // Slides the photo off the screen, or back onto it, with the list right
    // behind it. Changing your mind partway carries on from the same spot.
    hidden function startSlide(side) {
        var gone = heroOn ? 1.0 : 0.0;
        if (slideStart != null && side == slideSide) {
            gone = slideGone();
        }
        slideOut = !heroOn;
        slideSide = side;

        var left = slideOut ? 1.0 - gone : gone;
        slideStart = System.getTimer() - ((1.0 - Math.sqrt(left)) * SLIDE_MS).toNumber();

        if (fadeTimer != null) {
            fadeTimer.stop();
        }
        fadeTimer = new Timer.Timer();
        fadeTimer.start(method(:slideTick), 50, true);

        // The watch redraws faster than a timer can while it's animating
        // something, so give it something to animate.
        if (slider == null) {
            slider = new WatchUi.Drawable({ :locX => 0, :locY => 0 });
        }
        WatchUi.animate(slider, :locY, WatchUi.ANIM_TYPE_LINEAR, 0, 100,
            SLIDE_MS / 1000, null);
    }

    // How far gone the photo is: 0.0 in place, 1.0 off the screen. It sets off
    // quickly and settles gently.
    hidden function slideGone() {
        var left = 1.0 - (System.getTimer() - slideStart) / SLIDE_MS;
        if (left < 0.0) {
            left = 0.0;
        }
        left = left * left;
        return slideOut ? 1.0 - left : left;
    }

    function slideTick() as Void {
        if (slideStart == null || System.getTimer() - slideStart >= SLIDE_MS) {
            stopFade();
            startFade();
        }
        WatchUi.requestUpdate();
    }

    hidden function startHero() {
        stopFade();
        heroT = 0.0;
        heroStart = null;
        fadeTimer = new Timer.Timer();
        fadeTimer.start(method(:heroTick), 50, true);
    }

    function heroTick() as Void {
        if (!heroShowing()) {
            stopFade();
            return;
        }
        if (heroStart != null) {
            heroT = (System.getTimer() - heroStart) / HERO_MS;
            if (heroT >= 1.0) {
                heroT = 1.0;
                stopFade();
            }
        }
        WatchUi.requestUpdate();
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
               k.equals("birdnote") || k.equals("notes") ||
               k.equals("clear") || k.equals("back");
    }

    // UP and DOWN. With roll, going past either end carries on round, with
    // the photo sitting between the bottom of the list and the top.
    function moveSel(n, roll) as Void {
        if (detail >= 0) {
            detailSel = n > 0 ? 1 : 0;
            flash = null;
            WatchUi.requestUpdate();
            return;
        }
        if (heroShowing()) {
            if (n > 0 || roll) {
                hideHero(n < 0);
            }
            return;
        }
        stopAsking();

        var i = sel + n;

        while (i >= 0 && i < rows && !isSelectable(i)) {
            i = i + n;
        }

        if (i >= 0 && i < rows) {
            sel = i;
        } else if ((n < 0 || roll) && showHero(n)) {
            return;
        } else if (roll) {
            // There's no photo here, so go straight round to the other end.
            selectEnd(n < 0);
        } else {
            return;
        }

        fitScroll();
        startFade();
        WatchUi.requestUpdate();
    }

    // Selects the first row that can be selected, or the last one.
    hidden function selectEnd(last) {
        var i = last ? rows - 1 : 0;
        var n = last ? -1 : 1;

        while (i >= 0 && i < rows && !isSelectable(i)) {
            i = i + n;
        }
        if (i >= 0 && i < rows) {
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
    }

    hidden function stopMarq() {
        if (marqTimer != null) {
            marqTimer.stop();
            marqTimer = null;
        }
        marqOff = 0;
        marqMax = 0;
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
        if (page == 0) {
            cacheMain();
        }
        rows = 0;
        scroll = 0;
        sel = -1;
        detail = -1;
        flash = null;
        page = 1;
        asking = false;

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
        } else {
            addRow("CLEAR ALL", null, "clear", "", "", "", "");
        }

        addRow("BACK", null, "back", "", "", "", "");

        for (var i = 0; i < rows; i++) {
            if (isSelectable(i)) {
                sel = i;
                break;
            }
        }

        startFade();
        WatchUi.requestUpdate();
    }

    // CLEAR ALL. The first press asks, and a second one clears the lot.
    hidden function clearNotes() {
        if (asking) {
            saveNotes(new [0]);
            showNotes();
            return;
        }
        asking = true;
        rowText[sel] = "SURE?";
        WatchUi.requestUpdate();
    }

    // Moving away, or BACK, means no. CLEAR ALL is always the row above BACK.
    hidden function stopAsking() {
        if (asking) {
            asking = false;
            rowText[rows - 2] = "CLEAR ALL";
        }
    }

    function showMain() as Void {
        page = 0;
        asking = false;
        detail = -1;
        detailFrom = 0;
        flash = null;
        sel = -1;
        scroll = 0;
        restoreMain();
        addLate();
        refreshNotesRow();

        for (var i = 0; i < rows; i++) {
            if (isBird(i)) {
                sel = i;
                break;
            }
        }

        startFade();
        WatchUi.requestUpdate();
        reload();
    }

    function onSelectPressed() as Void {
        if (heroShowing()) {
            hideHero(false);
            return;
        }
        if (detail >= 0) {
            if (detailSel == 0) {
                onMenuPressed();
            } else {
                onBackPressed();
            }
            return;
        }
        if (sel < 0 || sel >= rows) {
            return;
        }

        var k = rowKind[sel];

        if (k.equals("notes")) {
            showNotes();
            return;
        }
        if (k.equals("clear")) {
            clearNotes();
            return;
        }
        if (k.equals("back")) {
            showMain();
            return;
        }
        if (isBird(sel) || k.equals("birdnote")) {
            detail = sel;
            detailSel = 0;
            detailFrom = page;
            detailSaved = noteIndexOf(loadNotes(), rowText[sel]) >= 0;
            flash = null;
            stopFade();
            colourT = altProgress();
            startMarq();
            WatchUi.requestUpdate();
        }
    }

    function onBackPressed() as Boolean {
        if (detail >= 0) {
            detail = -1;
            flash = null;
            stopMarq();
            if (page == 0) {
                addLate();
            }
            WatchUi.requestUpdate();
            reload();
            return true;
        }
        if (asking) {
            stopAsking();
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
                detailSaved = false;
                flash = "Removed";

                if (detailFrom == 1) {
                    detail = -1;
                    stopMarq();
                    showNotes();
                    return true;
                }
                refreshNotesRow();
            } else {
                if (notes.size() >= NOTES_CAP) {
                    flash = "List full (" + NOTES_CAP + ")";
                } else {
                    notes.add({
                        "name" => name, "sci" => rowSci[detail],
                        "cnt" => rowCount[detail], "date" => rowDate[detail],
                        "loc" => rowLoc[detail]
                    });
                    saveNotes(notes);
                    detailSaved = true;
                    flash = "Added";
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

    function canDrag() {
        return touchUi && detail < 0;
    }

    function dragBy(dy) as Void {
        if (heroShowing()) {
            if (dy < 0) {
                hideHero(false);
                dragLock = true;
            }
            return;
        }
        if (dragLock) {
            return;
        }

        // Pulling down from the top of the list goes back to the photo.
        if (!dragging) {
            dragging = true;
            pull = 0;
            pullFromTop = scroll == 0;
        }
        pull += dy;
        if (pullFromTop && pull > lastRowH && showHero(-1)) {
            dragOff = 0;
            dragLock = true;
            return;
        }

        var max = rows - visible;
        if (max < 0) {
            max = 0;
        }
        dragOff += dy;
        while (dragOff <= -lastRowH && scroll < max) {
            scroll++;
            dragOff += lastRowH;
        }
        while (dragOff >= lastRowH && scroll > 0) {
            scroll--;
            dragOff -= lastRowH;
        }
        if ((scroll == 0 && dragOff > 0) || (scroll >= max && dragOff < 0)) {
            dragOff = 0;
        }
        WatchUi.requestUpdate();
    }

    function dragEnd() as Void {
        dragOff = 0;
        dragLock = false;
        dragging = false;
        if (heroShowing()) {
            return;
        }
        if (sel < scroll || sel >= scroll + visible) {
            stopAsking();
            for (var i = scroll; i < rows; i++) {
                if (isSelectable(i)) {
                    sel = i;
                    break;
                }
            }
        }
        startFade();
        WatchUi.requestUpdate();
    }

    function tapAt(y) as Void {
        if (!touchUi) {
            return;
        }
        if (detail >= 0) {
            var top = buttonTop();
            var bh = buttonH();
            if (y >= top && y < top + (2 * bh) + 6) {
                detailSel = y < top + bh + 3 ? 0 : 1;
                onSelectPressed();
            }
            return;
        }
        if (heroShowing()) {
            hideHero(false);
            return;
        }
        if (rows == 0) {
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

        stopAsking();
        sel = idx;
        fitScroll();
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

    // Stops whichever animation is running. A slide jumps to its end.
    hidden function stopFade() {
        if (fadeTimer != null) {
            fadeTimer.stop();
            fadeTimer = null;
        }
        slideStart = null;
        if (!heroOn) {
            heroBmp = null;
            heroKey = "";
        }
    }

    hidden function startFade() {
        if (!colourMode) {
            colourT = altProgress();
            return;
        }

        if (fadeTimer == null && !heroShowing()) {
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
            if (rows == 0) {
                status = "Waiting for GPS";
            }
            WatchUi.requestUpdate();
            return false;
        }

        var params = {};
        params.put("lat", lastLat.format("%.4f"));
        params.put("lng", lastLng.format("%.4f"));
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
        if (busy) {
            return;
        }
        if (request("data/obs/geo/recent", method(:onNearby), true)) {
            busy = true;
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
        busy = false;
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
                if (page == 0 && detail < 0) {
                    build(null, 0);
                }
                WatchUi.requestUpdate();
                busy = request("data/obs/geo/recent/notable", method(:onNotable), false);
            } else {
                status = "No birds";
                finish();
            }
            return;
        }

        if (responseCode == 403) {
            status = "Bad API key";
            settled = true;
            finish();
            return;
        }

        if (responseCode == 400) {
            status = "Bad request";
            settled = true;
            finish();
            return;
        }

        if (rows == 0) {
            status = "No phone link (" + responseCode + ")";
        }
        WatchUi.requestUpdate();
    }

    function onNotable(responseCode as Number, data as Null or Dictionary or String or PersistedContent.Iterator) as Void {
        busy = false;
        if (nearbyN == 0) {
            // MENU was pressed while this was on its way, so start again.
            fetchNearby();
            return;
        }
        var extra = (responseCode == 200) ? data : null;
        if (page == 0 && detail < 0) {
            build(extra, 8);
        } else {
            lateData = extra;
        }
        finish();
    }

    // Adds results that arrived while a species or Notes was open.
    hidden function addLate() {
        if (lateData != null) {
            build(lateData, 8);
            lateData = null;
        }
    }

    hidden function build(notableData, cap) {
        var onNotes = sel >= 0 && sel < rows && rowKind[sel].equals("notes");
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
            addRow(menuName + " to refresh", null, "foot", "", "", "", "");
            addRow("NOTES (" + notesCount() + ")", null, "notes", "", "", "", "");

            if (onNotes) {
                // The list has grown, so stay on NOTES at the bottom.
                sel = rows - 1;
                scroll = rows > visible ? rows - visible : 0;
            }
            if (!isSelectable(sel)) {
                scroll = 0;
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

        paint(dc, colour);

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

        var y = detailTop();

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

        var label = flash;
        if (label == null) {
            if (detailSaved) {
                label = "Remove";
            } else {
                label = "Add to list";
            }
        }
        var top = buttonTop();
        drawButton(dc, cx, top, label, detailSel == 0, fh);
        drawButton(dc, cx, top + buttonH() + 6, "Back", detailSel == 1, fh);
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

    hidden function drawButton(dc, cx, y, label, on, fh) {
        var bw = (lastW * 0.6).toNumber();
        var bh = buttonH();
        paint(dc, on ? Graphics.COLOR_WHITE : Graphics.COLOR_DK_GRAY);
        dc.fillRoundedRectangle(cx - bw / 2, y, bw, bh, bh / 2);
        paint(dc, on ? Graphics.COLOR_BLACK : Graphics.COLOR_WHITE);
        dc.drawText(cx, y + (bh - fh) / 2, Graphics.FONT_XTINY, label,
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

    // Only one photo is held in memory. If the watch can't hold it,
    // heroBmp stays null and a plain colour is drawn instead.
    hidden function loadHero(key) {
        if (key.equals(heroKey)) {
            return;
        }
        heroKey = key;
        heroBmp = null;
        if (!(Graphics has :createBufferedBitmap)) {
            return;
        }
        var ids = {
            "na" => Rez.Drawables.HeroNA, "sa" => Rez.Drawables.HeroSA,
            "eu" => Rez.Drawables.HeroEU, "af" => Rez.Drawables.HeroAF,
            "as" => Rez.Drawables.HeroAS, "oc" => Rez.Drawables.HeroOC,
            "an" => Rez.Drawables.HeroAN
        };
        try {
            heroBmp = WatchUi.loadResource(ids[key]);
        } catch (e) {
            heroBmp = null;
        }
    }

    // Where to aim in each photo: across, down (0.0 to 1.0) and zoom.
    hidden function focusFor(key) {
        if (key.equals("na")) { return [0.38, 0.34, 1.0]; }
        if (key.equals("sa")) { return [0.51, 0.61, 1.0]; }
        if (key.equals("eu")) { return [0.46, 0.24, 1.0]; }
        if (key.equals("af")) { return [0.47, 0.42, 1.0]; }
        if (key.equals("as")) { return [0.68, 0.62, 1.0]; }
        if (key.equals("oc")) { return [0.50, 0.14, 1.0]; }
        return [0.80, 0.50, 1.06];
    }

    // The same for watches that can't resize photos. They show the photo at
    // its own size, so this picks which part fills the top half.
    hidden function closeUpFor(key) {
        if (key.equals("na")) { return [0.42, 0.48]; }
        if (key.equals("sa")) { return [0.51, 0.60]; }
        if (key.equals("eu")) { return [0.42, 0.38]; }
        if (key.equals("af")) { return [0.48, 0.47]; }
        if (key.equals("as")) { return [0.63, 0.61]; }
        if (key.equals("oc")) { return [0.49, 0.30]; }
        return [0.73, 0.55];
    }

    hidden function drawPhoto(dc, w, h, key, oy) {
        var pw = heroBmp.getWidth();
        var ph = heroBmp.getHeight();
        var need = h / 2;
        var f = closeUpFor(key);

        if (dc has :drawScaledBitmap) {
            f = focusFor(key);
            if (pw < ph * 1.2) {
                // A square photo has already been cropped, so leave it alone.
                f = [0.5, 0.0, 1.0];
            }
            // One scale for both directions: cropped to fit, never squashed.
            need = (h * FADE_END).toNumber();
            var s = w.toFloat() / pw;
            if (need.toFloat() / ph > s) {
                s = need.toFloat() / ph;
            }
            s = s * f[2];
            pw = (pw * s).toNumber() + 1;
            ph = (ph * s).toNumber() + 1;
        }

        var x = (w / 2 - pw * f[0]).toNumber();
        var y = (h * 0.29 - ph * f[1]).toNumber();
        if (x < w - pw) { x = w - pw; }
        if (x > 0) { x = 0; }
        if (y < need - ph) { y = need - ph; }
        if (y > 0) { y = 0; }

        if (dc has :drawScaledBitmap) {
            dc.drawScaledBitmap(x, y + oy, pw, ph, heroBmp);
        } else {
            dc.drawBitmap(x, y + oy, heroBmp);
        }
    }

    // How dark the shade is, from 0.0 at its top to 1.0 at its bottom.
    hidden function shadeAt(i, n) {
        var p = i.toFloat() / n;
        return p * p * (3.0 - 2.0 * p);
    }

    // Darkens the area behind the text: a fade where the watch can do one,
    // or a clean split across the middle where it can't.
    hidden function drawShade(dc, w, h, plain, oy) {
        var y0 = (h * FADE_START).toNumber();
        var n = (h * FADE_END).toNumber() - y0;

        if (plain != null) {
            for (var i = 0; i < n; i += 2) {
                paint(dc, blend(plain, SHADE, shadeAt(i, n)));
                dc.fillRectangle(0, y0 + i + oy, w, 2);
            }
        } else if (softFill) {
            for (var i = 0; i < n; i += 2) {
                var a = (shadeAt(i, n) * 255).toNumber();
                // Garmin draws a fully see-through colour as solid, so skip it.
                if (a > 0) {
                    dc.setFill(Graphics.createColor(a, (SHADE >> 16) & 0xFF,
                        (SHADE >> 8) & 0xFF, SHADE & 0xFF));
                    dc.fillRectangle(0, y0 + i + oy, w, 2);
                }
            }
        } else {
            n = h / 2 - y0;
        }

        paint(dc, SHADE);
        dc.fillRectangle(0, y0 + n + oy, w, h - y0 - n);
    }

    // Sets the colour for whatever is drawn next. Watches that can do
    // see-through fills keep a separate fill colour that beats setColor, so
    // set both. Solid white would count as "transparent" there, hence 0xFE.
    hidden function paint(dc, colour) {
        dc.setColor(colour, Graphics.COLOR_TRANSPARENT);
        if (softFill) {
            var b = colour & 0xFF;
            if (colour == 0xFFFFFF) {
                b = 0xFE;
            }
            dc.setFill(Graphics.createColor(255, (colour >> 16) & 0xFF,
                (colour >> 8) & 0xFF, b));
        }
    }

    hidden function creditFor(key) {
        if (key.equals("na")) { return ["Paul Danese", "CC BY-SA 4.0"]; }
        if (key.equals("sa")) { return ["Charles J. Sharp", "CC BY-SA 4.0"]; }
        if (key.equals("eu")) { return ["fveronesi1", "CC BY-SA 4.0"]; }
        if (key.equals("af")) { return ["Giles Laurent", "CC BY-SA 4.0"]; }
        if (key.equals("as")) { return ["Tonynirappathu", "CC BY-SA 4.0"]; }
        if (key.equals("oc")) { return ["Rowan.Murphy04", "CC BY-SA 4.0"]; }
        return ["ravas51", "CC BY-SA 2.0"];
    }

    // The title screen, moved down by oy while it's sliding.
    hidden function drawHero(dc, oy) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        var key = continentKey();
        var plain = null;

        loadHero(key);

        if (heroBmp != null) {
            try {
                drawPhoto(dc, w, h, key, oy);
            } catch (e) {
                heroBmp = null;
            }
        }
        if (heroBmp == null) {
            plain = heroAccentFor(key);
            paint(dc, plain);
            dc.fillRectangle(0, oy, w, h);
            var bmp = art.get(heroIconFor(key));
            if (bmp != null) {
                dc.drawBitmap(cx - 15, (h * 0.27).toNumber() - 15 + oy, bmp);
            }
        }

        drawShade(dc, w, h, plain, oy);

        // The text comes up over the picture once it's on screen.
        if (heroStart == null) {
            heroStart = System.getTimer();
            return;
        }
        var t = 0.2 + 0.8 * heroT;

        var acc = 0;
        var info = Position.getInfo();
        if (info != null && info.accuracy != null) {
            acc = info.accuracy;
        }
        var msg = status;
        if (rows > 0) {
            // Amber until the GPS has checked that the list is for here.
            msg = "Ready";
            acc = goodFix || acc >= 3 ? 4 : 2;
        } else if (msg == null || msg.equals("Locating...") ||
                   msg.equals("Waiting for GPS")) {
            msg = "Wait for GPS";
        }

        var font = Graphics.FONT_MEDIUM;
        var fh = dc.getFontHeight(Graphics.FONT_XTINY);
        var y = (h * 0.55).toNumber() + 4 + oy;
        var tall = msg.find("\n") != null;
        if (tall) {
            y -= fh / 2 + 4;
        }

        paint(dc, blend(SHADE, Graphics.COLOR_WHITE, t));
        dc.drawText(cx, y, font, greeting(), Graphics.TEXT_JUSTIFY_CENTER);
        y += dc.getFontHeight(font) - 2;
        dc.drawText(cx, y, Graphics.FONT_XTINY, msg, Graphics.TEXT_JUSTIFY_CENTER);
        y += fh + 2;

        if (tall) {
            // A two-line message takes the space of the GPS bar.
            y += fh;
        } else {
            var barW = (w * 0.6).toNumber();
            var barC = acc >= 3 ? Graphics.COLOR_GREEN :
                (acc == 2 ? Graphics.COLOR_ORANGE : Graphics.COLOR_RED);
            paint(dc, blend(SHADE, Graphics.COLOR_LT_GRAY, t));
            dc.fillRectangle(cx - barW / 2, y, barW, 3);
            paint(dc, blend(SHADE, barC, t));
            dc.fillRectangle(cx - barW / 2, y - 1, barW * (acc < 1 ? 1 : acc) / 4, 5);
            y += 7;
        }

        if (plain == null) {
            var credit = creditFor(key);
            var ch = dc.getFontHeight(creditFont);
            if (ch < fh) {
                y += 5;
            }
            paint(dc, blend(SHADE, CREDIT, t));
            dc.drawText(cx, y, creditFont, credit[0], Graphics.TEXT_JUSTIFY_CENTER);
            dc.drawText(cx, y + ch - ch / 8, creditFont, credit[1], Graphics.TEXT_JUSTIFY_CENTER);
        }
    }

    function onUpdate(dc as Dc) as Void {
        var h = dc.getHeight();

        lastW = dc.getWidth();
        lastH = h;
        lastFh = dc.getFontHeight(Graphics.FONT_XTINY);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        if (slideStart == null) {
            if (heroShowing()) {
                drawHero(dc, 0);
            } else {
                drawPage(dc, 0);
            }
            return;
        }

        // The photo and the list are swapping places, so draw both, edge to
        // edge. The clip keeps the photo from spilling over the list.
        var y = (slideGone() * h).toNumber() * slideSide;
        drawPage(dc, y - slideSide * h);
        if (y < h && y > -h) {
            dc.setClip(0, y > 0 ? y : 0, lastW, h - y.abs());
            drawHero(dc, y);
            dc.clearClip();
        }
    }

    // Everything but the title screen, moved down by oy while it's sliding.
    hidden function drawPage(dc, oy) {
        var cx = dc.getWidth() / 2;
        var cy = dc.getHeight() / 2;
        var fh = lastFh;
        var muted = Graphics.COLOR_LT_GRAY;

        if (colourMode) {
            muted = blend(TEAL_MUTE, AMBER_MUTE, colourT);
            paint(dc, blend(TEAL, ORANGE, colourT));
            dc.fillCircle(cx, cy, cx + 2);
        }

        if (rows == 0) {
            var msg = status;
            if (msg == null) {
                msg = "...";
            }

            var bmp = art.get("duck");
            if (bmp != null) {
                paint(dc, Graphics.COLOR_WHITE);
                dc.drawBitmap(cx - 15, cy - fh - 44 + oy, bmp);
            }

            paint(dc, Graphics.COLOR_WHITE);
            dc.drawText(cx, cy + oy, Graphics.FONT_XTINY, msg,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);

            paint(dc, colourMode ? TEAL_MUTE : Graphics.COLOR_DK_GRAY);
            dc.drawText(cx, cy + fh + 12 + oy, Graphics.FONT_XTINY,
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

        var startY = cy - ((shown * rowH) / 2) + dragOff;
        var r = cx - 6;
        var textPad = touchUi ? (rowH - fh) / 2 : 3;
        var iconPad = touchUi ? (rowH - 30) / 2 : 1;

        // While dragging, one extra row slides in at the edge.
        var first = dragOff > 0 ? -1 : 0;
        var last = dragOff < 0 ? shown : shown - 1;

        for (var i = first; i <= last; i++) {
            var idx = scroll + i;
            if (idx < 0 || idx >= rows) {
                continue;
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

            // The width above is for where the row ends up, not where it is now.
            y += oy;
            if (y > lastH || y + rowH < 0) {
                continue;
            }

            var kind = rowKind[idx];

            if (kind.equals("foot")) {
                paint(dc, muted);
                dc.drawText(cx, y + textPad, Graphics.FONT_XTINY, rowText[idx],
                    Graphics.TEXT_JUSTIFY_CENTER);

            } else if (kind.equals("headalt") && !colourMode) {
                paint(dc, Graphics.COLOR_DK_GRAY);
                dc.fillRectangle(cx - (half / 2), y + 2, half, 1);
                paint(dc, Graphics.COLOR_WHITE);
                dc.drawText(cx, y + 6, Graphics.FONT_XTINY, rowText[idx],
                    Graphics.TEXT_JUSTIFY_CENTER);

            } else if (kind.equals("head") || kind.equals("headalt")) {
                paint(dc, Graphics.COLOR_WHITE);
                dc.drawText(cx, y + textPad, Graphics.FONT_XTINY, rowText[idx],
                    Graphics.TEXT_JUSTIFY_CENTER);

            } else {
                var textX = left + 36;
                var maxW = (cx + half) - textX;

                var icon = rowIcon[idx];
                var bmp = (icon != null) ? art.get(icon) : null;
                if (bmp != null) {
                    paint(dc, Graphics.COLOR_WHITE);
                    dc.drawBitmap(left, y + iconPad, bmp);
                }

                if (idx == sel) {
                    paint(dc, Graphics.COLOR_WHITE);
                    dc.fillRectangle(textX - 6, y + 4, 2, rowH - 8);
                }

                paint(dc, idx == sel ? Graphics.COLOR_WHITE : muted);

                dc.drawText(textX, y + textPad, Graphics.FONT_XTINY,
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

            paint(dc, colourMode ? muted : Graphics.COLOR_DK_GRAY);
            dc.drawArc(cx, cy + oy, arcR, Graphics.ARC_CLOCKWISE, top, top - span);

            paint(dc, Graphics.COLOR_WHITE);
            dc.drawArc(cx, cy + oy, arcR, Graphics.ARC_CLOCKWISE,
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