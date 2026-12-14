# Agent playbook: set up a fresh Ubuntu machine

This file is for a Claude Code session started in this folder to set up the machine it runs on, usually started by `get.sh` with `agent-prompt.txt`. **If you are editing these scripts rather than running them, ignore the steps below.** The full reference is `../ubuntu-fresh-install-runbook.md`.

The user wants you to run the whole setup. They should only have to:
- type their sudo password once (already done by `bootstrap.sh`);
- sign in to Claude (already done);
- do the logins in step 4, in a window you open for them.

Do everything else yourself, in this order.

## 1. Preflight (read-only)

Run these and stop with a clear message if one fails:

| Check | Command | Need |
|---|---|---|
| Ubuntu release | `. /etc/os-release; echo $VERSION_ID $VERSION_CODENAME` | 24.04 or 26.04 |
| Passwordless sudo from bootstrap | `sudo -n true` | exit 0. If not, ask the user to run `./bootstrap.sh` in a terminal |
| Desktop session | `echo $WAYLAND_DISPLAY $DBUS_SESSION_BUS_ADDRESS` | both set. Without them Superwhisper and the GNOME settings are skipped |
| Disk | `df -h /` | at least 25 GB free |
| Network | `curl -fsSI https://archive.ubuntu.com >/dev/null` | exit 0 |

Tell the user in one short message what you found and that the install takes about 10 to 15 minutes without them.

## 2. Install (unattended)

Run `./install.sh` **in the background** (Bash tool with `run_in_background`), then wait for its completion notification. Do not poll in a loop, and **never edit `install.sh` while it runs**: bash reads the script as it goes.

Use the defaults unless the user asked otherwise. Options go on the command line, for example:
- `AI_APPS="claude-code agy grok" ./install.sh`;
- `WITH_DOCKER=0` or `WITH_STEAM=0` in front of the command;
- `./install.sh --skip battery`, to skip a phase by its name.

Phase order and what each does (all safe to re-run):

| Order | Phase | Notes |
|---|---|---|
| 1 | `base` | apt update, base tools, GPU driver |
| 2 | `repos` | vendor apt repos plus the local extras repo (built in the background) |
| 3 | `apt` | one apt transaction for everything with a repo; Docker without sudo; k3d |
| 4 | `debs` | Chrome (made default browser), Claude desktop, ChatGPT |
| 5 | `superwhisper` | per-user installer; starts at login |
| 6 | `user` | nvm/Node, rustup, uv, AI CLIs, in parallel |
| 7 | `input` | Simplified Pinyin |
| 8 | `fonts` | Nerd Fonts, CJK, emoji (before the shell) |
| 9 | `shell` | zsh, Oh My Zsh, Dracula, Starship |
| 10 | `cloudflare` | Personal WARP via wgcf (registers once; `~/wgcf/wgcf-account.toml` marks it done) |
| 11 | `desktop` | GNOME settings, shortcuts, btop launcher |
| 12 | `nightlight` | night light 4000 K |
| 13 | `battery` | 80% charge cap |

When it ends, read the summary at the bottom of the output: `Failed steps:` and `Needs you:`.

## 3. Fix failures

For each failed phase:
1. Read the lines above `failed: <phase>` in the output and any log under `~/.cache/ubuntu-fresh-install/logs/`.
2. Fix the cause if it is outside the scripts: a network blip, a held dpkg lock, a half-configured package (`sudo dpkg --configure -a`).
3. Re-run only that phase: `./install.sh --only <phase>`.
4. Try at most twice per phase. Then report it to the user with the error lines.

If a script itself is wrong, you may patch it locally to finish the setup. Tell the user exactly what you changed. Do not commit or push unless they ask.

## 4. Logins (the user's part)

Run `./open-login.sh`. It opens `login.sh` in a new terminal window, sends a desktop notification, and returns at once.

Then tell the user in chat what to do in that window:
- **gcloud:** paste the code from the browser;
- **Fireflies WARP:** sign in, in the browser;
- **GitHub:** sign in with the browser device flow;
- **GitHub (personal):** sign in as the personal account in the browser (not the work one);
- **1Password:** add the account;
- **AI CLIs:** answer y or n for each CLI.

Wait for the marker file in the background:

```bash
until [ -f ~/.cache/ubuntu-fresh-install/login.done ]; do sleep 5; done; cat ~/.cache/ubuntu-fresh-install/login.done
```

It holds `login.sh`'s exit code. If it is not 0, ask which login they skipped, and offer `./open-login.sh --only <name>` (names: `gcloud,kube,warp,github,github-personal,op,ai`).

## 5. Verify

Run `./verify.sh`. Expect `failed: 0`.

On a real desktop with logins done, these checks may still skip, and that is fine:
- kube contexts, if the user skipped gcloud;
- the battery threshold, on a machine without a battery.

Fix and re-run phases for any failure (step 3), then run `./verify.sh` again.

## 6. Tear down (always)

Run `./teardown.sh`, even if earlier steps failed. It removes the temporary passwordless-sudo rule from bootstrap. After it, your `sudo` stops working; that is expected. The narrow battery rule in `/etc/sudoers.d/battery-limit` stays.

## 7. Report

Give the user, briefly:
- the verify result (passed / failed / skipped);
- anything you fixed or patched;
- what is left for them:
  - **log out and back in once**, for zsh, the `docker` and `kvm` groups, Pinyin and the GNOME settings;
  - **open each desktop app and sign in:** Claude, ChatGPT, Slack, Superwhisper (pick Offline or Cloud, allow the microphone), Antigravity, 1Password, Steam, WeChat, moomoo;
  - **daily use:** `sudo apt update && sudo apt upgrade` updates every app later.

## Rules

- **Logins:** never run `login.sh`, `gcloud auth login`, `gh auth login`, `op account add` or `warp-cli registration new` yourself. They need the user's browser and typed input; use `open-login.sh`.
- **No secrets in the chat:** never print or paste tokens, keys, `~/wgcf/*`, `~/.kube/config` or `~/.ssh/*`.
- **Sudo:** never use `--no-sandbox`, disable AppArmor, or widen sudo rules.
- **Destructive commands:** do not run `rm -rf` outside `~/.cache/ubuntu-fresh-install`, `apt purge`, or anything that removes user data without asking.
- **WARP registration:** `wgcf register` creates a Cloudflare account. The `cloudflare` phase runs it only when `~/wgcf/wgcf-account.toml` is missing. Never delete that file to "retry".
