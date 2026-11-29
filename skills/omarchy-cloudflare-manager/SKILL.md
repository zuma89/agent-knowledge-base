---
name: omarchy-cloudflare-manager
description: Rebuild, debug or change the Omarchy Cloudflare connection manager (cloudflare-manager controller, GTK window, Quickshell bar dropdown, power-menu widget) that switches between Personal WARP (wgcf/WireGuard) and Fireflies WARP (warp-cli). Use for Cloudflare/WARP tunnel switching on the Omarchy machine.
---

# Omarchy Cloudflare Manager

Read the full guide first: `${CLAUDE_PLUGIN_ROOT}/omarchy-cloudflare-manager.md`.

Source copies (no secrets) for rebuilding live in `${CLAUDE_PLUGIN_ROOT}/omarchy-cloudflare-manager-files/`. Copy from there instead of retyping.

Rules:
- Personal and Fireflies tunnels are mutually exclusive. Keep that invariant.
- `warp-svc` is not enabled at boot. Manager starts it on demand.
- Never add secrets (wgcf account, WARP credentials) to this repo.
- Older Pop!_OS notes are superseded by this guide.
