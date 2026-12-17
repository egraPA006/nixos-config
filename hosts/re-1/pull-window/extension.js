import Clutter from 'gi://Clutter';
import GObject from 'gi://GObject';
import Meta from 'gi://Meta';
import Shell from 'gi://Shell';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import {WindowSwitcherPopup} from 'resource:///org/gnome/shell/ui/altTab.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

const PullWindowPopup = GObject.registerClass(
class PullWindowPopup extends WindowSwitcherPopup {
    _init() {
        super._init();
        this._target = Main.layoutManager.currentMonitor;
        Main.layoutManager.connectObject('monitors-changed', () => this.destroy(), this);
    }

    _getWindowList() {
        return global.display.get_tab_list(Meta.TabList.NORMAL, null);
    }

    _initialSelection() {
        const remote = this._items.findIndex(item =>
            item.window.get_monitor() !== this._target.index);
        this._select(Math.max(0, remote));
    }

    // The stock switcher always centers its list on the primary monitor.
    vfunc_allocate(box) {
        this.set_allocation(box);
        const {x, y, width, height} = this._target;
        const [, h] = this._switcherList.get_preferred_height(width);
        const [, naturalWidth] = this._switcherList.get_preferred_width(h);
        const w = Math.min(width, naturalWidth);
        const bounds = new Clutter.ActorBox();
        bounds.x1 = x + Math.floor((width - w) / 2);
        bounds.y1 = y + Math.floor((height - h) / 2);
        bounds.x2 = bounds.x1 + w;
        bounds.y2 = bounds.y1 + h;
        this._switcherList.allocate(bounds);
    }

    // Wait for explicit confirmation and omit the stock close-window shortcuts.
    _resetNoModsTimeout() {}

    _keyPressHandler(key) {
        if (key === Clutter.KEY_Left)
            this._select(this._previous());
        else if (key === Clutter.KEY_Right || key === Clutter.KEY_Tab)
            this._select(this._next());
        else
            return Clutter.EVENT_PROPAGATE;
        return Clutter.EVENT_STOP;
    }

    _finish() {
        const window = this._items[this._selectedIndex]?.window;
        if (!window)
            return;
        if (window.get_monitor() !== this._target.index)
            window.move_to_monitor(this._target.index);
        super._finish();
    }
});

export default class PullWindow extends Extension {
    enable() {
        this._action = global.display.grab_accelerator('<Super>p', Meta.KeyBindingFlags.NONE);
        if (!this._action)
            throw new Error('Super+P is already in use');
        this._binding = Meta.external_binding_name_for_action(this._action);
        Main.wm.allowKeybinding(this._binding, Shell.ActionMode.NORMAL);
        this._signal = global.display.connect('accelerator-activated', (_, action) => {
            if (action !== this._action || this._popup)
                return;
            this._popup = new PullWindowPopup();
            this._popup.connect('destroy', () => (this._popup = null));
            if (!this._popup.show(false, this._binding, 0))
                this._popup.destroy();
        });
    }

    disable() {
        this._popup?.destroy();
        global.display.disconnect(this._signal);
        Main.wm.allowKeybinding(this._binding, Shell.ActionMode.NONE);
        global.display.ungrab_accelerator(this._action);
    }
}
