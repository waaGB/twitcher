import Toybox.WatchUi;
import Toybox.Lang;

class TwitcherDelegate extends WatchUi.BehaviorDelegate {

    hidden var view;

    function initialize(v) {
        BehaviorDelegate.initialize();
        view = v;
    }

    function onNextPage() as Boolean {
        view.moveSel(1);
        return true;
    }

    function onPreviousPage() as Boolean {
        view.moveSel(-1);
        return true;
    }

    function onSelect() as Boolean {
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

    function onTap(evt as WatchUi.ClickEvent) as Boolean {
        if (view.touchUi) {
            var c = evt.getCoordinates();
            view.tapAt(c[1]);
            return true;
        }
        return false;
    }
}
