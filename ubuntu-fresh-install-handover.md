# Handover: Ubuntu Fresh-Install Scripts

**Written:** 13 December 2026, after test loop 7 (the user allowed loop 6 for Docker and k3d, and loop 7 for the Chrome default and btop).
**For:** a future session that continues this work.
**Main doc:** `ubuntu-fresh-install-runbook.md`. Scripts: `ubuntu-fresh-install-files/`.

## 1. The ask

Port the Omarchy runbook to a fresh Ubuntu machine as a runbook plus scripts that are as fast as possible. Add the AI apps and their CLIs. Test each phase in loops. Then commit and merge into main.

Requests added during the session, all done:

| Request | Where it is done |
|---|---|
| No Fireflies desktop app | Not installed anywhere; noted in runbook Reference A |
| zsh as the default shell, Oh My Zsh, Dracula, Starship, fonts | Phase 2 (`phase_shell`), fonts first in phase 1g |
| Brave and Chrome | Brave from its apt repo; Chrome as a .deb (its own repo is added by the package) |
| Node and npm only through nvm | `job_node` in phase 1d |
| Go | `go-official` package from the extras repo (go.dev tarball, `/usr/lib/go-official`, `/usr/bin/go`) |
| Nerd Fonts before zsh setup | `phase_shell` calls the fonts step first |
| Every app updates with `sudo apt update && sudo apt upgrade` | Vendor apt repos, the local extras repo, and an apt hook for per-user toolchains (runbook section "Updates") |
| Superwhisper, started at login | Phase 1e, official per-user installer, systemd user service `superwhisper.service` |
| Docker usable without sudo during the setup; k3d after Docker | `docker_nonroot` in phase 1b (group, `systemctl enable --now`, socket ACL, `docker info` check); `k3d-bin` from the extras repo |
| Chrome as the default browser | `chrome_default` right after Chrome installs (phase 1c): `x-www-browser` and `gnome-www-browser` alternatives plus `xdg-mime`; phase 4 adds `xdg-settings` |
| Activity monitor like Omarchy's | btop: apt package, `btop.conf` (Omarchy settings, Dracula), "Activity Monitor" launcher entry, `Super+Shift+T` |
| At most 5 test loops, compaction before loop 5, then this handover | Done; loop 6 added by the user for Docker and k3d, loop 7 for Chrome default and btop |

## 2. What is done

### Install flow

`run-all.sh` runs `bootstrap.sh`, `install.sh`, `login.sh`, `verify.sh` and `teardown.sh`. The password is asked once. A temporary `NOPASSWD` sudo rule is always removed at the end.

`install.sh` phases, in order: `base repos apt debs superwhisper user input fonts shell cloudflare desktop nightlight`.

- One `apt update` and one apt transaction for all repo packages.
- Vendor repos as deb822 `.sources` files with their own keyrings. Codename falls back to `noble` when a vendor has no suite for the release.
- Vendor repos: Claude Code, 1Password, Google Cloud SDK, GitHub CLI, Brave, OpenTofu, HashiCorp, Cloudflare WARP, MongoDB 8.0, Docker.
- Only three plain .deb downloads: Chrome, Claude desktop (newest .deb named in its apt repo's `Packages` index) and ChatGPT. Each package adds its own apt source for later updates.
- Per-user toolchains run in parallel background jobs: Python (uv), Rust (rustup), Node (nvm), `agy`, Grok, Codex, Copilot, opencode.
- No job edits `~/.bashrc` or `~/.zshrc`. The test diffs `~/.bashrc` before and after.

### Updates through apt

- `ubuntu-extras-update` (installed to `/usr/local/sbin`) builds a local apt repo at `/var/lib/ubuntu-extras/repo` for apps without a vendor repo. Items: Antigravity, MongoDB Compass, Elasticvue, OpenMausBot, moomoo, WeChat, Go, terragrunt, wgcf, caligula, Starship, Nerd Fonts, k3d. Cursor is opt-in.
- `APT::Update::Pre-Invoke` refreshes that repo (at most once per hour). `APT::Update::Post-Invoke-Success` updates the user toolchains as `SUDO_USER`, plus `superwhisper update apply` when a user session bus exists.
- Claude Code comes from Anthropic's apt repo, not the native installer.

### Superwhisper

- Phase 1e runs `curl -fsSL https://tux.superwhisper.com/install.sh | sh` as the user, never as root. The installer checks the SHA-256 and, because `minisign` is installed, the signature.
- It installs `~/.local/bin/superwhisper`, `superwhisper.service` (WantedBy `graphical-session.target`, so it starts at every login) and a 6-hour update timer.
- Without a systemd user session (containers, SSH) the phase prints a "needs" line and skips.

### Tests

Seven loops in Podman containers on Ubuntu 24.04 and 26.04 (results in runbook Reference E). Each loop: bootstrap, install twice, `apt update` through the hooks, `apt-get -s upgrade`, Superwhisper `--dry-run`, then `verify.sh`.

| Loop | 24.04 | 26.04 |
|---|---|---|
| 5 | 114 passed, 0 failed, 5 skipped | same |
| 6 | 120 passed, 0 failed, 6 skipped | same |
| 7 (final) | 128 passed, 0 failed, 6 skipped; run 1 604 s, re-run 18 s | 128 passed, 0 failed, 6 skipped; run 1 723 s, re-run 18 s |

In loop 7, on both releases: the `apt update` hooks ran, nothing was left to upgrade, the Superwhisper dry run passed and `~/.bashrc` was unchanged. The 6 skips: systemd services, the Docker daemon, Superwhisper, WARP (no systemd); kube contexts (needs `login.sh`); GNOME settings (no desktop).

## 3. What is not done

1. **Run on real hardware.** Not done yet. A container has no systemd, no desktop and no tunnel, so these were never run end to end:
   - Phase 1e Superwhisper real install and autostart at login.
   - Docker daemon start and `docker info` without sudo (no dockerd in a container), and `k3d cluster create`.
   - Phase 3 Cloudflare WARP (Personal via wgcf, Fireflies via the WARP client).
   - Phases 4 and 5 GNOME settings, keybindings (including `Super+Shift+T` for btop), night light.
   - `login.sh` (browser logins).
   Run `./run-all.sh` on a fresh Ubuntu 24.04 or 26.04 desktop, then `./verify.sh`. Expect 0 failed and no skips.
2. **Confirm with the user:**
   - The full app list (sent in chat; not confirmed).
   - The Fireflies scope. Only the Fireflies desktop app was removed. The Fireflies WARP team login and the Fireflies GKE clusters in `login.sh` stay, because they are work access, not the app.
3. **fzf key bindings on 24.04.** fzf 0.44 has no `fzf --zsh`, so the zshrc block falls back to `/usr/share/doc/fzf/examples/*.zsh`. Desktop installs have those files; minimal images do not. No error either way, only no Ctrl-R widget.
4. **moomoo upgrades reopen port 8080.** Its postinst runs `ufw allow 8080/tcp` on every upgrade. `install.sh` removes the rule once; later upgrades through apt do not. Option: an apt `DPkg::Post-Invoke` hook that deletes the rule.
5. **MongoDB repo pinned to 8.0** until 8.2 has a `resolute` suite.

## 4. How to continue

```bash
cd ~/Documents/Github/agent-knowledge-base/ubuntu-fresh-install-files
test/container-test.sh docker.io/library/ubuntu:24.04     # logs in .test-logs/ (gitignored)
test/container-test.sh docker.io/library/ubuntu:26.04
```

Rules learned the hard way (also in runbook Reference B):

- Never use `cmd | grep -q` under `set -o pipefail`. Use `qgrep` from `lib.sh`.
- Never edit `install.sh` while it runs.
- Never run phase 3 in a throwaway container or VM: `wgcf register` creates a real Cloudflare account.
- Never run the Superwhisper installer as root.
- Never commit wgcf keys, kube config or SSH keys.
