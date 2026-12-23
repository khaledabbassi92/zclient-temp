# ZClient-System (Godot 4)

Survival-horror multiplayer client for **ZServer-Engine** (`khaledabbassi92/ZServer-Engine`).

## Open in Godot 4

1. Start the Rust server (`cargo run -p zs-server`, default `http://127.0.0.1:8090` / `ws://127.0.0.1:8090/ws`).
2. Open **Godot 4**, click **Import**, and select `project.godot` in this folder.
3. Press **Play (F5)**.

## Red & Black Rebuild Summary

- **Mouse-Lock Fixes (`scripts/entities/local_player.gd`, `scripts/entities/zombie_entity.gd`, `scripts/world/quarantine_arena.gd`)**: Disabled viewport `physics_object_picking`, set `input_ray_pickable = false` and `monitoring = false` on zombie hitbox `Area3D`s, moved mouse look and weapon switching (`1–5`) directly into `_input()`, deferred mouse capture on scene load and window focus-in, added `F2` mouse lock toggle and click-to-recapture, allowed looking around while downed, cached zombie HP text updates, and disabled directional shadows for smoother GL Compatibility frame pacing.
- **Main Menu (`scripts/ui/main_menu.gd`)**: Red-and-black sidebar layout built around the single global `ZSERVER` instance (Online / Offline status, player count, measured HTTP ping, Connect / Reconnect, readable errors), auth/register flow, categorized Settings (`Audio`, `Display`, `Controls`, `Gameplay`), and Controls reference. Existing `servers_listed` signal handling stays intact for future multi-server expansion.
- **Minimal Horror HUD & Pause (`scripts/ui/game_hud.gd`)**: Red-and-black explicit-offset HUD keeping health numeral + crimson bar, active weapon (`1–5`, no fabricated ammo since protocol v1 omits ammo), hairline crosshair with hit/headshot ticks, wave + player count, reactive damage/proximity vignette, atmospheric Hive Mind flicker banner, and downed indication. All HUD nodes enforce `MOUSE_FILTER_IGNORE` so they never block mouse look. Technical diagnostics (server ID, tick rate, latency, entity counts) live in **Pause → Settings → Gameplay**. Pause menu is strictly `Resume`, `Settings`, `Controls`, `Disconnect`.
- **Always-Visible Horror Chat (`scripts/ui/command_chat.gd`)**: Red-and-black translucent comms panel anchored explicitly above the bottom-left HP readout (`COMMS · ZSERVER` header + `[T] Transmit [/] Command` hint always visible, `MOUSE_FILTER_IGNORE` while closed). Preserves `All` / `Radio` / `Hive` / `Cmd` filters with unread counts, timestamps, `RADIO ›` / `CMD ›` prompt cue, repeated `Tab` autocomplete cycling, 30-entry `Up`/`Down` history, `PgUp`/`PgDn` scrolling, safe BBCode escaping, and crimson interference pulse on Hive Mind alerts and errors.
- **Shaders (`shaders/damage_vignette.gdshader`, `shaders/horror_crt.gdshader`)**: Lightweight branchless red-tinted shaders preserving existing uniforms and adding subtle contextual `interference` distortion for Hive Mind events and damage spikes.

All autoloads (`AppConfig`, `GameEventBus`, `ZServerClient`, `HorrorAudio`, `WorldSyncManager`), networking protocol v1, and the Rust server remain unmodified.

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
| Mouse Lock Toggle | `F2` |
| Pause Menu | `Esc` |
