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
- **Always-Visible Horror Chat (`scripts/ui/command_chat.gd`)**: Red-and-black translucent comms panel anchored explicitly above the bottom-left HP readout (`COMMS · ZSERVER` header + `[Enter] Transmit [/] Command` hint always visible, `MOUSE_FILTER_IGNORE` while closed). Preserves `All` / `Radio` / `Hive` / `Cmd` filters with unread counts, timestamps, `RADIO ›` / `CMD ›` prompt cue, repeated `Tab` autocomplete cycling, 30-entry `Up`/`Down` history, `PgUp`/`PgDn` scrolling, safe BBCode escaping, and crimson interference pulse on Hive Mind alerts and errors.
- **Shaders (`shaders/damage_vignette.gdshader`, `shaders/horror_crt.gdshader`)**: Lightweight branchless red-tinted shaders preserving existing uniforms and adding subtle contextual `interference` distortion for Hive Mind events and damage spikes.

- **ZServer-Engine Sector Sync (`scripts/autoload/zserver_client.gd`, `scripts/data/zserver_catalog.gd`, `scripts/autoload/world_sync_manager.gd`)**: Caught up to `khaledabbassi92/ZServer-Engine` commit `9a15916` with `claim_crate`, `wallet_update`, `loot_drop`, `death_summary`, `crate_claimed`, live `/api/v1/catalog` hydration, authenticated `/api/v1/me/{wallet,items,trades}` and `/api/v1/market` calls, `active_wave`/`safe_zone`/event/mutation tracking, `move_speed_multiplier`, initial equipped weapon sync, and `±30.0` arena bounds.
- **Sector Terminal (`scripts/ui/sector_terminal.gd`)**: Red-and-black overlay (`B`) covering `LOADOUT`, `STORE`, `MARKET`, `TRADES`, and `SECTORS & PROFILE` wired to real server REST data and slash commands (`/equip`, `/use`, `/extract`, `/stash upgrade`, `/shop`, `/bank`, `/market`, `/trade`, and sector transfers). Keeps `MOUSE_FILTER_IGNORE` while closed.
- **Supply Crates (`scripts/entities/supply_crate.gd`)**: Lightweight 3D crate beacons synced from `WorldSnapshot.supply_crates` with proximity `[E]` claim prompt (server-validated `<= 12m`).

All autoloads preserve backwards-compatible signal signatures and remain pure Godot 4.

## Controls

| Action | Key |
| :--- | :--- |
| Move / Strafe | `W A S D` / Arrows |
| Sprint / Jump | `Shift` / `Space` |
| Fire / Melee | Left Mouse |
| Switch Weapons | `1` M9 · `2` MK18 · `3` M24 · `4` M320 · `5` K-Bar |
| Claim Supply Crate | `E` |
| Sector Terminal | `B` |
| Radio Chat | `Enter` |
| Command Prompt | `/` |
| Autocomplete Cycle | `Tab` |
| Chat / Command History | `Up` / `Down` |
| Scroll Comms | `PgUp` / `PgDn` |
| Mouse Lock Toggle | `F2` |
| Pause Menu | `Esc` |
