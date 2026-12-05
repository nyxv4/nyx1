# NIGHTMARK — Development Status

## Completed (v0.1 foundation)
- [x] Project scaffold (Rojo `default.project.json`)
- [x] Shared configs: GameConfig, WeaponConfig (8 weapons), BountyConfig, MapConfig
- [x] Remotes registry + Utils
- [x] DataService — DataStore profiles (chips, xp, owned/equipped weapons, stats) w/ retry + autosave
- [x] EconomyService — server-authoritative Chips, weapon purchase/equip
- [x] WeaponService — server-auth ammo, fire-rate validation, hitscan w/ spread, falloff, headshots, tracers/impacts/muzzle remotes
- [x] MatchService — Lobby→Countdown→Live→Ended loop, FFA/3v3/4v4 modes, team assign, farthest-spawn selection, bounty/marked scoring, killfeed, rewards+XP, mark rotation
- [x] NeonCrossing map builder (procedural neon arena + spawn pads)
- [x] FPSController — scriptable camera, ADS FOV, sprint/crouch/slide, recoil recovery
- [x] WeaponController — procedural viewmodel per weapon, fire/reload/switch, tracers, muzzle flash, mobile hooks
- [x] EffectsController — remote tracers/impacts/muzzle flashes
- [x] HUDController — crosshair, health, ammo, chips, bounty/marked, killfeed, hitmarker, damage direction, notifications, match-end panel, touch controls
- [x] All files pass `luau-compile` syntax check

## Known gaps / next up
- [ ] Armory UI (weapon shop/buy/equip) — data layer ready (EconomyService), UI not built
- [ ] Lobby/mode-vote UI, party system
- [ ] Battle pass system (XP tracked, no UI/season yet)
- [ ] Monetization (MarketplaceService products/gamepasses) — not started
- [ ] Second map
- [ ] Sound design (no audio assets yet — placeholder silence)
- [ ] Kill effects, charms, camos (cosmetic pipeline)
- [ ] Ranked mode (Season 2)
- [ ] Anti-cheat hardening: speed checks, aim sanity, remote throttling
- [ ] Roblox Studio playtest — REQUIRED before claiming gameplay works

## Architecture
```
src/shared   → ReplicatedStorage.Nightmark  (Config, Modules)
src/server   → ServerScriptService.NightmarkServer (init + Services + Maps)
src/client   → StarterPlayerScripts.NightmarkClient (init + Controllers)
```
Sync with Rojo (`rojo serve`) then open in Studio.

## Tuning entry points
- Weapons: `src/shared/Config/WeaponConfig.lua`
- Bounty/mark: `src/shared/Config/BountyConfig.lua`
- Match/movement/economy: `src/shared/Config/GameConfig.lua`
- Map/spawns: `src/server/Maps/NeonCrossingBuilder.lua`
