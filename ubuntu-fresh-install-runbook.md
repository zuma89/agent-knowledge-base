# Ubuntu Fresh-Install Runbook

**Written:** 13 December 2026
**Based on:** `omarchy-fresh-install-runbook.md` (29 November 2026). Same tools and logins, ported to Ubuntu. Hyprland, the Omarchy bar and Omarchy plugins are replaced with GNOME settings.
**Target machine:** fresh Ubuntu Desktop **24.04 LTS (noble)** or **26.04 LTS (resolute)**, amd64, GNOME on Wayland.
**Purpose:** Bring a new Ubuntu machine to the same working state as the Omarchy reference machine, in one command, with the AI apps and CLIs that Omarchy ships as packages. After that, `sudo apt update && sudo apt upgrade` keeps every app current (see [Updates](#updates-apt-update--apt-upgrade-covers-everything)).
**Status:** Scripts were tested in Ubuntu 24.04 and 26.04 containers: a fresh run, then a re-run, then `verify.sh` (see Reference E). Steps that need systemd, a desktop session or a real network tunnel cannot run in a container. Those steps were not run end to end on hardware.

## Start here: let Claude Code run the setup (recommended)

You type one command and sign in to Claude. Claude Code then runs, watches and fixes the install, and calls you only for the logins.

On the fresh Ubuntu desktop, open a Terminal and run:

```bash
curl -fsSL https://raw.githubusercontent.com/zuma89/agent-knowledge-base/main/ubuntu-fresh-install-files/get.sh | bash
```

What happens, in order:

| Step | Who | What |
|---|---|---|
| 1 | `get.sh` | installs git, clones this repo to `~/Documents/Github/agent-knowledge-base` (or updates it) |
| 2 | **you**, once | type your sudo password: `bootstrap.sh` adds a temporary passwordless-sudo rule and installs Claude Code from Anthropic's apt repo |
| 3 | **you**, once | Claude Code starts in `ubuntu-fresh-install-files/` with the prompt in `agent-prompt.txt`; sign in to Claude in the browser |
| 4 | Claude | preflight: Ubuntu release, sudo, desktop session, disk, network |
| 5 | Claude | `./install.sh` in the background (10 to 15 minutes); re-runs any failed phase with `--only` |
| 6 | **you** | Claude runs `./open-login.sh`: a terminal window opens with `login.sh` (gcloud, Fireflies WARP, GitHub, 1Password, AI CLIs) and a notification. Claude waits for it to finish |
| 7 | Claude | `./verify.sh`, then `./teardown.sh` (removes the passwordless-sudo rule), then a report |
| 8 | **you** | log out and back in once; open each desktop app and sign in |

Claude follows `ubuntu-fresh-install-files/CLAUDE.md` (the agent playbook). `ubuntu-fresh-install-files/.claude/settings.json` pre-approves only the setup scripts and a few read-only checks, so Claude asks before anything else. It also blocks reads of `~/wgcf`, `~/.ssh` and `~/.kube/config`.

To read `get.sh` before running it, or to start by hand:

```bash
sudo apt-get update && sudo apt-get install -y git
git clone https://github.com/zuma89/agent-knowledge-base.git ~/Documents/Github/agent-knowledge-base
cd ~/Documents/Github/agent-knowledge-base/ubuntu-fresh-install-files
./bootstrap.sh                          # sudo password once, Claude Code
claude "$(cat agent-prompt.txt)"        # Claude runs the rest
```

`NO_AGENT=1` makes `get.sh` stop after the bootstrap. `BRANCH=<name>` clones another branch.

## How to use this runbook

The scripts in `ubuntu-fresh-install-files/` do every phase. Without an agent, run them yourself as below. The phases below say what each script does and why, so you can also run a phase by hand.

```bash
sudo apt-get update && sudo apt-get install -y git
mkdir -p ~/Documents/Github && cd ~/Documents/Github
git clone https://github.com/zuma89/agent-knowledge-base.git      # or the SSH remote once keys exist
cd agent-knowledge-base/ubuntu-fresh-install-files
./run-all.sh                    # bootstrap, install, login, verify, teardown
```

`run-all.sh` asks for your sudo password once. Then it runs unattended until `login.sh`, which needs a browser. The temporary passwordless-sudo rule is always removed at the end, even after a failure.

You can also run the steps one at a time:

| Script | Phase | Who | What |
|---|---|---|---|
| `bootstrap.sh [--no-claude]` | B | you (password once) | Temporary `NOPASSWD` sudo rule, base tools, Claude Code (from Anthropic's apt repo) |
| `install.sh [--only …] [--skip …]` | 0 to 5 | script | Everything without a login. Safe to re-run. |
| `login.sh [--only gcloud,kube,warp,github,op,ai]` | 6 | **you** | Browser logins |
| `verify.sh` | 7 | script | Read-only checks. Exits non-zero on any failure. |
| `teardown.sh` | 8 | script | Removes the sudo rule |
| `ubuntu-extras-update repo\|user\|status` | after | apt hook | Installed to `/usr/local/sbin`. Keeps the apps without a vendor apt repo under `apt upgrade`. |
| `test/container-test.sh [image]` | test | script | Runs bootstrap, install twice, an `apt update` through the hooks, and verify in a throwaway Podman container |
| `get.sh` | start | you, one command | Installs git, clones the repo, runs `bootstrap.sh`, starts Claude Code with `agent-prompt.txt` |
| `open-login.sh [--only …]` | 6 | Claude | Opens `login.sh` in a new terminal window for you; writes `~/.cache/ubuntu-fresh-install/login.done` when it ends |

`install.sh --list` prints the phase names: `base repos apt debs superwhisper user input fonts shell cloudflare desktop nightlight battery`.

To run the parts that need a desktop session again from a desktop terminal: `./install.sh --only superwhisper,desktop,nightlight,input,fonts,shell`.

**Choosing AI apps:** set `AI_APPS` to a space-separated list. Default: `claude-code claude-desktop chatgpt antigravity agy grok codex copilot opencode openmausbot superwhisper cursor`. Off by default: `gemini`. Example: `AI_APPS="claude-code claude-desktop agy grok" ./install.sh`.

**Other switches:** `WITH_STEAM=0` skips Steam and the i386 architecture. `WITH_DOCKER=0` skips Docker Engine.

**Install rule on Ubuntu:**
1. Use the Ubuntu archive or the vendor's signed apt repo. That keeps updates on `apt upgrade` and unattended-upgrades.
2. Otherwise use the vendor .deb that adds its own repo (Claude desktop, ChatGPT, Chrome).
3. Otherwise put the vendor's .deb, tarball or binary in the **local extras repo** (`/var/lib/ubuntu-extras/repo`). `ubuntu-extras-update` refreshes it from an apt hook, so `apt upgrade` updates it too.
4. Only tools that must live in the user's home (nvm, rustup, uv, the AI CLIs that update themselves, Superwhisper, Oh My Zsh) use the vendor's user-level installer. A second apt hook updates them on `sudo apt update`.

Avoid snaps, except Firefox, which Ubuntu ships as one. Avoid `npm -g` unless npm is the only channel.

**Secrets:** nothing in this repo holds keys or tokens. `~/wgcf/*`, `~/.kube/config`, `~/.ssh/*`, and every app and CLI login stay on the machine. Recreate them on each machine.

## Contents

| Phase | What | Who |
|---|---|---|
| B | Bootstrap: temporary sudo rule, Claude Code | you (password) |
| 0 | Update, universe and multiverse, i386, base tools, GPU driver | script |
| 1a | Vendor apt repos and the local extras repo (built in parallel), one `apt update` | script |
| 1b | apt packages, one transaction (archive, vendor and extras packages) | script |
| 1c | Chrome, Claude desktop, ChatGPT: .debs that add their own repo | script |
| 1d | User-space installs: AI CLIs, Node (nvm), Rust, uv/cqlsh (in parallel, from phase 1a on) | script |
| 1e | Superwhisper (dictation), started at every login | script |
| 1f | Chinese input (IBus Pinyin) | script |
| 1g | Fonts: Nerd Fonts, CJK, emoji | script |
| 2 | Shell: zsh as default, Oh My Zsh, Dracula, Starship | script |
| 3 | Cloudflare WARP Personal, Cloudflare manager | script |
| 4 | GNOME: natural scroll, shortcuts, terminal theme and font, default browser | script |
| 5 | Night light | script |
| 6 | Logins: gcloud and Kubernetes, WARP Fireflies, GitHub, 1Password, AI CLIs | **you** |
| 7 | Verification | script |

### Why the order is fast

- **One apt update and one apt transaction.** All repos are added first (phase 1a), then a single `apt update`. Archive, vendor and extras packages go in one `apt-get install` (1b). apt resolves dependencies once, and dpkg triggers (desktop database, icon cache, font cache, man-db) run once instead of once per package.
- **The extras repo builds while the vendor repos are added.** `ubuntu-extras-update repo --force` downloads Antigravity, Compass, Elasticvue, OpenMausBot, moomoo, WeChat, Go, Nerd Fonts, Starship, terragrunt, wgcf, caligula and k3d in parallel, in the background of phase 1a.
- **Downloads overlap with apt.** Phase 1d does not take the dpkg lock: AI CLIs, Node, Rust and uv all go to `~/.local`, `~/.nvm` or `~/.cargo`. So 1d runs in the background from phase 1a on. Each job writes its own log in `~/.cache/ubuntu-fresh-install/logs/`.
- **Re-runs are cheap.** Installed packages are skipped. Self-updating CLIs are not downloaded again. The extras repo downloads a release only once.

### Updates: `apt update && apt upgrade` covers everything

| What | Updated by |
|---|---|
| Ubuntu packages, vendor repos (1Password, gcloud, kubectl, Brave, **Slack**, gh, tofu, vault, mongosh, WARP, Docker, **Claude Code**) | their apt repos |
| Chrome, **Claude desktop**, **ChatGPT** | the repos their .debs added |
| **Antigravity**, OpenMausBot, Compass, Elasticvue, moomoo, WeChat, Cursor (opt-in), **Go**, Nerd Fonts, Starship, terragrunt, wgcf, caligula, k3d | the local extras repo: `APT::Update::Pre-Invoke` runs `ubuntu-extras-update repo` before apt reads the lists |
| nvm Node LTS (and global npm packages), rustup, uv and cqlsh, Grok Build, opencode, Copilot CLI, **Superwhisper**, Oh My Zsh and the Dracula theme | `APT::Update::Post-Invoke-Success` runs `ubuntu-extras-update user` for the user who ran `sudo apt update` |
| Antigravity CLI (`agy`), Codex CLI | themselves, in the background |
| Superwhisper | also `superwhisper-update.timer`, every 6 hours |

How the hooks behave:
- `/etc/apt/apt.conf.d/99ubuntu-extras` holds both hooks. Each one is `|| true`, so a vendor outage never breaks `apt update`.
- The repo hook checks upstream at most once an hour (`MIN_INTERVAL_MIN` in `/etc/ubuntu-extras.conf`). It downloads a release only when the version changes, and keeps one .deb per app. Go comes from go.dev with its SHA-256 checked. Single binaries are wrapped into `<name>-bin` .debs in `/usr/bin`.
- The extras source is `file:/var/lib/ubuntu-extras/repo`, marked `Trusted: yes`. It is a root-owned local folder; its .debs come from the vendors over HTTPS.
- The user hook runs only for an interactive `sudo apt update` (it needs `SUDO_USER`). The daily apt timer and unattended-upgrades run as root with no user, so they skip it. It runs at most once an hour, as that user, with a 15-minute timeout.
- Turn off the user hook with `USER_UPDATES=0` in `/etc/ubuntu-extras.conf`. Force a check with `sudo ubuntu-extras-update repo --force`. List the local packages with `ubuntu-extras-update status`.

---

## Phase B. Bootstrap

`bootstrap.sh`:
1. Writes `/etc/sudoers.d/90-claude-bootstrap` (`$USER ALL=(ALL) NOPASSWD: ALL`). `visudo -c` checks the file first.
2. Installs `git curl ca-certificates gnupg openssh-client`.
3. Installs Claude Code from Anthropic's apt repo (`https://downloads.claude.ai/claude-code/apt/stable`, key `https://downloads.claude.ai/keys/claude-code.asc`, the same key as Claude desktop), so Claude Code can drive the rest if you want. `apt upgrade` updates it.

`teardown.sh` removes the sudo rule. **Do not keep the rule after setup.**

## Phase 0. Base system

```bash
sudo sed -i -E '/^Components:/{/universe/!s/$/ universe/;/multiverse/!s/$/ multiverse/}' /etc/apt/sources.list.d/ubuntu.sources
sudo dpkg --add-architecture i386                       # Steam only
sudo apt-get update && sudo apt-get full-upgrade -y
sudo apt-get install -y ca-certificates curl wget gnupg git openssh-client jq unzip zstd xz-utils file \
  build-essential pkg-config ripgrep fd-find fzf htop btop tree python3 software-properties-common apt-utils desktop-file-utils
sudo ubuntu-drivers install                             # GPU driver, e.g. NVIDIA on the GTX 1050 Ti
```

`apt-utils` provides `apt-ftparchive` for the extras repo. The script skips `ubuntu-drivers` in containers. On Ubuntu, `fd` is `fdfind`. Phase 2 adds `alias fd=fdfind`.

## Phase 1a. Vendor apt repos and the local extras repo

Each repo gets its own keyring in `/etc/apt/keyrings/<name>.gpg` and a deb822 `/etc/apt/sources.list.d/<name>.sources` with `Signed-By:`, so a key is trusted only for its own repo. For repos with one suite per release, the script checks whether `dists/<codename>/Release` exists and falls back to `noble` if not. On 13 Dec 2026 all of them served `resolute`.

| Name | Key | URI, suite, component | Provides |
|---|---|---|---|
| claude-code | `https://downloads.claude.ai/keys/claude-code.asc` | `https://downloads.claude.ai/claude-code/apt/stable stable main` | `claude-code` (`/usr/bin/claude`) |
| 1password | `https://downloads.1password.com/linux/keys/1password.asc` | `https://downloads.1password.com/linux/debian/amd64 stable main` | `1password`, `1password-cli` (plus the debsig policy) |
| google-cloud-sdk | `https://packages.cloud.google.com/apt/doc/apt-key.gpg` | `https://packages.cloud.google.com/apt cloud-sdk main` | `google-cloud-cli`, `google-cloud-cli-gke-gcloud-auth-plugin`, `kubectl` |
| brave-browser | `https://brave-browser-apt-release.s3.brave.com/brave-browser-archive-keyring.gpg` | `https://brave-browser-apt-release.s3.brave.com/ stable main` | `brave-browser`, `brave-origin` |
| slack | `https://packagecloud.io/slacktechnologies/slack/gpgkey` | `https://packagecloud.io/slacktechnologies/slack/debian/ jessie main` | `slack-desktop` (Slack's own repo; the suite is named `jessie` for every release) |
| github-cli | `https://cli.github.com/packages/githubcli-archive-keyring.gpg` | `https://cli.github.com/packages stable main` | `gh` |
| opentofu | `https://get.opentofu.org/opentofu.gpg` + `https://packages.opentofu.org/opentofu/tofu/gpgkey` | `https://packages.opentofu.org/opentofu/tofu/any/ any main` | `tofu` |
| hashicorp | `https://apt.releases.hashicorp.com/gpg` | `https://apt.releases.hashicorp.com <codename> main` | `vault` |
| cloudflare-warp | `https://pkg.cloudflareclient.com/pubkey.gpg` | `https://pkg.cloudflareclient.com/ <codename> main` | `cloudflare-warp` |
| mongodb-org-8.0 | `https://pgp.mongodb.com/server-8.0.asc` | `https://repo.mongodb.org/apt/ubuntu <codename>/mongodb-org/8.0 multiverse` | `mongodb-mongosh` |
| docker | `https://download.docker.com/linux/ubuntu/gpg` | `https://download.docker.com/linux/ubuntu <codename> stable` | Docker Engine, buildx, compose |

MongoDB is pinned to the 8.0 series because 8.2 has no `resolute` suite yet. The `resolute` 8.0 suite exists but holds no `mongodb-mongosh` (Dec 2026), so the script uses a suite only if `mongodb-mongosh` is in its index, else `noble` (mongosh is a static build). Only the shell comes from that repo; no server is installed.

The same phase sets up the local extras repo:
1. Installs `ubuntu-extras-update` to `/usr/local/sbin`.
2. Writes `/etc/ubuntu-extras.conf` (the items, from `AI_APPS`) and the apt hooks in `/etc/apt/apt.conf.d/99ubuntu-extras`.
3. Adds `/etc/apt/sources.list.d/ubuntu-extras.sources` (`file:/var/lib/ubuntu-extras/repo`, `Suites: ./`, `Trusted: yes`).
4. Runs `ubuntu-extras-update repo --force` in the background, then waits for it before the single `apt update`.

| Item | Package | Source |
|---|---|---|
| **Google Antigravity 2.x** | `antigravity` | `https://storage.googleapis.com/antigravity-public/antigravity-hub/<ver>-<build>/linux-x64/Antigravity.deb`, `<ver>-<build>` read from `https://antigravity.google/download/linux` |
| OpenMausBot | `openmausbot` | GitHub `milind-soni/OpenMausBot` release `OpenMausBot-<ver>-amd64.deb` |
| MongoDB Compass | `mongodb-compass` | `https://downloads.mongodb.com/compass/mongodb-compass_<ver>_amd64.deb` |
| Elasticvue | `elasticvue` | GitHub `cars10/elasticvue` release `.deb` |
| moomoo | `moomoo` | newest `moomoo_desktop_<ver>_amd64.deb` linked from `https://www.moomoo.com/download/linux` |
| WeChat | `wechat` | `https://dldir1v6.qq.com/weixin/Universal/Linux/WeChatLinux_x86_64.deb` (unversioned URL: fetched again when its ETag changes) |
| Zoom Workplace | `zoom` | `https://zoom.us/client/latest/zoom_amd64.deb`, which redirects to `https://cdn.zoom.us/prod/<ver>/zoom_amd64.deb` (version read from the redirect) |
| Cursor editor (`cursor`) | `cursor` | `https://api2.cursor.sh/updates/download/golden/linux-x64-deb/cursor/latest` |
| **Go** | `go-official` | go.dev tarball, version and SHA-256 from `https://go.dev/dl/?mode=json`, unpacked to `/usr/lib/go-official`, `/usr/bin/go` and `/usr/bin/gofmt` linked. Conflicts with Ubuntu's `golang-go`. |
| Nerd Fonts | `fonts-nerd-local` | newest `ryanoasis/nerd-fonts` release: JetBrainsMono, FiraCode, Meslo, in `/usr/share/fonts/truetype/nerd-fonts/` |
| Starship | `starship-bin` | GitHub `starship/starship` release `starship-x86_64-unknown-linux-gnu.tar.gz`, in `/usr/bin` (noble has no `starship` package) |
| terragrunt, wgcf, caligula, k3d | `terragrunt-bin`, `wgcf-bin`, `caligula-bin`, `k3d-bin` | newest GitHub release binaries, in `/usr/bin`. k3d only with Docker (`WITH_DOCKER=1`) |

"Latest" comes from the GitHub `releases/latest` redirect, not the API, so there is no rate limit.

## Phase 1b. apt packages (one transaction)

```
1password 1password-cli google-cloud-cli google-cloud-cli-gke-gcloud-auth-plugin kubectl kubectx
brave-browser slack-desktop gh tofu vault mongodb-mongosh postgresql-client redis-tools screen wireguard-tools cloudflare-warp
python3-gi gir1.2-gtk-4.0 gir1.2-adw-1 pkexec ibus-libpinyin minisign
zsh zsh-autosuggestions zsh-syntax-highlighting fontconfig fonts-noto-cjk fonts-noto-color-emoji fonts-firacode
claude-code
mongodb-compass elasticvue moomoo wechat zoom go-official terragrunt-bin wgcf-bin caligula-bin starship-bin fonts-nerd-local k3d-bin
antigravity openmausbot   (extras repo; cursor is in the default set)
docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin acl
systemd-resolved   (real machine only)
steam-installer    (debconf licence answered in advance)
vlc vlc-plugin-access-extra vainfo
ffmpeg libavcodec-extra gstreamer1.0-libav gstreamer1.0-plugins-base gstreamer1.0-plugins-good
gstreamer1.0-plugins-bad gstreamer1.0-plugins-ugly gstreamer1.0-vaapi libheif-plugin-libde265 libheif-plugin-x265
intel-media-va-driver-non-free   (only when an Intel GPU is found in /sys/class/drm)
```

Mapping from the Omarchy runbook:
- `postgresql-libs` becomes `postgresql-client`, which is the psql client only.
- `valkey` becomes `redis-tools` (`redis-cli`).
- `kubectl` comes from Google's repo, so it matches gcloud.
- Brave comes from Brave's own repo (the reference machine has `brave-bin`). Brave Origin is not installed. Chrome stays the default browser.
- **Slack** comes from Slack's own apt repo. The package ships `/etc/cron.daily/slack`, which would add a second, one-line source for the same URL and put Slack's keys in `/etc/apt/trusted.gpg.d` (trusted for every repo). Two entries for one URL with different `Signed-By` values make `apt update` fail. So phase 1a writes `/etc/default/slack` with `repo_add_once="false"` and `repo_reenable_on_distupgrade="false"` before the install, and the cron job leaves apt alone.
- **VLC and 4K codecs.** `vlc` and `vlc-plugin-access-extra`, plus the full codec set: `ffmpeg`, `libavcodec-extra` (extra FFmpeg decoders and encoders), `gstreamer1.0-libav`, the GStreamer `base`, `good`, `bad` and `ugly` plugins, `gstreamer1.0-vaapi` (GStreamer hardware decode) and the HEIF HEVC plugins (`libheif-plugin-libde265`, `libheif-plugin-x265`). DVD CSS (`libdvd-pkg`) and `ubuntu-restricted-extras` are left out because they ask for a licence or build step. `install.sh` adds `intel-media-va-driver-non-free` only when an Intel GPU is present (PCI vendor 0x8086); `verify.sh` checks `vlc` and `vlc-plugin-access-extra`. The Intel driver gives hardware decode of H.264, HEVC (8 and 10-bit), VP9 and AV1 through VA-API. Check it with `vainfo`, which should list those profiles with `VAEntrypointVLD`. In VLC, set Tools > Preferences > Input / Codecs > Hardware-accelerated decoding to "VA-API video decoder via DRM" if Automatic does not pick it. On a stale index, `apt-get install` fails with 404s: run `sudo apt-get update` first. Tested on 26.04 with an Intel Arc Pro 130T/140T (Arrow Lake): VLC 3.0.23, iHD 26.1.2.
- `python3-gi`, `gir1.2-gtk-4.0` and `gir1.2-adw-1` are for the Cloudflare manager GUI.
- `minisign` lets the Superwhisper installer check the release signature, not only its SHA-256.
- moomoo's postinst runs `update-desktop-database ~/.local/share/applications` as the sudo user, so the script creates that folder first. It also opens TCP 8080 in ufw; the script closes it again (Reference B).

The user is added to `kvm`: Claude desktop's Cowork runs a local VM, which needs it. Group changes take effect at the next login.

**Docker without sudo, during the setup.** Right after the apt transaction, `docker_nonroot` in `install.sh`:

1. adds the user to the `docker` group (permanent, from the next login);
2. runs `systemctl enable --now docker.socket docker.service`;
3. runs `setfacl -m u:$USER:rw /var/run/docker.sock`, so this login session can use `docker` (and `k3d`) without sudo or a re-login;
4. checks `docker info` without sudo, and fails the phase if it does not work.

The socket ACL is lost when dockerd restarts; by then the group applies. In a container (no systemd) only step 1 runs.

**k3d** (`k3d-bin` from the extras repo) installs with Docker. `k3d cluster create dev` works as the user straight after the install.

`apt_install` skips a package that has no candidate on this release and warns. It does not abort the batch.

## Phase 1c. .debs that add their own apt repo

Installed once from the vendor .deb (downloaded in parallel, one `apt install`). After that their own repos update them.

**Chrome becomes the default browser right after it installs** (`chrome_default` in `install.sh`). No desktop session is needed:

```bash
sudo update-alternatives --set x-www-browser /usr/bin/google-chrome-stable       # Brave also registers here
sudo update-alternatives --set gnome-www-browser /usr/bin/google-chrome-stable
xdg-mime default google-chrome.desktop x-scheme-handler/http x-scheme-handler/https text/html application/xhtml+xml
```

`xdg-mime` writes `~/.config/mimeapps.list`, which GNOME and `xdg-open` read. Phase 4 runs the same step again, plus `xdg-settings set default-web-browser google-chrome.desktop`.

| App | Package | Source | Repo it adds |
|---|---|---|---|
| Google Chrome | `google-chrome-stable` | `https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb` | Google's |
| **Claude desktop** (official Linux beta) | `claude-desktop` | newest `Filename:` in `https://downloads.claude.ai/claude-desktop/apt/stable/dists/stable/main/binary-amd64/Packages` | the signed Anthropic repo (key fingerprint `31DD DE24 DDFA B679 F42D 7BD2 BAA9 29FF 1A7E CACE`), plus an unattended-upgrades rule |
| **ChatGPT desktop** (Codex app, Linux preview) | `chatgpt` | `https://persistent.oaistatic.com/codex-app-prod/linux/deb/latest/chatgpt_amd64.deb` | OpenAI's |

Notes:
- The Claude desktop repo has `Release` + `Release.gpg` and no `InRelease`. apt handles that.

## Phase 1d. User-space installs (parallel)

Each job runs in the background with its own log. None of them edits `~/.bashrc` or `~/.zshrc`, because `~/.local/bin` is already on `PATH` when they run. The Antigravity CLI installer adds a PATH block anyway; the script removes it. The test loop checks this with a diff of `~/.bashrc`.

| Job | Command | Installs | Updated by |
|---|---|---|---|
| **Antigravity CLI** | `curl -fsSL https://antigravity.google/cli/install.sh \| bash` | `~/.local/bin/agy` | itself. The script also writes `~/.gemini/antigravity-cli/settings.json` `{"altScreenMode":"always"}`, the same default Omarchy sets. |
| **Grok Build** | `curl -fsSL https://x.ai/cli/unified/install.sh \| bash` | `grok`, `cursor-agent`/`agent`, `agent-host` in `~/.grok/bin`, linked in `~/.local/bin` | user hook (`grok update`) |
| **Codex CLI** | `curl -fsSL https://chatgpt.com/codex/install.sh \| CODEX_NON_INTERACTIVE=1 sh` | `~/.local/bin/codex` | itself |
| **GitHub Copilot CLI** | `curl -fsSL https://gh.io/copilot-install \| PREFIX=~/.local bash` | `~/.local/bin/copilot` | user hook (reinstalls when a newer release exists) |
| **opencode** | `curl -fsSL https://opencode.ai/v2/install \| bash -s -- --no-modify-path` | `~/.opencode/bin/opencode`, linked in `~/.local/bin` | user hook (`opencode upgrade`) |
| Node and npm | nvm only (newest tag from `git ls-remote`), `PROFILE=/dev/null`, `nvm install --lts --latest-npm`, default alias `lts/*`. No apt `nodejs`/`npm`. | `~/.nvm` | user hook (new LTS: `nvm install --lts --reinstall-packages-from=default`) |
| Gemini CLI (opt-in `gemini`) | `npm install -g @google/gemini-cli` under the nvm Node | `gemini` | user hook (`npm update -g`) |
| Rust | `rustup` (`-y --no-modify-path`) | `~/.cargo/bin` | user hook (`rustup update stable`) |
| uv and cqlsh | astral installer (`UV_NO_MODIFY_PATH=1`), then `uv tool install cqlsh` | `~/.local/bin` | user hook (`uv self update`, `uv tool upgrade --all`) |

Claude Code is not here: it comes from Anthropic's apt repo (phase 1a).

Why some choices differ from Omarchy:
- **Go uses the go.dev release, not Ubuntu's `golang-go`**, which is several releases behind. It is packaged in the extras repo, so `apt upgrade` updates it.
- **Rust uses rustup, not apt.** Ubuntu's `rustc` lags months behind. On Omarchy, pacman's rolling `rust` was current.
- **Cursor CLI is part of Grok Build.** cursor.com/docs/cli now redirects to docs.grok.com, and the unified Grok installer links `cursor-agent`. There is no separate Cursor CLI step.
- **Gemini CLI is opt-in.** Since 18 June 2026, personal and AI Pro/Ultra accounts use `agy`. Gemini CLI is for Code Assist Standard/Enterprise.
- **No Grok desktop app exists for Linux.** Use grok.com in Chrome, or install it as a web app with Chrome's "Install page as app".

## Phase 1e. Superwhisper (dictation, starts at login)

```bash
curl -fsSL https://tux.superwhisper.com/install.sh | sh      # as the user, never as root
```

- Ubuntu 24.04+ on GNOME Wayland is a supported target. The official installer reads `https://tux.superwhisper.com/stable.json`, downloads the release tarball, and checks its SHA-256. It also checks the minisign signature, because phase 1b installs `minisign`.
- It installs the app to `~/.local/share/superwhisper/app/current` and `~/.local/bin/superwhisper`. It asks sudo for its apt dependencies, which works because of the bootstrap rule.
- **Starts at login:** it enables the user unit `superwhisper.service` (`WantedBy=graphical-session.target`), so the app starts with every GNOME session. The script runs `systemctl --user enable superwhisper.service` again and checks it.
- **Updates:** `superwhisper-update.timer` applies updates every 6 hours. The `sudo apt update` user hook also runs `superwhisper update apply`.
- On GNOME it links a Shell extension (recording pill and top-bar menu). The extension takes effect at the next login.
- It needs a systemd user session. Without one (a container, or install.sh over SSH without a login session), the phase prints a "next step" instead: run `./install.sh --only superwhisper` from a desktop terminal.
- After install: open Superwhisper, sign in, choose Offline or Cloud processing, and allow the microphone.
- **Hold-to-talk on F9 (GNOME portal), no login prompt.** Superwhisper binds F9 through the GNOME global-shortcuts portal. If it starts before GNOME's shortcut services are ready, GNOME refuses the bind and shows "Add keyboard shortcut" at every login. Fix: start the unit only after those services. Create the drop-in, then reload and restart:

  ```bash
  mkdir -p ~/.config/systemd/user/superwhisper.service.d
  cat > ~/.config/systemd/user/superwhisper.service.d/wait-for-shortcuts.conf <<'EOF'
  [Unit]
  # Start only after GNOME's shortcut provider is up, so the portal bind is accepted at login.
  Wants=org.gnome.SettingsDaemon.MediaKeys.target xdg-desktop-portal-gnome.service
  After=org.gnome.SettingsDaemon.MediaKeys.target xdg-desktop-portal-gnome.service
  EOF
  systemctl --user daemon-reload && systemctl --user restart superwhisper
  ~/.local/bin/superwhisper shortcuts show | grep desktop_unavailable   # no output = bound
  ```

  Then press F9 in a text field. Check the login behaviour by logging out and back in: no "Add keyboard shortcut" window should appear. Tested on the reference machine, 15 Dec 2026: login no prompt, F9 dictation works. If the prompt returns, run `shortcuts apply` and see [Reference B](#b-gotchas).

## Phase 1f. Chinese input (Simplified Pinyin)

GNOME uses IBus natively, so Ubuntu uses `ibus-libpinyin` instead of Omarchy's fcitx5. The script:

1. installs `ibus-libpinyin` (plus the dconf and gsettings pieces, which Ubuntu Desktop already has);
2. appends `('ibus', 'libpinyin')` to `org.gnome.desktop.input-sources sources`, keeping the existing sources;
3. sets `com.github.libpinyin.ibus-libpinyin.libpinyin init-simplified-chinese true`, so Pinyin types Simplified characters.

No desktop session is needed. Without one (SSH, a TTY, a container), `gs` in `lib.sh` runs `gsettings` inside `dbus-run-session`; the values go to `~/.config/dconf/user` and GNOME uses them at the next login. Chinese glyphs come from `fonts-noto-cjk` (phase 1g). Switch input with **Super + Space**.

## Phase 1g. Fonts

- apt: `fonts-noto-cjk` (Chinese), `fonts-noto-color-emoji`, `fonts-firacode`.
- Nerd Fonts: `fonts-nerd-local` from the extras repo, system-wide in `/usr/share/fonts/truetype/nerd-fonts/`: **JetBrainsMono** (Omarchy's font), FiraCode and Meslo. The package's font trigger runs `fc-cache`. `apt upgrade` installs new Nerd Fonts releases.
- **Fonts come before zsh.** Starship and the Dracula theme draw Nerd Font glyphs. So this phase runs before phase 2 and sets the GNOME monospace font to `JetBrainsMono Nerd Font 11` straight away; GNOME Terminal and Ptyxis use that font by default. Phase 2 also checks `fc-list` for the font and runs this phase first if it is missing, so `install.sh --only shell` cannot skip it.

## Phase 2. Shell: zsh, Oh My Zsh, Dracula, Starship

```bash
sudo apt-get install -y zsh zsh-autosuggestions zsh-syntax-highlighting starship-bin
curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh \
  | RUNZSH=no CHSH=no KEEP_ZSHRC=yes sh -s -- --unattended
C=~/.oh-my-zsh/custom
git clone --depth 1 https://github.com/dracula/zsh.git $C/themes/dracula-src
ln -sfn $C/themes/dracula-src/dracula.zsh-theme $C/themes/dracula.zsh-theme
ln -sfn $C/themes/dracula-src/lib $C/themes/lib
sed -i -E 's/^ZSH_THEME=.*/ZSH_THEME="dracula"/' ~/.zshrc
sed -i -E 's/^plugins=\(.*\)/plugins=(git kubectl gcloud docker golang)/' ~/.zshrc
sed -i "/^ZSH_THEME=/a zstyle ':omz:update' mode disabled" ~/.zshrc     # the apt user hook updates it
cp ubuntu-fresh-install-files/starship.toml ~/.config/starship.toml      # Dracula palette
sudo chsh -s "$(command -v zsh)" "$USER"
```

Then the script appends this block to `~/.zshrc` once (marker `# --- fresh-install additions ---`):

```zsh
typeset -U path
path=("$HOME/.local/bin" $path "$HOME/go/bin")
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
export NVM_DIR="$HOME/.nvm"
[ -s "$NVM_DIR/nvm.sh" ] && . "$NVM_DIR/nvm.sh"
alias k='kubectl'
alias ll='ls -la'
alias fd='fdfind'
# fzf key bindings: `fzf --zsh` (0.48+), else Ubuntu's example files (not the Oh My Zsh plugin,
# which fails when /usr/share/doc is excluded, as in minimal images).
if [[ ! -o zle || ! -t 0 ]]; then :   # no terminal: nothing to bind
elif fzf --zsh >/dev/null 2>&1; then source <(fzf --zsh)
else for f in /usr/share/doc/fzf/examples/{key-bindings,completion}.zsh; do if [ -r "$f" ]; then source "$f"; fi; done; fi
[ -r /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh ] && source /usr/share/zsh-autosuggestions/zsh-autosuggestions.zsh
command -v starship >/dev/null 2>&1 && eval "$(starship init zsh)"
[ -r /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh ] && source /usr/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh
```

- **zsh-autosuggestions and zsh-syntax-highlighting come from apt**, so `apt upgrade` updates them. Syntax highlighting is sourced last, as its README requires.
- Go is `/usr/bin/go`, already on `PATH`. Only `~/go/bin` (from `go install`) is added.
- **Starship draws the prompt.** `starship init` runs last, so it replaces the Oh My Zsh theme prompt. `ZSH_THEME="dracula"` stays as the fallback if Starship is removed.
- `starship.toml` is the official Dracula palette (draculatheme.com/starship). It adds a kube-context segment, shown in **red for any `production` context**.
- The Oh My Zsh `kubectl` plugin gives completion for `kubectl` and `k`. `gcloud` and `docker` completions come from their plugins.
- With a desktop session, phase 2 also sets Dracula colours on the default terminal profile: GNOME Terminal palette, or Ptyxis palette `dracula`.
- The new shell starts at the next login. Until then, run `exec zsh`.
- Bash stays installed and `~/.bashrc` is untouched. Ubuntu's `~/.profile` still adds `~/.local/bin` for the GNOME session.

## Phase 3. Cloudflare WARP (Personal + Fireflies, mutually exclusive)

These are the same files and design as Omarchy phase 3. The full detail is in `omarchy-cloudflare-manager.md`. The script does the following:

1. Installs `cloudflare-manager-privileged` to `/usr/local/libexec` (root:root, mode 755), and `cloudflare-manager` and `cloudflare-manager-gui` to `~/.local/bin`.
2. Enables `systemd-resolved`. It is the default on Ubuntu Desktop.
3. Passes the WARP Terms of Service gate (`printf 'y\n' | script -qc 'warp-cli registration show' /dev/null`).
4. Runs `wgcf register` and `wgcf generate` in `~/wgcf`. It replaces the `DNS =` line with `resolvectl` `PostUp`/`PreDown` hooks and installs the profile as `/etc/wireguard/wgcf-personal.conf` (mode 600). It brings the tunnel up, checks `warp=on`, and brings it down again.
5. Disables `wg-quick@wgcf-personal` and `warp-svc` at boot (Personal WARP is started by hand or from the WARP toggle).

On GNOME, Polkit's own agent answers `pkexec`. The GUI uses GTK4/libadwaita. Without Omarchy, it uses its built-in default colours.

In a container (no systemd), steps 2 to 5 are skipped. Step 4 also registers a new Cloudflare account, so the test loop must never run it.

## Phase 4. GNOME desktop

Phase 4 runs only with a desktop session. Otherwise `install.sh` lists it under "Needs you" with the re-run command.

| Omarchy (Hyprland) | Ubuntu (GNOME) |
|---|---|
| natural scroll in `input.lua` | `org.gnome.desktop.peripherals.touchpad natural-scroll true`, and the same for `mouse` |
| `SUPER + ALT + C` Cloudflare manager | custom shortcut `<Super><Alt>c` runs `~/.local/bin/cloudflare-manager-gui`, plus a launcher entry |
| `SUPER + SHIFT + A` Claude Code | custom shortcut `<Super><Shift>a` opens `claude` in Ptyxis (26.04) or GNOME Terminal (24.04) |
| `SUPER + SHIFT + T` Activity (btop) | custom shortcut `<Super><Shift>t` opens `btop` in the terminal. An "Activity Monitor" launcher entry (`~/.local/share/applications/activity-monitor.desktop`) does the same. `~/.config/btop/btop.conf` comes from `ubuntu-fresh-install-files/btop.conf`: Omarchy's settings (vim keys, braille graphs, rounded corners) with the Dracula theme that ships with btop. Copied once; btop rewrites the file itself |
| terminal theme and font | set earlier, in phases 1g (font) and 2 (Dracula colours) |
| default browser Chrome | set in phase 1c; here again, plus `xdg-settings set default-web-browser google-chrome.desktop` |
| `gaps_out = 10` (window gap) | the **Window Padding** extension (`window-padding@pvlamkhtn.github.io`), 10 px on all four edges. See [Window gap](#window-gap-omarchy-gaps_out) |
| `SUPER + W` closes a browser tab, 1Password tiling, bar plugins | no GNOME equivalent: not ported |

### Window gap (Omarchy `gaps_out`)

GNOME has no gap setting. Phase 4 installs the **Window Padding** extension (GNOME Shell 46 to 51, so both 24.04 and 26.04). It grows the screen's reserved edges (the same "struts" the top bar and dock use) by 10 px on every side. Maximized, snapped and tiled windows keep that gap, and fullscreen windows stay edge to edge. Window Padding is an outer gap only. The gap **between** tiled windows comes from Ubuntu's Tiling Assistant (`window-gap` = 10, `maximize-with-gap` = true, screen gaps left at 0 so the outer gap is not doubled). Rounded corners come from **Rounded Window Corners Reborn** (`rounded-window-corners@fxgn`, GNOME Shell 50, vendored like the others, source read: no network, exec or eval). Both extensions appear only after one logout and login.

Why it should not break at startup:
- **Bundled, not downloaded.** The 4 files live in `ubuntu-fresh-install-files/gnome-extension/window-padding@pvlamkhtn.github.io/` (from extensions.gnome.org, version 2). The install needs no network and nothing auto-updates it behind your back. I read the source: it only wraps `Meta.Workspace.set_builtin_struts`, and it undoes that when disabled.
- **Compiled schema.** `install.sh` runs `glib-compile-schemas` on the extension. Without `schemas/gschemas.compiled` the extension ends in `State: ERROR` at every login. This was tested.
- **Values written, not assumed.** `enabled`, and `padding-top/right/bottom/left` = 10 are set with `gsettings --schemadir`, so a change to the extension's defaults cannot change the gap.
- **Enabled list and kill switch.** The uuid is added to `org.gnome.shell enabled-extensions` once (no duplicates on re-run), and `disable-user-extensions` is set to `false`.
- **Shell upgrades.** Leave extension version validation on. If a future GNOME Shell is not in `metadata.json`, the extension is switched off instead of breaking the session. Then drop in the newer release.

A new extension is found only at the next login on Wayland, so **log out and back in once**. Then:

```bash
for e in window-padding@pvlamkhtn.github.io rounded-window-corners@fxgn; do gnome-extensions info $e | grep State; done   # State: ACTIVE x2
gsettings get org.gnome.shell.extensions.tiling-assistant window-gap   # 10
```

Change the gap (live, no login needed):

```bash
d=~/.local/share/gnome-shell/extensions/window-padding@pvlamkhtn.github.io/schemas
gsettings --schemadir $d set org.gnome.shell.extensions.window-padding padding-top 16
gsettings --schemadir $d set org.gnome.shell.extensions.window-padding enabled false   # off
```

Test (26.04, GNOME Shell 50.1, headless Shell with its own settings, 1280x720 virtual monitor): the extension loaded `State: ACTIVE`. A maximized window measured **1280x688** with the gap off and **1260x668** with it on, which is 10 px on every side. With `gschemas.compiled` removed the same setup gave `State: ERROR`. `verify.sh` checks the files, the compiled schema, the enabled entry, the 10 px values and, once the shell knows the extension, `State: ACTIVE`.

### Persistent brightness, mic mute and extension guard

Two user services (files in `ubuntu-fresh-install-files/user-services/`, installed by Phase 4):

- **`persist-av-state`** keeps screen brightness and microphone mute across logout, reboot and shutdown. Cause of the loss: at login gnome-shell fails to set the backlight (`NotYourDevice: Session is not in foreground, refusing` in the journal), and systemd-backlight and ALSA only save at a clean shutdown. The service restores both after login (retries up to 30 s until the session is foreground and PipeWire is up; brightness through logind `SetBrightness`, mute through `wpctl` and `pactl` on every non-monitor input), then saves every 2 s while the user is active. Idle dimming is never saved. State: `~/.local/state/persist-av/{brightness,mic-mute}`.
- **`extension-guard`** runs 20 s after login. It sets `disable-user-extensions` to `false`, and if Rounded Window Corners or Window Padding is not `ACTIVE` it tries `gnome-extensions enable` once, then sends a critical notification. The extensions' `metadata.json` lists only Shell 50, so after a Shell upgrade GNOME disables them and the guard tells you; install a newer release then.

- **`accent-border`** keeps the window border colour equal to the GNOME accent colour (`org.gnome.desktop.interface accent-color`, mapped to the libadwaita palette; unknown names fall back to blue). It writes `borderColor` into the Rounded Window Corners settings at login and again whenever the accent changes (`gsettings monitor`), so no re-login is needed. Tested: teal, then orange, then teal again.

Check, and debug:

```bash
systemctl --user is-active persist-av-state      # active
systemctl --user is-enabled extension-guard      # enabled
journalctl --user -u persist-av-state -b
```

Tested on 26.04: with the saved state set to brightness 70 and mic unmuted, starting the service restored both; the guard reported both extensions `ACTIVE`. A full reboot has not been run.

## Phase 5. Night light

```bash
gsettings set org.gnome.settings-daemon.plugins.color night-light-enabled true
gsettings set org.gnome.settings-daemon.plugins.color night-light-schedule-automatic true
gsettings set org.gnome.settings-daemon.plugins.color night-light-temperature "uint32 4000"
```

## Phase 6b. Battery charge limit (80% cap, like Omarchy)

Omarchy caps charging at 80% unless you toggle it. `phase_battery` in `install.sh` does the same on Ubuntu, with files from `ubuntu-fresh-install-files/battery/`:

| File | Installed to | Does |
|---|---|---|
| `battery-limit-apply` | `/usr/local/sbin/` | root helper: `on` (80%), `off` (100%), `once` (100% this time), `boot`, `check`, `status`. Writes `/sys/class/power_supply/BAT*/charge_control_end_threshold`. If UPower supports thresholds (GNOME 48+, so 26.04), it also calls UPower `EnableChargeThreshold`, so the Settings › Power "Preserve battery health" switch shows the same state. Saves the mode in `/var/lib/battery-limit/mode` |
| `battery-limit` | `/usr/local/bin/` | what you run: `battery-limit`, `battery-limit on`, `off`, `once`, `toggle`. Shows a desktop notification |
| `battery-limit.service` | `/etc/systemd/system/` | re-applies the saved mode at boot and after resume. Waits up to 30 s for the threshold file, which the kernel creates after the battery appears (the Omarchy udev-rule attempt failed for that reason) |
| `battery-limit-once.service` + `.timer` | `/etc/systemd/system/` | every 5 minutes: after `once`, when the battery reports `Full` or 100%, back to `on` (80%) |
| sudoers rule | `/etc/sudoers.d/battery-limit` | lets your user run only `battery-limit-apply on`, `off` and `once` without a password. Stays after `teardown.sh` |
| app entry | `~/.local/share/applications/battery-limit.desktop` | "Battery Charge Limit" in the app grid runs `battery-limit toggle` |

The default after install is `on` (80%). A mode you chose is kept when `install.sh` runs again. On a machine without a battery, or whose firmware has no `charge_control_end_threshold`, the service does nothing.

```bash
battery-limit            # mode, end threshold, UPower support
battery-limit off        # charge to 100%
battery-limit once       # 100% now, back to 80% when full
battery-limit on         # back to 80%
```

## Phase 6. Logins **(you)**

`login.sh` runs each login and skips any that is already done.

### 6.1 gcloud and Kubernetes

`gcloud auth login --no-launch-browser`, then contexts, renamed as on Omarchy:

| Project | Cluster | Context | Note |
|---|---|---|---|
| `staging-fireflies` | `staging` | `fireflies-ai-staging` | default |
| `fireflies-ai` | `production` | `fireflies-ai-production` | **`--dns-endpoint`**: the IP endpoint is blocked from this network |
| `k8s-monitor-lifecycle` | `monitoring` | `fireflies-ai-monitoring-lifecycle` | |
| `fireflies-ai-ci-cd` | `cicd` | `fireflies-ai-cicd` | |

`get-credentials` switches the current context. The script always ends with `kubectl config use-context fireflies-ai-staging`. The Starship prompt shows the context, in red for production.

### 6.2 WARP for Fireflies

```bash
sudo systemctl start warp-svc
warp-cli --accept-tos registration new firefliesai      # browser login
warp-cli connect && warp-cli status && warp-cli disconnect
sudo systemctl disable --now warp-svc
cloudflare-manager connect personal                     # resting state: Personal on
```

### 6.3 GitHub

`gh auth login --git-protocol ssh --web`, then `gh auth refresh -s read:packages` for npm and ghcr. If `~/.ssh/id_ed25519` does not exist, the script creates it and uploads it with `gh ssh-key add`. The key must be on the account that is a member of `firefliesai`.

ffstack and seed-ff are next. They come after this step because they need the SSH key. The steps are in Omarchy runbook 1.7: clone `ff-skills`, run `npm i -g .` in `ffstack/cli`, add the plugin marketplace, then `ffstack setup models --host claude-code --defaults` and `ffstack seed install`.

### 6.4 1Password CLI

`op account add`. Turn on CLI integration in the 1Password app (Settings, Developer) so `op` unlocks with the app.

### 6.5 AI CLIs

`login.sh --only ai` asks about each CLI that is installed. Answer `n` to skip one.

| CLI | Sign-in |
|---|---|
| Claude Code | `claude auth login` |
| Antigravity | `agy` (first run) |
| Grok Build | `grok login` |
| Codex | `codex login` |
| Copilot | `copilot` (`/login`) |
| opencode | `opencode auth login` |
| Gemini (opt-in) | `gemini` (first run) |

The desktop apps sign in on first start: 1Password, Claude, ChatGPT, Slack, Antigravity, OpenMausBot, Steam, WeChat and moomoo.

## Phase 7. Verification

`verify.sh` checks:
- apt packages, commands and AI CLIs, and that the Claude and ChatGPT repos are registered.
- versions.
- zsh is the login shell; Oh My Zsh, the Dracula theme, Starship with the Dracula palette, and the Nerd/CJK/emoji fonts are present; `zsh -ic` starts without errors and finds `claude kubectl node cargo go starship`.
- the Cloudflare helper is root-owned, and the services are in their resting state.
- the Kubernetes current context.
- the GNOME settings.

Checks that need systemd, a desktop session or a login print `skip` instead of failing. It ends with `passed: N  failed: N  skipped: N` and exits non-zero on any failure.

---

## Reference

### A. Not ported from Omarchy

- The Omarchy bar, its plugins (Markets, night light tuner, Cloudflare and power-menu widgets), and the Hyprland binds `SUPER + W` and 1Password tiling. GNOME has no equivalent.
- The Fireflies desktop app. It is not part of this setup.
- Homebrew. Nothing needs it on Ubuntu.
- fcitx5 (replaced by IBus) and pacman `rust` (replaced by rustup).

### B. Gotchas

- **Antigravity's apt repo is 1.x only.** Google's apt repo at `us-central1-apt.pkg.dev/projects/antigravity-auto-updater-dev` stops at the 1.x IDE (1.23.2, April 2026). Do not add it. Antigravity 2.x ships only as a .deb, which the extras repo tracks.
- **`cmd | grep -q` fails under `set -o pipefail`.** `grep -q` exits at the first match; the writer then dies of SIGPIPE and the pipeline returns 141, so a match looks like a failure. The scripts use `qgrep` (`grep … >/dev/null`, reads all input) or capture the output first.
- **Do not edit `install.sh` while it runs.** Bash reads a script as it executes it, so an edit in the middle corrupts the run.
- **Electron apps and AppArmor.** On Ubuntu 24.04+, Claude desktop and Antigravity each install their own AppArmor profile, so Electron's sandbox works under the user-namespace restriction. No `--no-sandbox` is needed.
- **Never pipe a vendor installer into a shell whose rc file is not yet set up**, unless `~/.local/bin` is already on `PATH`. If it is not, Grok, Codex, Copilot and opencode each append their own `PATH` line to `~/.bashrc` or `~/.profile`. `lib.sh` puts `~/.local/bin` on `PATH` first.
- **Never run phase 3 in a test container or VM you throw away.** `wgcf register` creates a real Cloudflare account each time.
- **Group changes (`docker`, `kvm`) and the zsh login shell need a new login.** Docker is the exception during setup: the socket ACL lets this session use it at once.
- **`fd` is `fdfind`** on Ubuntu (aliased in phase 2).
- **The production cluster needs `--dns-endpoint`** (6.1).
- **MongoDB repo pinned to 8.0** until 8.2 has a `resolute` suite.
- **moomoo's installer opens a firewall port.** Its postinst runs `ufw allow 8080/tcp` (and `firewall-cmd --add-port=8080/tcp` where firewalld exists) without asking. `install.sh` deletes that ufw rule right after the apt transaction. A later `apt upgrade` of moomoo runs the postinst again, so check `sudo ufw status` after moomoo updates. If you install moomoo by hand, run `sudo ufw delete allow 8080/tcp`. The same postinst needs `update-desktop-database` (`desktop-file-utils`, installed in phase 0).
- **The Antigravity CLI writes to `~/.bashrc`.** `agy install` appends `# Added by Antigravity CLI installer` plus a `PATH` line even when `~/.local/bin` is already on `PATH`. The script removes those two lines.
- **The Claude desktop repo has no `InRelease` file.** If `apt update` shows a warning about it, check `Release.gpg` first.

### C. Files

- `ubuntu-fresh-install-files/`: `lib.sh`, `bootstrap.sh`, `install.sh`, `login.sh`, `verify.sh`, `teardown.sh`, `run-all.sh`, `ubuntu-extras-update`, `starship.toml`, `btop.conf`, and `test/container-test.sh`.
- Installed on the machine: `/usr/local/sbin/ubuntu-extras-update`, `/etc/ubuntu-extras.conf`, `/etc/apt/apt.conf.d/99ubuntu-extras`, `/etc/apt/sources.list.d/ubuntu-extras.sources`, `/var/lib/ubuntu-extras/{repo,state}`.
- `omarchy-cloudflare-manager-files/`: the Cloudflare controller, GUI and helper, shared with Omarchy and CachyOS.

### D. Updating later

```bash
sudo apt update && sudo apt full-upgrade          # everything: vendor repos, extras repo, and (hook) your toolchains
ubuntu-extras-update status                       # local packages: repo version vs installed
sudo ubuntu-extras-update repo --force            # check upstream now, ignoring the 1-hour limit
```

See [Updates](#updates-apt-update--apt-upgrade-covers-everything) for what each part covers. Re-running `install.sh` is still safe; it is no longer needed for updates.

### E. Test log

Podman containers (`test/container-test.sh`), docker.io/library/ubuntu:24.04 and :26.04, 13 Dec 2026. A container has no systemd and no desktop, so WARP, Superwhisper, the Docker daemon and GNOME settings are skipped (Superwhisper's installer is checked with `--dry-run`). Loops 6 to 10 were added by the user for Docker, k3d, the default browser, btop, Simplified Pinyin, the battery charge limit and Slack. **From 14 Dec 2026, tests run on 26.04 only** (the release in use); `test/container-test.sh` defaults to it. 24.04 stays supported by the scripts but is no longer tested.

| Loop | 24.04 | 26.04 | Fixed after the loop |
|---|---|---|---|
| 1 | run aborted | run aborted | `USER` unset under `podman exec`; 26.04 MongoDB suite has no mongosh (noble fallback); moomoo postinst needs `~/.local/share/applications` and `desktop-file-utils` |
| 2 | every apt package "missing" | same | `apt-cache policy \| grep -q` returns 141 under pipefail (SIGPIPE): output captured first |
| 3 | 76 passed, 7 failed | 76 passed, 7 failed | `fc-list \| grep -q`, same SIGPIPE bug, skipped fonts and zsh: `qgrep` everywhere |
| 4 | 113 passed, 1 failed, 5 skipped; run 1 610 s, run 2 16 s; `apt update` hook OK, 0 upgradable | 113 passed, 1 failed, 5 skipped; run 1 474 s, run 2 16 s; same | first loop with the extras repo, Claude Code from apt, Superwhisper. Failure: Oh My Zsh `fzf` plugin sources `/usr/share/doc/fzf/examples/key-bindings.zsh`, which minimal images exclude. Replaced by guarded loading in the zshrc block |
| 5 | 114 passed, 0 failed, 5 skipped; run 1 481 s, run 2 15 s; hook OK, 0 upgradable; `~/.bashrc` unchanged | 114 passed, 0 failed, 5 skipped; run 1 457 s, run 2 19 s; same | nothing. Then added: Docker without sudo during setup, k3d |
| 6 | 120 passed, 0 failed, 6 skipped; run 1 477 s, run 2 16 s; hook OK, 0 upgradable | 120 passed, 0 failed, 6 skipped; run 1 1272 s (slow mirror), run 2 20 s; same | first attempt: the ChatGPT .deb download failed once on 24.04 (run 2 passed); `fetch` now uses `curl --retry-all-errors`. Then added: Chrome as default browser, btop Activity Monitor |
| 7 | 128 passed, 0 failed, 6 skipped; run 1 604 s, run 2 18 s; hook OK, 0 upgradable; `~/.bashrc` unchanged | 128 passed, 0 failed, 6 skipped; run 1 723 s, run 2 18 s; same | nothing |
| 8 | 131 passed, 0 failed, 6 skipped; run 1 485 s, run 2 22 s; hook OK, 0 upgradable; `~/.bashrc` unchanged | 131 passed, 0 failed, 6 skipped; run 1 597 s, run 2 17 s; same | nothing (Simplified Pinyin set without a desktop session). Then added: battery charge limit |
| 9 | 136 passed, 0 failed, 7 skipped; run 1 559 s, run 2 16 s; hook OK, 0 upgradable; `~/.bashrc` unchanged | 136 passed, 0 failed, 7 skipped; run 1 976 s, run 2 18 s; same | nothing. Battery logic tested against a fake sysfs; the services need systemd and a real battery |
| 10 | 140 passed, 0 failed, 7 skipped; run 1 716 s, run 2 20 s; hook OK, 0 upgradable; `~/.bashrc` unchanged | 140 passed, 0 failed, 7 skipped; run 1 503 s, run 2 23 s; same | nothing. Added Slack (apt repo; cron repo writer disabled) |

