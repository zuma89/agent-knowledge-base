import GObject from 'gi://GObject';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';
import * as QuickSettings from 'resource:///org/gnome/shell/ui/quickSettings.js';

const HELPER = '/usr/local/libexec/sudo-window-privileged';
const STATE_FILE = '/run/sudo-window.state';
const DEFAULT_MINUTES = 60;
const POLL_SECONDS = 15;
const ICON_ON = 'changes-allow-symbolic';
const ICON_OFF = 'changes-prevent-symbolic';
const DURATIONS = [[15, '15 minutes'], [60, '1 hour'], [240, '4 hours'], [1440, '24 hours']];

// Runs argv; cb(ok, output).
function run(argv, cb) {
    try {
        const proc = Gio.Subprocess.new(argv, Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_MERGE);
        proc.communicate_utf8_async(null, null, (p, res) => {
            try {
                const [, out] = p.communicate_utf8_finish(res);
                cb(p.get_successful(), out ?? '');
            } catch (e) {
                cb(false, String(e));
            }
        });
    } catch (e) {
        cb(false, String(e));
    }
}

// Seconds left on the grant, or 0 when off. The state file is written by the helper.
function secondsLeft() {
    try {
        const [ok, bytes] = GLib.file_get_contents(STATE_FILE);
        if (!ok)
            return 0;
        const expiry = parseInt(new TextDecoder().decode(bytes).trim(), 10);
        return Number.isFinite(expiry) ? Math.max(0, expiry - Math.floor(Date.now() / 1000)) : 0;
    } catch (_e) {
        return 0;
    }
}

function describe(secs) {
    const mins = Math.ceil(secs / 60);
    return mins >= 120 ? `${Math.round(mins / 60)} h left` : `${mins} min left`;
}

const SudoToggle = GObject.registerClass(
class SudoToggle extends QuickSettings.QuickMenuToggle {
    _init() {
        super._init({title: 'Sudo', iconName: ICON_OFF, toggleMode: false});
        this._busy = false;
        this.menu.setHeader(ICON_OFF, 'Passwordless sudo', 'Asks for your password to turn on');

        for (const [mins, label] of DURATIONS) {
            const item = new PopupMenu.PopupMenuItem(`On for ${label}`);
            item.connect('activate', () => this._enable(mins));
            this.menu.addMenuItem(item);
        }
        const off = new PopupMenu.PopupMenuItem('Turn off now');
        off.connect('activate', () => this._disable());
        this.menu.addMenuItem(off);

        // Clicking the tile: on -> off, off -> default duration.
        this.connect('clicked', () => (this.checked ? this._disable() : this._enable(DEFAULT_MINUTES)));
        this.refresh();
    }

    refresh() {
        if (this._busy)
            return;
        const left = secondsLeft();
        this.checked = left > 0;
        this.iconName = left > 0 ? ICON_ON : ICON_OFF;
        this.subtitle = left > 0 ? describe(left) : 'Off';
    }

    _finish(ok, out, what) {
        this._busy = false;
        if (!ok) {
            const line = out.split('\n').map(l => l.trim()).find(l => l) ?? `${what} failed`;
            Main.notifyError('Passwordless sudo', line);
        }
        this.refresh();
    }

    _enable(mins) {
        if (this._busy)
            return;
        this._busy = true;
        this.subtitle = 'Waiting for password…';
        run(['pkexec', HELPER, 'on', String(mins)], (ok, out) => this._finish(ok, out, 'Turning on'));
    }

    _disable() {
        if (this._busy)
            return;
        this._busy = true;
        this.subtitle = 'Turning off…';
        // While the grant is active sudo needs no password; fall back to pkexec if it already lapsed.
        run(['sudo', '-n', HELPER, 'off'], (ok, out) => {
            if (ok)
                return this._finish(true, out, 'Turning off');
            run(['pkexec', HELPER, 'off'], (ok2, out2) => this._finish(ok2, out2, 'Turning off'));
        });
    }
});

const SudoIndicator = GObject.registerClass(
class SudoIndicator extends QuickSettings.SystemIndicator {
    _init() {
        super._init();
        this._indicator = this._addIndicator();
        this._indicator.icon_name = ICON_ON;
        this.toggle = new SudoToggle();
        // The top-bar icon is the reminder that root access is open: only visible while on.
        this.toggle.bind_property('checked', this._indicator, 'visible', GObject.BindingFlags.SYNC_CREATE);
        this.quickSettingsItems.push(this.toggle);
    }
});

export default class SudoWindowToggle extends Extension {
    enable() {
        this._indicator = new SudoIndicator();
        Main.panel.statusArea.quickSettings.addExternalIndicator(this._indicator);
        this._timer = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, POLL_SECONDS, () => {
            this._indicator.toggle.refresh();
            return GLib.SOURCE_CONTINUE;
        });
    }

    disable() {
        if (this._timer) {
            GLib.source_remove(this._timer);
            this._timer = null;
        }
        this._indicator?.quickSettingsItems.forEach(i => i.destroy());
        this._indicator?.destroy();
        this._indicator = null;
    }
}
