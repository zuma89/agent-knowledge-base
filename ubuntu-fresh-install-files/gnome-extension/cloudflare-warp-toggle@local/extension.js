import GObject from 'gi://GObject';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';
import * as QuickSettings from 'resource:///org/gnome/shell/ui/quickSettings.js';

const MANAGER = GLib.build_filenamev([GLib.get_home_dir(), '.local', 'bin', 'cloudflare-manager']);
const POLL_SECONDS = 5;
const ICON = 'network-vpn-symbolic';

// Runs cloudflare-manager <args>; cb(ok, output).
function run(args, cb) {
    try {
        const proc = Gio.Subprocess.new(
            [MANAGER, ...args],
            Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_MERGE);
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

const WarpToggle = GObject.registerClass(
class WarpToggle extends QuickSettings.QuickMenuToggle {
    _init() {
        super._init({title: 'WARP', iconName: ICON, toggleMode: false});
        this._busy = false;
        this._state = 'disconnected';
        this.menu.setHeader(ICON, 'Cloudflare WARP', 'Choose a connection');

        this._items = {};
        for (const [key, label] of [['personal', 'Personal WARP'], ['fireflies', 'Fireflies WARP']]) {
            const item = new PopupMenu.PopupMenuItem(label);
            item.connect('activate', () => this._switch(key));
            this.menu.addMenuItem(item);
            this._items[key] = item;
        }
        this._off = new PopupMenu.PopupMenuItem('Disconnect');
        this._off.connect('activate', () => this._switch('disconnected'));
        this.menu.addMenuItem(this._off);

        // Clicking the tile: on -> disconnect, off -> Personal.
        this.connect('clicked', () => this._switch(this._state === 'disconnected' ? 'personal' : 'disconnected'));
        this.refresh();
    }

    _render() {
        this.checked = this._state === 'personal' || this._state === 'fireflies';
        this.subtitle = {personal: 'Personal', fireflies: 'Fireflies', disconnected: 'Off', error: 'Check status'}[this._state] ?? 'Off';
        for (const [key, item] of Object.entries(this._items))
            item.setOrnament(this._state === key ? PopupMenu.Ornament.CHECK : PopupMenu.Ornament.NONE);
    }

    refresh() {
        if (this._busy)
            return;
        run(['status', '--json'], (ok, out) => {
            if (this._busy)
                return;
            try {
                const s = JSON.parse(out);
                this._state = s.conflict ? 'error' : s.personal?.connected ? 'personal' : s.fireflies?.connected ? 'fireflies' : 'disconnected';
            } catch (_e) {
                this._state = 'error';
            }
            this._render();
        });
    }

    _switch(target) {
        if (this._busy || target === this._state)
            return;
        this._busy = true;
        this.subtitle = 'Switching…';
        const args = target === 'disconnected' ? ['disconnect'] : ['connect', target];
        run(args, (ok, out) => {
            this._busy = false;
            if (!ok) {
                const line = out.split('\n').find(l => l.startsWith('ERROR')) ?? 'cloudflare-manager failed';
                Main.notifyError('Cloudflare WARP', line);
            }
            this.refresh();
        });
    }
});

const WarpIndicator = GObject.registerClass(
class WarpIndicator extends QuickSettings.SystemIndicator {
    _init() {
        super._init();
        this._indicator = this._addIndicator();
        this._indicator.icon_name = ICON;
        this.toggle = new WarpToggle();
        this.toggle.bind_property('checked', this._indicator, 'visible', GObject.BindingFlags.SYNC_CREATE);
        this.quickSettingsItems.push(this.toggle);
    }
});

export default class CloudflareWarpToggle extends Extension {
    enable() {
        this._indicator = new WarpIndicator();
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
