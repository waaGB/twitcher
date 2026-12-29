import Toybox.WatchUi;
import Toybox.Lang;

// Buttons and touches for the full version, in TwitcherView.mc.
(:full)
class TwitcherDelegate extends WatchUi.BehaviorDelegate {

    hidden var view;
    hidden var lastY = 0;
    hidden var dragged = false;
    hidden var turn = 0;

    function initialize(v) {
        BehaviorDelegate.initialize();
        view = v;
    }

    // The watch calls these two for both buttons and swipes. Returning false
    // makes it call onKey or onSwipe next, which tells them apart: buttons
    // roll round from one end of the list to the other, swipes don't.
    function onNextPage() as Boolean {
        turn = 1;
        return false;
    }

    function onPreviousPage() as Boolean {
        turn = -1;
        return false;
    }

    // In touch mode this returns false, so a tap reaches onTap and the
    // START button reaches onKey.
    function onSelect() as Boolean {
        if (view.isTouch()) {
            return false;
        }
        view.onSelectPressed();
        return true;
    }

    function onBack() as Boolean {
        return view.onBackPressed();
    }

    function onMenu() as Boolean {
        view.onMenuPressed();
        return true;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var k = evt.getKey();
        var n = turn;
        turn = 0;

        if (k == WatchUi.KEY_ENTER && view.isTouch()) {
            view.onSelectPressed();
            return true;
        }
        if (k == WatchUi.KEY_ENTER || k == WatchUi.KEY_ESC || k == WatchUi.KEY_MENU) {
            return false;
        }
        if (k == WatchUi.KEY_DOWN) {
            n = 1;
        } else if (k == WatchUi.KEY_UP) {
            n = -1;
        }
        if (n == 0) {
            return false;
        }
        view.moveSel(n, true);
        return true;
    }

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        if (!view.isTouch()) {
            return false;
        }
        view.tapAt(evt.getCoordinates()[1]);
        return true;
    }

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        var d = evt.getDirection();
        turn = 0;

        if (d != WatchUi.SWIPE_UP && d != WatchUi.SWIPE_DOWN) {
            return false;
        }
        // In touch mode, a watch that reports drags has already scrolled.
        if (!(view.isTouch() && dragged)) {
            view.moveSel(d == WatchUi.SWIPE_UP ? 1 : -1, false);
        }
        return true;
    }

    // Only called on watches that report drags.
    function onDrag(evt) {
        dragged = true;
        if (!view.canDrag()) {
            return false;
        }
        var y = evt.getCoordinates()[1];
        var t = evt.getType();
        if (t == WatchUi.DRAG_TYPE_CONTINUE) {
            view.dragBy(y - lastY);
        } else if (t == WatchUi.DRAG_TYPE_STOP) {
            view.dragEnd();
        }
        lastY = y;
        return true;
    }
}
