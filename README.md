# ZClient-System (Godot 4)

Survival-horror multiplayer client for **ZServer-Engine** (`khaledabbassi92/ZServer-Engine`).

## Open in Godot 4

1. Start the Rust server (`cargo run -p zs-server`, default `http://127.0.0.1:8090` / `ws://127.0.0.1:8090/ws`).
2. Open **Godot 4**, click **Import**, and select `project.godot` in this folder.
3. Press **Play (F5)**.

## UI & Horror Refactor Summary

- **Main Menu (`scripts/ui/main_menu.gd`)**: Simplified to a single global `ZSERVER` instance (Online / Offline status, player count, measured HTTP ping, Connect / Reconnect, readable errors), auth/register flow, categorized Settings (`Audio`, `Display`, `Controls`, `Gameplay`), and Controls reference. Existing `servers_listed` signal handling stays intact for future multi-server expansion.
- **Minimal Horror HUD & Pause (`scripts/ui/game_hud.gd`)**: Retains health numeral + hairline bar, active weapon (`1–5`, no fabricated ammo since protocol v1 omits ammo), hairline crosshair with hit/headshot ticks, wave + player count, reactive damage/proximity vignette, atmospheric Hive Mind flicker banner, and downed indication. Technical diagnostics (server ID, tick rate, latency, entity counts) moved to **Pause → Settings → Gameplay**. Pause menu simplified to `Resume`, `Settings`, `Controls`, `Disconnect`.
- **Horror Radio Chat (`scripts/ui/command_chat.gd`)**: Unframed fading comms log positioned above the HP readout, with `COMMS` header and `All` / `Radio` / `Hive` / `Cmd` filters plus unread counts, timestamps, `RADIO ›` / `CMD ›` prompt cue, repeated `Tab` autocomplete cycling, 30-entry `Up`/`Down` history, `PgUp`/`PgDn` scrolling, safe BBCode escaping, and subtle crimson interference jitter on Hive Mind alerts and errors.
- **Shaders (`shaders/damage_vignette.gdshader`, `shaders/horror_crt.gdshader`)**: Preserves existing uniforms and adds subtle contextual `interference` distortion for Hive Mind events and damage spikes.

All autoloads (`AppConfig`, `GameEventBus`, `ZServerClient`, `HorrorAudio`, `WorldSyncManager`), networking protocol v1, entity scripts, and the Rust server remain unmodified.

## Controls

| Action | Key |
| :--- | :--- |
| Move / Strafe | `W A S D` / Arrows |
| Sprint / Jump | `Shift` / `Space` |
| Fire / Melee | Left Mouse |
| Switch Weapons | `1` M9 · `2` MK18 · `3` M24 · `4` M320 · `5` K-Bar |
| Radio Chat | `T` |
| Command Prompt | `/` |
| Autocomplete Cycle | `Tab` |
| Chat / Command History | `Up` / `Down` |
| Scroll Comms | `PgUp` / `PgDn` |
| Pause Menu | `Esc` |
