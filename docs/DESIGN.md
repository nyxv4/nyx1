# [GAME NAME TBD] — FPS Design Document

Status: APPROVED — NIGHTMARK selected. v0.1 foundation implemented (see STATUS.md).

---

## Phase 1 — Research Findings

### What makes successful Roblox FPS games work

**RIVALS (Nosniy Games, 2024)**
- 13B+ visits, ~287K avg CCU, 94% approval. Round-based tactical duels (1v1–5v5),
  first-to-5. 52 weapons, 21 modes, 30 maps, 19 major updates in 21 months.
- Why it works: deliberately slower pacing than typical Roblox shooters —
  emphasizes aim fundamentals, positioning, map knowledge, slide/dash timing.
  Skill over reflexes. Ranked ladder (Bronze → Archnemesis) with hidden MMR,
  map bans, capped loadout swaps. Input-based matchmaking (mobile vs PC).
- Lesson: **sustainable engagement comes from depth + competitive infrastructure +
  fast content cadence (~1 major update / 5 weeks)**, not from novelty alone.

**Arsenal (ROLVe, 2021)**
- 6.3B+ visits, 88% approval. Weapon-per-kill progression ends with a golden knife.
- Why it works: instant comprehension, zero loadout decisions, pure adaptive
  reflex gameplay. Matches in 5–10 min. Weapon chaos creates clips/social shareability.
- Lesson: **the core loop must be understandable in seconds**. Social virality
  through clips matters on Roblox.

**Phantom Forces / Frontlines (standalone-inspired)**
- Character class + economy depth, slower loop, higher skill ceiling.

### Market context (Q3–Q4 2025 reports)
- FPS is a stable genre (~1.2M avg CCU) but the *saturated* end is mid-tier
  clones. Successful new titles carve niches: tactical, battle-royale variant,
  extraction, arena.
- Roblox announced **server authority + custom matchmaking** rollout — relevant
  for anti-cheat in competitive shooters.
- Rising floor of quality: players now expect smooth gunplay, working hitreg,
  VFX comparable to standalone games. Placeholder-feeling games die fast.

### Synthesized design principles
1. Gunplay feel is the product. Everything else supports it.
2. One mechanic learned in 5 seconds beats ten shallow systems.
3. Session length 5–15 min, low time-to-action, minimal dead time.
4. Skill expression (movement tech, timing, positioning) drives retention.
5. Cosmetics must be desirable *and* not affect fairness.
6. Ranked/leaderboards convert engagement into long-term investment.
7. Fast content cadence + live-ops events keep players returning.

---

## Phase 2 — Concept Evaluation

### Concept A — "SCRAPLINE" (extraction-lite arena shooter)
- Small teams deploy into a contested zone, loot weapons/attachments, extract
  or fight. Original hook: *gear you bring persists across matches until extracted*.
- Strengths: novel retention loop (meta-progression of kit), strong Twitch-clip
  potential, social (squad extraction).
- Weaknesses: extraction loops need long sessions (15–25 min) — bad for Roblox's
  young/impulse audience; inventory/banking systems are complex to build and
  secure server-side; harder to balance than arena modes. High technical risk.

### Concept B — "HOLLOWPOINT" (movement-tech duel FPS)
- Fast arena duels (1v1/2v2/3v3), sword-and-gun hybrid where melee disarms
  shielded enemies, plus one signature mechanic: **phase-dash** (short blink
  with cooldown, skill-based i-frames).
- Strengths: tight, learnable, clip-friendly, clear identity.
- Weaknesses: competes head-on with RIVALS' exact territory (arena duels) —
  differentiation would be hard to defend.

### Concept C — "VEILPROTOCOL" (objective-control FPS with a deployable)
- 4v4 territory control across asymmetric sci-fi maps. Unique hook:
  **"Echoes"** — downed players leave behind a short-lived holographic "echo"
  of themselves that teammates can interact with / enemies can bait.
- Weaknesses: novelty of echo mechanic unclear, may feel gimmicky; objective
  modes demand more players/matchmaking depth.

### Concept D — "NIGHTMARK" (RECOMMENDED — neon-noir bounty arena FPS)
- 3v3/4v4 bounty-hunt matches in a rain-slick neon city. Each player has a
  **Bounty** that grows when they get kills; killing the marked "Marked" player
  (rotating highest-bounty target) pays out. First to a bounty score wins.
- Unique hook: **Bounty economy + "Marked" target system** — kills aren't just
  score, they print money/value, creating comeback mechanics and constant
  target prioritization. Simple to understand in one sentence:
  *"Hunt the Marked. Grow your bounty. Don't get hunted."*
- Why it wins:
  - Original mechanic nobody on Roblox has (bounty-hunting loop).
  - Self-balancing: trailing teams get cheaper/easier payouts → comeback
    potential, less stomping, longer engagement.
  - Creates natural drama/clips (a 5-kill player becomes everyone's target).
  - Deep skill ceiling: positioning, target selection, escape play.
  - Technically tractable: server-authoritative bounty values, simple scoring,
    works with standard hitreg/raycast framework.
  - Cosmetic-friendly: neon-noir identity gives strong color palette
    (deep indigo/black + cyan/magenta accents) that reads instantly.

---

## Selected Concept: NIGHTMARK

**Pitch**: A neon-noir bounty-hunting FPS. Squads of 3 hunt each other through
dark rain-slick streets and neon arcades. Every kill grows your Bounty — but
the player with the highest bounty becomes *the Marked*, visible to everyone
with a pulsing outline and worth triple. Rotating marks mean the scoreboard is
a living leaderboard inside the match.

### Core design pillars
- Gunplay first: hitreg, recoil, ADS, movement tuned to feel like a premium
  competitive shooter (RIVALS-tier feel, own identity).
- Bounty creates drama: scoring = value, not just kills.
- Fast sessions: 5–8 min matches, 3v3/4v4, first to bounty threshold.
- Original identity: "marked" visual language, neon-noir palette, distinct
  weapons with silhouettes that match the world.

### Modes (launch set — small and polished)
1. **Bounty (core)** — 3v3/4v4, first squad to reach bounty cap.
2. **Free-for-All Bounty** — every player hunts every player; solo queue viable.
3. *(Later seasons)* Ranked Bounty with MMR.

### Economy
- Currency: **"Chips"** (fits neon-noir + casino-adjacent bounty theme).
- Earned via match performance, bounties claimed, daily/weekly challenges,
  battle pass XP. Spent on weapons, skins, charms, kill effects.

### Monetization
- Premium battle pass (cosmetics only), skin bundles, charms, kill-effect VFX.
- Robux never buys combat power.

### Art direction
- Palette: near-black blue (`#0A0E1A`), electric cyan (`#22D3EE`), hazard
  magenta (`#FF2E88`), warm sodium amber (`#FFB347`) for signage contrast.
- Typography: condensed industrial sans for headers, mono for stats/bounties.
- UI: angular panels, thin cyan borders, scan-line/noise texture, minimal
  rounded corners — reads "tactical noir", not "generic Roblox neon".

### Unique mechanic detail — The Marked System
- Each player has `Bounty` (starts ~100, +25–50 per kill, caps at ~500).
- Highest-bounty player per match becomes **Marked**: glowing outline through
  walls (limited range), music sting, bounty multiplier ×3 for their killer.
- Mark rotates automatically when bounty changes or every ~45s of no kills.
- Killing the Marked banks the full bounty for your squad.
- Down-but-not-out consideration: keep it simple — instant respawn with 3s
  protection (arena rules), marked state persists.

### Technical direction (Stage 3 preview)
- Luau, server-authoritative: server owns bounty values, damage, currency, XP.
- Weapon defs in shared ModuleScript (data-driven).
- Client: camera controller, weapon viewmodel, effects.
- Match server: round/match state machine, scoring, respawns, spawns.
- DataStoreService with session locking + retry; ProfileService-style wrapper.
- RemoteEvents throttled + validated server-side.

---

## Open questions / risks
- Map count needed at launch: recommend 2 polished maps (day/night variants
  optional via lighting presets) over 4 mediocre ones.
- Ranked deferred to Season 2 to validate core loop first.
- Extraction concept parked — revisit if NIGHTMARK underperforms.
