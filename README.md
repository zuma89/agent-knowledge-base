# agent-knowledge-base
Personal Markdown guides and reference notes for agents, including app-building instructions and operational runbooks.

## Index
- `omarchy-cloudflare-manager.md`: Omarchy Cloudflare connection manager (controller, helper, GTK window, bar dropdown, power button). Rebuild guide; source copies are in `omarchy-cloudflare-manager-files/`.
- `omarchy-fresh-install-runbook.md`: fresh Omarchy machine setup runbook. Installs, removals, configs and fixes from 29 Nov 2026, in run order. Uses `omarchy-fresh-install-files/` for personal config and plugin copies.
- `cachyos-fresh-install-runbook.md`: fresh CachyOS machine setup runbook. Port of the Omarchy runbook (same phases, KDE Plasma instead of Hyprland). Reuses the Cloudflare manager files from `omarchy-cloudflare-manager-files/`. Runnable scripts in `cachyos-fresh-install-files/` (`run-all.sh`), also drivable by Claude Code. Not yet run on a CachyOS machine.
- `ubuntu-fresh-install-runbook.md`: fresh Ubuntu 24.04/26.04 machine setup runbook. Port of the Omarchy runbook for GNOME, plus the AI apps and CLIs (Claude desktop and Code, ChatGPT, Antigravity and `agy`, Grok Build, Codex, Copilot, opencode, OpenMausBot), zsh with Oh My Zsh, Dracula and Starship, Superwhisper, Docker (no sudo) with k3d, btop, Slack, Simplified Chinese Pinyin, and an 80% battery charge cap. `sudo apt update && sudo apt upgrade` updates every app. Runnable scripts in `ubuntu-fresh-install-files/` (`run-all.sh`), with a Podman container test loop.
