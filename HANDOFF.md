# Project handoff

## Goal
- User-requested outcome: CosmiksQL, a WoW Forever leveling addon that works like RestedXP. It has one optimal route only, syncs with level and quest log, and has a draggable arrow. Current scope: Alliance 1-20.

## Status
- Updated at: 2026-11-21 (local)
- Last agent: Claude
- State: v0.2.0. Alliance 1-20 routes (Human, Dwarf/Gnome, Night Elf) are generated for Forever and Classic Era. Not yet run in a real game client.
- Project path: CosmiksQL/ (not a git repo)

## Changes
- `CosmiksQL_Forever.toc` (16001), `CosmiksQL_Vanilla.toc` (11509/11508) and `CosmiksQL.toc` (fallback). Forever loads `Routes/Forever/`, Classic loads `Routes/Classic/`.
- `Quests.lua`: modern `C_QuestLog` reader (Forever), with the legacy `GetQuestLogTitle` reader kept for Classic Era.
- `Engine.lua`: picks the nearest unfinished objective among consecutive "complete" steps, with stickiness.
- `Engine.lua`: auto-skips outleveled quests (`E:Outleveled`). A quest is skipped once you're `OUTLEVEL` (6) levels above it, unless it's in your log, already turned in, or unlocks a later route quest that's still needed.
  - The generator writes `ql` (quest level) and `unlocks` (prerequisite chains) into the route files for this.
  - `/cql autoskip` turns it on or off; the saved setting is `CosmiksQLDB.autoSkip`.
  - Auto-accept ignores outleveled quests.
- `Arrow.lua`: `pcall`/`issecretvalue` guards for Forever's restricted values, plus `A:Distance`.
- `dev/tools/`:
  - `convert-db.js`: Questie Lua data to JSON.
  - `db.js`
  - `zone-quests.js`: authoring helper.
  - `build-routes.js`: generator, validator and level simulator.
  - `package.ps1`: builds `dist/CosmiksQL.zip`.
- `dev/routes/*.js`: route source (quest order).
- `Routes/*/*.lua` are GENERATED; don't hand-edit them.

## 20-40 extension (2026-11-22)
- `dev/routes/alliance20to40.js` has three parts:
  - `east()`: Redridge leftovers, then Duskwood. Used by Human and Dwarf/Gnome.
  - `nightelf()`: Ashenvale.
  - `shared()`: Wetlands, Arathi/Hillsbrad/Alterac, STV, Dustwallow, Badlands, Swamp of Sorrows, STV again.
  - These are appended to each race path in `human.js`, `dwarfgnome.js` and `nightelf.js`. Night Elf's Darkshore section now also accepts *Tower of Althalaxx* (967) to start the Ashenvale chain.
- `db.js` now reads area-to-map IDs from QuestieDB's `areaIdToUiMapId.lua` (in `dev/.cache`). It keeps outdoor zone and city maps only (1411-1458), so dungeon spawns are excluded.
- `build-routes.js` changes:
  - It auto-inserts a "grind to X" step right before any pickup whose level requirement the simulation hasn't reached.
  - `INCIDENTAL_KILLS` is now 10, calibrated so the 1-20 Human route lands near 19 before its final grind.
  - The report prints quest, kill and grind XP.
- Simulated 1-40 totals: about 307k quest XP, 470k kill XP and 377k grind XP (Human). Night Elf grinds more (447k).
- Quests dropped for missing location data: Elemental Bracers/Mage Summoner, the Raene's Cleansing chain after 1024, the Jarl chain, and Stone Is Better than Cloth.

## 40-60 extension (2026-11-22)
- `dev/routes/alliance40to60.js` is shared by every race and appended after the 20-40 section:
  - Tanaris and Feralas
  - Hinterlands and Searing Gorge
  - Un'Goro, Felwood and Winterspring
  - Burning Steppes, Western Plaguelands and Eastern Plaguelands
- New DSL step `F(npcId, dest)` places a goto on a flight master. Alliance flight masters use NPC flag 8 in Questie's data; flag 8192 is the stable master. A few 20-40 travel steps now use it too.
- `build-routes.js` auto-fill (`fill: {}` on a segment) is on for every 20-60 zone. It adds the zone's remaining solo quests in waves. Set `CQH_DEBUG_FILL=1` to print why quests were rejected (mostly cross-zone prerequisites, level window, elites).
- `tools/check-quests.js` reports whether the data has giver, objective and turn-in locations for a quest.
- Dropped for missing objective locations (use-item/spell quests): Gadgetzan water survey chain, Screecher Spirits, Zapped Giants, Alien Ecology, Lar'korwi 2-3, A-Me 01, Corrupt Water, Mystery Goo and the Winterfall chain, Videre Elixir, A Matter of Time, Pamela's Doll chain, Smokey, Tirion 5781+.
- Steps: Human 870, Dwarf/Gnome 853, Night Elf 812. Build ok on both clients; 52/52 tests pass.
- Honest gap: simulated 1-60 is about 0.73M quest XP, 1.04M kill XP and 2.35M grind XP. 40-60 is thin on quests. Next content should be the cross-zone chains auto-fill can't place: city-started chains, Silithus, Azshara, Desolace, Blasted Lands, and Searing Gorge/Burning Steppes chains.

## Gap-filling pass (2026-11-22)
- **Cross-zone auto-fill** (`build-routes.js`):
  - A quest is picked up where its giver is. Its objectives and turn-in are queued into the first segment within `MAX_AHEAD` (3) that's in their zone, using a `pending` map.
  - The quest log stays at 20 or below.
  - Fill is on for every zone from 1 to 60.
- **New fill-only zones** (`dev/routes/fillzones.js`):
  - Loch Modan (Human), Westfall (Dwarf/Gnome).
  - Ashenvale + Stonetalon (east races).
  - Desolace (everyone), Alterac, Arathi.
  - Stormwind and Ironforge stops.
  - Thousand Needles, Silithus.
- **Other route changes:**
  - Stonetalon (Night Elf) and Azshara were added.
  - Silithus was moved after Winterspring.
  - `alliance20to40.shared(kind)` now takes `"east"` or `"nightelf"`.
- **Builder rule changes:**
  - Fill level window: from 45 up, it takes quests up to 3 levels above you (`reach`), with an auto-grind gate first.
  - Quests requiring level 60, plus raid/dungeon-named quests, are excluded.
  - Grind steps no longer show XP estimates in game.
- **Results (Human):** 337 to 422 turn-ins. Simulated grind went from 2.51M to 1.87M XP. The route now reaches 20 and 40 without the final grind steps; the remaining gates are concentrated at 44-55.
- **What's left:** unused 40-56 quests with location data total only about 850k XP, mostly city chains (Ironforge/Stormwind) and item-started quests. Auto-fill excludes item-started quests on purpose. The kill-XP model is still probably conservative.

## 44-55 gap pass (2026-11-22)
- **Auto-fill rule changes:**
  - Quests with `requiredSourceItems` are now allowed, as long as their objective locations check out.
  - Item-started quests are allowed when the starter comes from an object, or from 1-2 non-elite named mobs in the zone. The drop table in `dev/.cache/foreverItemDrops.lua` only covers objective items, so it couldn't be used for starters.
  - Normal elites at least 3 levels below the simulated level are allowed.
  - Low quests are kept when they unlock a still-worthwhile follow-up (`UNLOCKS` map).
  - `MAX_AHEAD` is now 8.
  - A grind gate of 2+ levels needs the quest to be worth at least 2% of the level's XP.
  - `SKIP_IDS` holds hand-excluded quests (currently 4766 Mayara Brightwing).
- **New stops** (`fillzones.js`): Gadgetzan (before Silithus), plus late Ironforge and Stormwind (before Burning Steppes).
- **New tool:** `tools/chain-gaps.js <route.lua> [min] [max]` ranks unused quest chains by XP and shows why each chain's first quest is missing.
- **Results (Human):** 435 turn-ins, simulated grind 1.87M XP. Over the whole gap-filling work that's 337 → 435 turn-ins and 2.51M → 1.87M grind.
- **Remaining 44-55 gates:** Tanaris 44, Feralas 45, Un'Goro 48/50/51, Felwood 53, Silithus 54/55, Stormwind 56. `chain-gaps.js` shows that what's left in the data is mostly dungeon, elite and other-zone chains. The kill-XP model is the other big unknown and has to be calibrated against real play.

## Fast loot + calibration (2026-11-22)
- **`FastLoot.lua`** (on by default, `/cql fastloot` toggles it):
  - It unregisters `LOOT_OPENED` from `LootFrame` and keeps the window's `OnEvent` handler.
  - With auto loot active (the `autoLootDefault` CVar, flipped by the `AUTOLOOTTOGGLE` modifier), it calls `LootSlot` on every slot during `LOOT_READY`/`LOOT_OPENED`.
  - After 0.3 s it forwards `LOOT_OPENED` to the original handler only if items remain (bags full, BoP confirmation).
  - If the client's `LootFrame` doesn't register `LOOT_OPENED` the old way, it leaves the window alone; the window may flash.
- **`ProgressLog.lua`:** `CosmiksQLCharDB.progress` gets `{ev="section"|"level", route, lvl, xp, step, t}` on route-section changes and level-ups (capped at 1000). `/cql log` prints it.
- **`dev/tools/calibrate.js`:**
  - It finds `WTF\Account\*\*\*\SavedVariables\CosmiksQL.lua` under the Forever install.
  - For each race path, it bisects a kill-XP multiplier, running `build-routes.js` with `CQH_PATH`, `CQH_DRYRUN` and `CQH_KILL_MULT`, until the simulated section-entry levels match the real ones on average.
  - It writes `dev/calibration.json`, which `build-routes.js` reads as `killMult`.
  - Verified with synthetic data: a +1.5-level offset fits to 1.8. No real data yet; the user's character `Cosmik-Cosmik` (realm folder 91) has an empty log.
- Tests: 59/59 pass, including 4 fast-loot and 2 progress-log tests. Routes are unchanged (killMult 1 until calibrated).

## Travel planner (2026-11-22)
- **`Travel.lua`** runs a Dijkstra search over these nodes:
  - you and the step;
  - known flight masters (`Routes/<Flavor>/TravelData.lua`, generated by `dev/tools/build-travel.js`);
  - 6 docks and the Darnassus/Rut'theran portal ends.
- **Movement and costs:**
  - Walking is only allowed within a region (top of Teldrassil, Rut'theran, or a continent), at 7 yd/s, or 11.2 yd/s from level 40, times a 1.3 detour factor.
  - Flying is between known flight masters on the same continent: 25 yd/s plus 15 s.
  - Boats cost 150 s; the portal costs 5 s.
- **Updates:** `T:Hop(step)` returns the first leg and the full trip, cached for 2 s. The Arrow points at the first leg and the Guide lists the legs.
- **Known flights:** `CosmiksQLCharDB.flights[npcId]`. The race capital is always known. `TAXIMAP_OPENED` marks the flight master you're standing at (within 60 yd) plus every node of type REACHABLE or CURRENT, matched by town name (the part before the comma).
- **Piers:** each boat has its own pier. Menethil and Auberdine have two each: south and north.
  - **Measured in game:** Rut'theran, and Menethil south at 5.3, 63.1. That's the **Theramore** boat: dock NPC Adam Lind says so in game (2026-11-23). The old shared Menethil point was in the water.
  - **From dock NPC and world-trigger spawns in the Questie data:** Menethil north 4.9, 57.3 (Auberdine boat, by Don Pompa), Auberdine south 32.4, 43.7 (Menethil boat) and Auberdine north 33.2, 40.2 (Rut'theran boat). Which boat uses which Auberdine pier is from memory.
  - **Approximate:** Theramore, Ratchet and Booty Bay are still rough points.
- **Forever boat network** (from wowforeveratlas.com/boat-routes-guide, updated 2026-11-14):
  - **Routes:**
    - Stormwind Harbor ⇄ Auberdine. New in Forever.
    - A one-way loop: Auberdine → Menethil → Southshore → Auberdine. New in Forever; it replaces the two-way Menethil–Auberdine boat.
    - Menethil ⇄ Theramore, Auberdine ⇄ Rut'theran (from the same Auberdine dock as the loop), Booty Bay ⇄ Ratchet, and Feathermoon ⇄ Forgotten Coast. All from Classic.
    - Steamwheedle Port ⇄ Powderfuse Port. New in Forever.
  - **Modelled:** `BOATS` entries can be `oneway`, with `legs` (cost multiplier) and a `note` that's added to the instruction ("stay aboard at Southshore").
  - **Stormwind boat (added 2026-11-24, after the arrow sent the user onto the loop boat):** Auberdine pier 30.5, 40.9 and Stormwind Harbor southernmost dock 21.8, 56.9. Both are from Wowhead Forever via loreforeverwow.com.
  - **Added 2026-11-24 from web research:**
    - **Southshore dock:** 1424 at 50.7, 70.4. The loop is Menethil → Southshore → Auberdine → Menethil; Atlas and Output Lag agree on this order. Stay-aboard routes cost `legs*150 - 10` per extra stop.
    - **Loop piers:** Menethil 4.5, 56.7 and Auberdine 32.3, 44.1.
    - **Feathermoon ferry:** island 31.0, 39.5 and Forgotten Coast 43.5, 42.6 (Wowhead Forever). Feralas x < 37 is its own walk region ("feathermoon"), so the planner never walks across the sea.
    - **Deeprun Tram:** a PORTALS pair with `cost = 90` and `ride` text. Stormwind 69.6, 30.3 (Wowhead via Lore Forever; foreverwowmap says 66.6, 34.7) and Ironforge 76.3, 51.2 (fan guides range from 72-76, 50-51).
  - **Classic Era:** `FOREVER = WOW_PROJECT_ID == WOW_PROJECT_CAMELOT`. Otherwise BOATS falls back to the original set (two-way Menethil ⇄ Auberdine, no Stormwind or Southshore).
  - **Not modelled:** Steamwheedle ⇄ Powderfuse, because the Riverglades uiMapID is unknown. Docks per guides: Tanaris 68.6, 23.0 and Riverglades 80.6, 54.6.
  - **Still rough:** the Theramore, Ratchet and Booty Bay docks, and the Auberdine north pier.
- Tests: 121/121. The mock now places Ironforge, Hillsbrad and Feralas, and sets the project ID to Forever.
  - The Darnassus and Rut'theran portal spots come from community sources. Check them in game with `/cql here`.
- Tests: 84/84 pass, including planner scenarios (flight vs walk, unknown flight, Teldrassil portal + boat, continent boat, taxi learning).

## NPC search (2026-11-22)
- **`dev/tools/build-npcs.js`** writes `Routes/<Flavor>/NpcData.lua` (about 3,533 entries, 155 KB) as `{name, title, map, x, y}`, one entry per zone. It includes:
  - Alliance-friendly NPCs;
  - rares (rank 2/4), titled "Rare";
  - named quest targets ("Quest target"): quest creature objectives, or the 1-2 mobs that drop a quest item, with at most 6 spawn points.
- **`Search.lua`:**
  - `S:Find(text)` scores matches: 0 name prefix, 1 name substring, 2 title or service-words substring, 3 every typed word (punctuation stripped) starts a word in name, title, service words or zone name (`C_Map.GetMapInfo`, cached). It then sorts by distance, computed for the best 300.
  - **Service words (2026-11-25):** `build-npcs.js` reads Questie npcFlags (field 15, Classic 1.12 bits): 8 flight master, 128 innkeeper, 256 banker, 512 guild, 1024 tabard, 2048 battlemaster, 4096 auctioneer, 8192 stable, 16384 repair, 16 trainer, 4 vendor. Each NPC gets search words as a 6th field, plus a title when Questie has none (auctioneers had none). Why: the user couldn't find the Stormwind flight master by searching "flight master" (his title is Gryphon Master).
  - The window (`CosmiksQLSearch`) has an EditBox and 12 result rows. Enter picks the top row, and Esc closes it (via UISpecialFrames).
- **Temporary arrow target** (`Core.lua`):
  - `ns:GoTo(name, title, map, x, y)` sets `ns.manual`, and `ns:ArrowTarget()` returns the manual target or the current step.
  - Reaching it (arrow "Here" without a travel hop) calls `ns:ClearGoTo(true)`.
  - The Guide's **Find** button turns into **Route** while a manual target is set. `/cql find`, `/cql route`.
- Tests: 95/95 pass.

## Quest mob skulls (2026-11-23)
- **`dev/tools/build-questmobs.js`** writes `Routes/<Flavor>/QuestMobs.lua` (about 1,890 creatures, 120 KB). The format is `ns.QuestMobData[npcId] = { questId, "objective name", ... }`. Sources:
  - creature objectives and kill credit;
  - mobs that drop a quest item. Drops under 2% are left out, and so are items with more than 25 sources (cloth, herbs).
- **`QuestMobs.lua`:**
  - On `NAME_PLATE_UNIT_ADDED` it reads the npc ID from `UnitGUID`. That happens when the plate appears because GUIDs can be secret mid-fight; it's pcall- and issecretvalue-guarded.
  - It shows a raid-skull texture in its own frame, parented to the plate and anchored BOTTOM to the plate's TOP.
  - The skull shows while the quest is in the log and not complete, and the objective line containing the name isn't done. If no line matches the name, it falls back to the quest being incomplete.
  - `ns:Refresh` calls `UpdateAll`. Toggle with `/cql skulls` or the guide's 4th toggle button ("Skulls"). The guide toggles now use the small font.
- **Unverified in game:** the skull's position on Forever's nameplates, and whether forbidden plates (friendly ones in instances) return nil as expected.
- **Far nameplates** (`M:ApplyRange`):
  - `db.farPlates` (default on) sets the CVar `nameplateMaxDistance` to 41, out of combat only. In combat it sets `rangePending`, which applies on `PLAYER_REGEN_ENABLED`.
  - The original value is saved in `db.plateRangeOrig` and restored when the option is turned off.
  - The game clamps the value, so the code reads it back. **Unverified:** Forever's real maximum. Classic Era may cap it at 20.
  - `/cql farplates`.
- **Removed 2026-11-23:** a clickable "Quest mobs nearby" panel (secure /targetexact buttons). The user found the skulls enough.

## Auto repair (2026-11-26)
- **`Repair.lua`** (in all three TOCs after `FastLoot.lua`, and in `package.ps1`): on `MERCHANT_SHOW`, if `db.autoRepair` is on, Shift isn't held, `CanMerchantRepair()` is true and `GetRepairAllCost()` is above 0, it calls `RepairAllItems()` with personal gold and prints the cost. If you can't afford it, it prints a warning and does nothing.
- Uses personal gold only; guild-bank repair is not attempted.
- `/cql repair` (or `/cql autorepair`) toggles it; default on. 7 tests added (133 total pass). Not yet tried in game.


## Focus quests (2026-11-26)
- **`Focus.lua`** (TOCs after `Repair.lua`; in `package.ps1`): a quest you track yourself becomes the arrow's target. `ns:ArrowTarget()` is now `manual or Focus:Target() or Engine:Current()`.
  - **Detecting your tracks:** a 0.5 s tick diffs the watched set of quests in the log. A new watch counts as yours unless CosmiksQL made it (`Focus.Watch` records the time; TrackerHighlight now tracks through it), the quest was accepted in the last 3 s, or the quest wasn't in the log on the previous tick. Untracked or gone from the log ends the focus. Focus is saved per character (`char.focus`).
  - **Blocking auto-track:** `db.blockAutoTrack` (default on) sets the `autoQuestWatch` and `autoQuestProgress` CVars to 0, saving the old values in `db.autoWatchOrig`; `/cql autowatch` restores them. Backup: a quest auto-tracked within 3 s of `QUEST_ACCEPTED` is untracked again unless it's the current route quest.
  - **Where it points:** route quests use their route steps when present; otherwise `ns.QuestLocData` (`Routes/<Flavor>/QuestLocs.lua`, from `dev/tools/build-questlocs.js`: 2,718 quests, 154 KB, turn-in plus one cluster per objective, preferring the quest's own zone). Unfinished objectives are matched to log lines by name; nearest wins with a 25% bonus for the current pick. Complete quests point at the turn-in.
  - Guide shows "Focus", the Find button becomes Route; `/cql route` clears it (the quest stays tracked and doesn't refocus). `/cql focus` toggles the feature.
- 16 tests added (150 total pass).
- **Unverified in game:** whether Forever honours `autoQuestWatch`, the order of its tracker updates on accept, and whether objective progress re-tracks quests (`autoQuestProgress`). If the arrow jumps to a quest you didn't track, those are the suspects.
- **Tracker click / highlight (2026-11-26):** `GLOBAL_MOUSE_UP` (left button) over a frame inside `ObjectiveTrackerFrame`/`QuestWatchFrame`/`WatchFrame` focuses that quest (`F:Pick`, which replaces any other focus and any `/cql find` target). The quest is read from `questID`/`id` on the frame or a parent, else the longest quest title in its text. `SUPER_TRACKING_CHANGED` with `C_SuperTrack.GetSuperTrackedQuestID()` does the same; changes within 3 s of a quest accept/turn-in/removal (the game moving it by itself) and in the first 4 s after login are ignored, and clearing it ends that focus. Focus now ends on untrack only if the quest was tracked (a highlight-only focus lasts until it leaves the log). 9 more tests (159 total pass).
  - **Unverified in game:** that Forever has `GLOBAL_MOUSE_UP` / `C_SuperTrack`, and that its tracker blocks expose the quest ID or title text. Classic Era's QuestWatchFrame lines don't take mouse clicks, so there only quest-log tracking focuses.

## Damage meter (2026-11-27)
- **`DamageMeter.lua`** (TOCs after `Focus.lua`; in `package.ps1`): CLEU-based meter. Counts sources with affiliation mine/party/raid (flags & 0x7). Damage: SWING (amount arg 12), RANGE/SPELL/SPELL_PERIODIC/DAMAGE_SHIELD/DAMAGE_SPLIT (arg 15). Healing: SPELL_HEAL/PERIODIC minus overheal (arg 16). Pets/guardians map to owners from `SPELL_SUMMON` and pet unit IDs.
  - Segments: `current` (starts on `PLAYER_REGEN_DISABLED` or the first group hit; ends on `PLAYER_REGEN_ENABLED`, or 5 s after the last hit while you're out of combat) and `overall` (since login / Reset). DPS = total / segment length.
  - Window: `db.meter` (position, shown, locked, mode damage/healing, segment current/overall). Title click cycles mode, segment label toggles current/overall, Reset button, spell tooltip on bars, class colours from `RAID_CLASS_COLORS`.
  - `/cql dps` (or `meter`); guide gets a 5th toggle "DPS" (guide width 300 → 320). `/cql lock` also locks the meter.
  - If `COMBAT_LOG_EVENT_UNFILTERED` can't be registered (or `CombatLogGetCurrentEventInfo` is missing), or amounts arrive as secret values, the window says so.
- 12 tests added (171 total pass).
- **Forever blocks it (confirmed 2026-11-27):** registering `COMBAT_LOG_EVENT_UNFILTERED` on Forever raised the "CosmiksQL has been blocked from an action only available to the Blizzard UI" popup (ADDON_ACTION_FORBIDDEN). Forever ships `Blizzard_DamageMeter` instead (the user's character has its saved settings). Now `M:CanRead()` returns false on Forever (project 18), or when `C_DamageMeter` or `issecretvalue` exist, and then CLEU is never registered, the guide drops the DPS toggle (back to 4), and `/cql dps` points to the game's meter. The meter still runs on Classic Era. Core now prints the function name on `ADDON_ACTION_FORBIDDEN` / `ADDON_ACTION_BLOCKED` for CosmiksQL. 175 tests pass.
- **Unverified in game:** the meter window on Classic Era.
- **Rebuilt on the game's meter data (2026-11-27):** where `C_DamageMeter` exists (Forever 1.60.1+, also listed for Classic Era 1.15.9), the meter reads `GetCombatSessionFromType(Enum.DamageMeterSessionType.Current/Overall, Enum.DamageMeterType.X)` (`combatSources[]`: `name`, `classFilename`, `specIconID`, `totalAmount`, `amountPerSecond`, `sourceGUID`; session `maxAmount`/`totalAmount`). Docs: warcraft.wiki.gg `API_C_DamageMeter.*`.
  - **Secret values in combat** (`SecretWhenInCombat`): if any number is secret, rows keep the game's order, values go straight to `StatusBar:SetMinMaxValues/SetValue` and `FontString:SetText` (through `AbbreviateNumbers` when it accepts them), with no arithmetic, comparisons or concatenation, and no shares. Spell tooltips call `GetCombatSessionSourceFromType` only with a plain `sourceGUID` (secret arguments are only allowed for untainted code). Out of combat: sorted, empty rows dropped, shares, `"total (rate, share%)"`.
  - **Modes:** DamageDone, HealingDone, Absorbs, DamageTaken, Interrupts, Dispels (the combat-log path only has damage and healing). Events: `DAMAGE_METER_COMBAT_SESSION_UPDATED`, `DAMAGE_METER_CURRENT_SESSION_UPDATED`, `DAMAGE_METER_RESET`, plus a 0.5 s redraw.
  - **Window:** Details-style layout of our own (flat dark window, title strip, class-coloured bars with spec icons, rank/name left, numbers right), resizable via a bottom-right grip, saved in `db.meter.w/h`. Reset also calls `C_DamageMeter.ResetAllCombatSessions`.
  - The guide's DPS toggle shows when `M:Available()` (game meter data or a readable combat log). 186 tests pass.
  - **Unverified in game:** that addon calls to `C_DamageMeter` aren't blocked on Forever (other meter addons use it), whether `AbbreviateNumbers` and `FontString:SetText` take secret values, whether `ResetAllCombatSessions` is allowed for addons (if not, Reset triggers the "blocked" message and CosmiksQL prints the function name), and the look.
- **Fixes (2026-11-27):**
  - The meter crashed at login (a secret `classFilename`/`specIconID` used as a table key or compared), which stopped `PLAYER_LOGIN` before `ns.ready`: route back at step 1, white arrow. Now each extra module's `Enable` runs in `pcall` (`ns:ReportError` prints once and keeps the last 10 in `CosmiksQLDB.errors`), `Meter:Refresh` wraps `Draw` in `pcall`, and `ClassColor`/`SetIcon` check `IsSecret` first. Confirmed fixed by the user.
  - After a fight the game moves it to a session ID and the Current slot is empty; `M:Session` falls back to the newest `GetAvailableCombatSessions` entry via `GetCombatSessionFromID` (spells via `GetCombatSessionSourceFromID`). This is how `Blizzard_DamageMeter` does it.
  - `/cql dps debug` dumps what `C_DamageMeter` returns to chat and `CosmiksQLDB.meterDebug`.
- **Focus fallback (2026-11-27):** a clicked quest with no data uses the game's marker (`C_QuestLog.GetNextWaypoint`, else `GetQuestsOnMap` on the player's map, its parent and the continent's zones). Quests without our data are noted in `CosmiksQLCharDB.missingLocs` (`[qid] = "title (game marker|nothing)"`): read it to add data. Unverified in game whether Forever has these APIs.

## QoL pack + green UI (2026-11-27)
- **`UI.lua`** (after `Core.lua`): Cosmik style. `#3fe066` green on `#07090a`. Helpers `UI.Skin`, `UI.Panel`, `UI.Button` (flat; sets `b.text`), `UI.Check` (row with `on` and `Update()`), `UI.Close`, `UI.Divider`, `UI.TITLE`. Chat prefix and TOC titles are green/white now. Guide, Find window and meter use it.
- **Guide:** one row Skip/Back/Find/Sync/Options; the old toggle row is gone. `G:UpdateToggles()` now just refreshes the Options rows. XP line under the title; trainer line + Train button above the buttons; ghost view.
- **`Options.lua`:** two columns of `UI.Check` rows keyed in `ns.Options.rows` (quests, autoskip, focus, autowatch, track, highlight, item, trainer / arrow, xp, skulls, farplates, meter (only if `Meter:Available()`), lock / loot, repair, sell). Core gained `ns:ToggleAutoSkip/ToggleHighlight/ToggleAutoTrack/ToggleLock` and `ns.OnOff`.
- **`Corpse.lua`:** `UnitIsGhost` + `C_DeathInfo.GetCorpseMapPosition` on the player's map and its parents; target `{type="corpse"}` comes first in `ns:ArrowTarget()`. Events `PLAYER_DEAD/ALIVE/UNGHOST`.
- **`Repair.lua`:** sells quality-0 items with a sell price (`C_Container` or legacy bag APIs, 10 per 0.2 s, stops on `MERCHANT_CLOSED`), then repairs; if the repair isn't affordable yet it retries after selling. `db.autoSell`.
- **`XP.lua`:** session in `CosmiksQLCharDB.xp` (wall clock `time()`; new after 30 min offline). Counts XP across level-ups. Quest XP from `QUEST_TURNED_IN` arg 2. `db.xpTracker`.
- **`QuestItem.lua` + `Bindings.xml`:** `SecureActionButtonTemplate` button `CosmiksQLItemButton` (`type=item`). Item from `GetQuestLogSpecialItemInfo` where available, else `ns.QuestItemData` (Questie `sourceItemId` + `requiredSourceItems`, generated by `dev/tools/build-questitems.js` into `Routes/<Flavor>/QuestItems.lua`, 1,052 quests), kept only if in bags and `GetItemSpell` is set. Never touches attributes or Show/Hide in combat (`pending`, applied on `PLAYER_REGEN_ENABLED`). Binding `CLICK CosmiksQLItemButton:LeftButton`. `db.itemButton` (shown, position, locked).
- **`Trainer.lua`:** due when level ≥ next even level after `CosmiksQLCharDB.trainedLevel` (set to the current level the first time, then on `TRAINER_SHOW` for class trainers). Nearest `"<Class> Trainer"` from `NpcData`, skipping Horde maps, falling back to the race capital. `db.trainer`.
- 239 tests pass. **Unverified in game:** all of it. The things most likely to need fixes: secure button behaviour (key binding on key-down), `C_DeathInfo` on Forever, `UseContainerItem` selling, and the options window layout.

## Quest log cleanup (built 2026-11-29)
- **`Cleanup.lua`** (`ns.Cleanup`): `CL:Candidates()` lists log quests not in `Engine.questIds` (ticked) and route quests `Engine:Outleveled` (unticked); complete or tracked/focused ones start unticked. Window `CosmiksQLCleanup` (12 rows, ticks in `CL.picked`), Abandon → confirm ("Yes, abandon N (no undo)") / Cancel → abandons one every 0.3 s: modern `C_QuestLog.SetSelectedQuest(id)` + `SetAbandonQuest` + `AbandonQuest`, legacy `SelectQuestLogEntry(index)` + `SetAbandonQuest` + `AbandonQuest`. Options window height 430 for the extra Leveling button. 483 tests pass. **Unverified in game:** whether Forever lets addons abandon without a prompt.

## (Earlier plan) quest log cleanup
- The user wants a button that abandons accepted quests that aren't on the CosmiksQL route. Agreed design: "Clean up quest log" (guide or Options > Leveling, `/cql cleanup`) opens a review window listing every quest in the log that's not in `ns.Engine.questIds` (and, unticked, outleveled route quests), each with a check box, level and reason. Unticked by default: quests that are complete (free XP), tracked/focused quests. "Abandon N quests" asks for confirmation (no undo) and then abandons via `C_QuestLog.SetSelectedQuest` + `SetAbandonQuest` + `AbandonQuest` (classic: SelectQuestLogEntry / SetAbandonQuest / AbandonQuest). Shows how many log slots it frees (of 20).
- Still open from earlier: the auction house first in-game run (`/cql ah debug`), the friends test with a second player, the Mobalytics build import (waiting on the user's guide link).

## Auction house prices (2026-11-29)
- **`AuctionHouse.lua`** (`ns.Auction`, `db.ah.on`): prices in `db.ah.realms["Realm-Faction"].prices[itemID] = { p = unit copper, n = quantity, t = time }` plus `lastFull`. Kind: "modern" if `C_AuctionHouse.ReplicateItems`, else "classic" if `QueryAuctionItems`. Full scan from the panel button (a real click): classic `QueryAuctionItems("", nil, nil, 0, false, -1, true)` (getAll) then AUCTION_ITEM_LIST_UPDATE; modern `ReplicateItems` then REPLICATE_ITEM_LIST_UPDATE (0-based `GetReplicateItemInfo`). Results are read 400 per frame. Lowest buyout/count per item; bid-only skipped. Passive: classic pages (≤ 200 items), modern browse results and commodity search. Tooltips: TooltipDataProcessor (modern) or OnTooltipSetItem; the stack size comes from a SetBagItem hook. Sell (classic): `GetAuctionSellItemInfo` → suggestion = cheapest − 1c per unit; `MoneyInputFrame_SetCopper(BuyoutPrice/StartPrice)`. Panel `CosmiksQLAuction` is anchored to AuctionHouseFrame/AuctionFrame. `/cql ah debug` → `db.ahDebug`. 469 tests pass. **Unverified in game:** which kind Forever has, full scan timing, tooltip hooks, and the sell boxes on the newer auction house (there it only suggests).
- Planned: share prices between CosmiksQL friends, shopping lists, undercut alerts.

## Friends, steps 2-4 (2026-11-29)
- Test v2 result: the hidden channel round-trip works (sent and received); self-whispers are not delivered (normal); Battle.net game data available. So receiving works.
- **`Friends.lua`**: `db.friends = { list = { [key] = { status = sent|incoming|friend, battleTag?, label? } }, share = false }`, where key = "Name-Realm" or "bnet:Tag#123". Transport: WHISPER addon messages to Name-Realm, or BNSendGameData to the friend's current gameAccountID (looked up via C_BattleNet.GetFriendAccountInfo; BN_CHAT_MSG_ADDON senderID mapped back). Protocol: REQ / ACC / DEC / DEL / HI / BYE / POS:map:x:y:level:class:zone / INST:zone:level:class. Messages from non-friends are ignored (except REQ). Sharing: every 5 s while moving, every 30 s keep-alive, on login/zone change, "HI" on login (friends answer with POS). A CHAT_MSG_SYSTEM filter hides "No player named X" for 3 s after messaging X. `FR:Known()` = positions fresher than 90 s. `FR:GoTo(key)` = `ns:GoTo` with `manual.friend`; `FollowUpdate` moves the target and clears the travel cache on new POS. Map/minimap: kind "friend" (Indicator-Gray tinted by class); minimap friends from anywhere, clamped to the edge. Window `CosmiksQLFriends` (share check, list with Go/Remove, add by name, Battle.net picker), request pop-up `CosmiksQLFriendRequest`, Friends button on the guide title bar. 434 tests pass. **Unverified in game:** everything needs two real players; whisper delivery between players and Battle.net game data on Forever.

## Route switch + friends step 1 (2026-11-29)
- **Route on/off** (`db.route`, Options > Questing): `E:RouteOn()`; `E:Current()` returns nil and `Upcoming` {} when off; `F:Candidates()` = focus quests, or every watched quest when the route is off and nothing is focused; tracking no longer auto-focuses with the route off (clicks still do). Guide shows "Route off" / "Tracked" and "Also tracked:". Route-only automation off via `OnRoute`.
- **Friends plan** (user approved 2026-11-29): 1) test what Forever allows for addon messages, 2) friends list with requests and location sharing (opt-in), 3) friend markers on the map and minimap, 4) click a friend → `ns:GoTo`-style moving target with re-planning. Limits: same realm/faction for whispers, Battle.net friends via BNSendGameData, no positions in instances.
- **Step 1 done:** `Comm.lua` registers prefix "CosmiksQL"; `/cql comm test` whispers yourself (plus PARTY/GUILD if in one), listens on CHAT_MSG_ADDON / BN_CHAT_MSG_ADDON, counts Battle.net friends in WoW (sends them nothing) and saves `CosmiksQLDB.commDebug` after 3 s. 411 tests pass.
- **First in-game result:** prefix registered; SendAddonMessage WHISPER to self returned 0 (success); Battle.net game data available, 6 Battle.net friends in WoW; **nothing came back** to CHAT_MSG_ADDON. Test v2: counts every CHAT_MSG_ADDON (any prefix, plus hidden prefixes), joins a temporary channel "CosmiksQLnet" (removed from the chat frame, left after the test), sends on CHANNEL, waits 5 s. 415 tests pass. Waiting on the second result.

## Map reveal, flight ETA, unit frame skin (2026-11-29)
- **`MapReveal.lua`** (`db.mapReveal`, on) + **`Routes/MapReveal.lua`** (`dev/tools/build-mapreveal.js` from wago.tools Classic Era CSVs WorldMapOverlay / WorldMapOverlayTile / UiMapXMapArt in `dev/.cache/mapart`; 40 maps, 523 overlays). Overlays not in `C_MapExplorationInfo.GetExploredMapTextures(map)` (matched by offsetX:offsetY) are drawn as 256 px tiles in a holder sized to `GetMapArtLayers` layerWidth/Height (1002×668), scaled to the canvas, at the MapExplorationPin frame level, tinted 0.72. `/cql reveal debug` → `CosmiksQLDB.revealDebug`. **Unverified:** Forever's map art IDs and the holder's scale/level.
- **`FlightETA.lua`** (`db.flightETA`, on): a `TakeTaxiNode` hook records from (CURRENT node) and to; `UnitOnTaxi` starts and ends the flight; the duration is learned in `db.flightTimes["From>To"]`, with the first guess = straight distance × 1.25 / 27 + 8 s. Bar `CosmiksQLFlight` at the top shows the time left and "When you land: <arrow target>".
- **Skin unit frames** (`K:SkinUnitFrames`): Player/Target/Focus/Pet/ToT/PartyMemberN plus `PartyFrame.MemberFrameN`; bars from `.healthbar/.manabar` (UnitFrame fields, both layouts) made flat, health green, mana from `PowerBarColor`; kept flat via hooks on SetStatusBarTexture/Atlas and `UnitFrameManaBar_UpdateType`. Art hidden: classic globals (`<name>Texture`, `TextureFrameTexture`) and `*FrameContainer.FrameTexture` etc. Our panel sits behind the bars.
- Cooldown row now has its own switch: `Watching()` = pop-ups or row on; `DrawBar` checks only `db.bar`.
- 400 tests pass.

## Cooldown timers from presses (2026-11-29, after the first debug report)
- The report confirmed it: in combat every `GetActionCooldown` is secret, and no cast-based timer ever started (no usable cast event). Action IDs from `GetActionInfo` are plain. Now `CD:OnUse` (from the `UseAction` hook and an OnClick hook on every action button, deduped within 0.15 s) records the press. `CD:OnCast(unit, castGUID, spellID)` takes the spell ID from the event if plain, else parses the cast GUID, else uses the last unused press (each press counts once, so Auto Shot spam can't restart timers). If no cast event arrives within 0.35 s and no UI error came back, the press starts the timer itself. The pet bar is covered through a `CastPetAction` hook (spell ID = 7th return of `GetPetActionInfo`). The debug report shows press and cast-event counts and whether the event args were hidden. 385 tests pass.

## Cooldown timers from casts (2026-11-29)
- User report: the row was inconsistent. Cause (most likely): hidden cooldown values in combat, so only bar readings outside combat were counted, and pet abilities were never on the bars. Now `UNIT_SPELLCAST_SUCCEEDED` (player and pet) starts a timer from `GetSpellBaseCooldown` (ms; skipped if 1.6 s or less). Plain bar readings overwrite it and mark the key in `plainKeys`. The not-ready pop-up uses our timer when the reading is hidden. `/cql cooldowns debug` → `CosmiksQLDB.cooldownDebug` (secret or plain per slot, the last cast, the timer count). 379 tests pass. **Unverified:** whether `GetSpellBaseCooldown` and the cast spellID are plain on Forever in combat.

## Cooldown row + move mode (2026-11-29)
- `Cooldowns.lua`: `CD.starts/durs` kept beside `ends`; `CD:DrawBar()` (every Tick) lays out up to 12 icons in `CosmiksQLCooldownBar`, soonest first, centred, each with a Cooldown sweep (numbers hidden) and our time text; hidden when empty. `db.cooldowns.bar` (on), `barPoint/barX/barY`. `CD:Move()` toggles `CD.moving`: both frames become draggable, show placeholders and save on OnDragStop. Only plain (non-secret) cooldowns are tracked, so on Forever cooldowns started in combat may only appear after it. 371 tests pass.

## UI skin, round 1 (2026-11-29)
- **`Skin.lua`** (`db.skin`, off): action buttons from `BARS` (ActionButton, MultiBarBottomLeft/Right, MultiBarRight/Left, MultiBar5-7, PetAction, Stance/Shapeshift, BonusAction): icon mask removed, tex coords trimmed, normal/slot art alpha 0 (re-hidden via `hooksecurefunc(b, "SetNormalTexture")`), a BG texture plus a 1 px black edge frame (green on hover via HookScript), flat highlight/pushed/checked. A dark strip per bar (own frame on UIParent, anchored first→last button, alpha follows `first:IsVisible()`). Bar art: texture regions of `ART_FRAMES` (and their EndCaps/BorderArt sub-tables) plus `ART_TEXTURES`, alpha 0, never the frames themselves (classic buttons are children of MainMenuBarArtFrame). Tooltips: a skinned child backdrop one frame level below, NineSlice alpha 0 on every OnShow.
- Applied at login, on PLAYER_ENTERING_WORLD and bar events (+1 s), never in combat (`pending` until PLAYER_REGEN_ENABLED). Off = message to /reload. `/cql skin debug` → `CosmiksQLDB.skinDebug`.
- 340 tests pass. **Unverified in game (expect a round of fixes):** Forever's bar frame names and art, the tooltip backdrop layering, and whether any of it trips taint warnings.
- Added after the first screenshot: bag slots (`BAGS`, same as action buttons), menu buttons (`MICRO`: bg + edge only, their icon is their normal texture on modern clients), art regions of `BAG_ART`, and the quest tracker (`TRACKERS`: own dark panel anchored around it, alpha follows visibility and height > 20; header FontStrings green, header Background alpha 0; the blocks themselves are untouched to avoid tracker taint). 343 tests pass.
- **2026-11-29 changes:** the quest tracker skin was removed at the user's request (they didn't like it). Added nameplates (`K:SkinPlate` on NAME_PLATE_UNIT_ADDED: flat `healthBar` texture, `border`/`LevelFrame` art alpha 0, black bg + 1 px edge, green for `UnitIsFriend`; `K:GrowPlates` multiplies `C_NamePlate` friendly/enemy sizes by 1.25 × 1.6 once, saving originals in `db.plateSizeOrig`, restored on toggle off) and chat (`K:SkinChat`: ChatFrameN background and tab art alpha 0, own panel per window, tab text green when selected, typing-box art hidden plus our box; hooks on FCF_FadeIn/OutChatFrame, FCF_SetWindowAlpha and FCFTab_UpdateColors re-hide the art and recolour tabs). Checks for our own fields use `rawget` (the test mock answers every key, which made some earlier skin tests pass without checking). 363 tests pass.
- **Next rounds planned:** player/target/party frames, minimap, buffs.

## Minimap markers (2026-11-27)
- **`MinimapQuests.lua`** (`db.minimapQuests`, on): every 2 s (or on quest/zone events) `MM:Collect()` takes `MapQuests:Items(player's zone)` (minus target/hop) plus the arrow target and hop from anywhere, with world positions from `C_Map.GetWorldPosFromMapPos`. Every 0.05 s `MM:Draw()` places child Buttons of `Minimap`: offset east = −Δworld y, north = Δworld x, scaled by (minimap width / 2) / (yards / 2), where yards = the HereBeDragons diameter table by `Minimap:GetZoom()` (outdoor 466.7 … 133.3, indoor 300 … 50, `IsIndoors()`). With CVar `rotateMinimap` = "1", the offset is rotated by −`GetPlayerFacing()`. Givers, turn-ins and objectives show only within range; the target and hop clamp to the edge (radius − 6 px). Hover and click reuse `MapQuests:Tooltip` / `:Click`.
- 328 tests pass. **Unverified in game:** the yard table on Forever, square minimap skins (the clamp assumes a round minimap), and the sign of the rotation on the real client.

## Map: continent view, quest log markers, arrow target (2026-11-27)
- `MQ:Items(view)` collects everything to draw. `MQ:Zones(view)` returns the view's zone maps: for a continent (`mapType == Enum.UIMapType.Continent`), its children 1411–1458 from `C_Map.GetMapChildrenInfo(view, nil, true)`. `MQ:Project(src, x, y, view)` converts with `C_Map.GetMapRectOnMap` (cached).
- Kinds (`MQ.KIND`): `start` (!), `turnin` (? from `Focus:Places` when complete), `objective` (Indicator-Yellow dots from `Focus:Places`), `target` (Media\Arrow tinted green, from `ns:ArrowTarget()`), `hop` (Indicator-Green, from `Travel:Hop`). Continent view: smaller sizes, and only "open" givers. `db.mapTarget` is a separate toggle (`/cql maptarget`); a 2 s OnUpdate keeps the target current while the map is open.
- Quest givers that are neutral (no faction flag) are now included: 2,375 quests. Not on the map: 167 holiday, 148 item-started, 132 with the giver only inside a dungeon, 102 with no giver or spawn data.
- 322 tests pass. **Unverified in game:** `GetMapRectOnMap` numbers on Forever's continent maps, and the icon textures `ActiveQuestIcon`, `Indicator-Yellow`, `Indicator-Green`.

## World map quest markers (2026-11-27)
- **`dev/tools/build-queststarts.js`** → `Routes/<Flavor>/QuestStarts.lua`: `ns.QuestStartData[qid] = { level, reqLevel, races (Alliance bits, 0 = all), classes, name, giver, preAny, preAll, exclusive, { map, x, y, ... } }` for 2,362 quests with an Alliance-friendly NPC or an object giver (up to 3 spots). Item-started and holiday-category quests left out.
- **`MapQuests.lua`** (`db.mapQuests`, on): `MQ:State(qid)` → "open" / "soon" / nil (hidden if turned in, in log, wrong race/class, prerequisites missing, an exclusive one done or in log, level < yours − 6, or required level > yours + 2). `MQ:Markers(map)` groups quests per giver spot. Pins are child Buttons of `WorldMapFrame:GetCanvas()`, scaled by `1 / GetCanvasScale()` and placed at x·w·scale, −y·h·scale; redrawn on map OnShow, `OnMapChanged` / `OnCanvasScaleChanged` / `OnCanvasSizeChanged` (hooksecurefunc) and quest/level events. Zone maps only (no continent view, no minimap). Click → `ns:GoTo(giver)`.
- 314 tests pass. **Unverified in game:** pin placement and scaling on Forever's map, the icon texture path, and possible taint from parenting pins to the map canvas (Questie does the same).

## Walking areas + place search (2026-11-27)
- **Bug:** Loch Modan → Redridge said "walk ~4,000 yd": `Region()` made each continent one walkable field, so the straight line went through Searing Gorge / Burning Steppes. Now `Travel.lua` has `AREA[uiMapID]` = `ek_south` / `ek_north` / `searing` (Kalimdor unchanged), and walking edges only join nodes in the same area; crossings need flight, tram (portal) or boat. If that finds no plan, `Plan(start, goal, true)` retries with whole continents (old behaviour), so the arrow always has a target.
- Tests plan every flight-master town to every other (992 trips with all flights known, 534 with only the capital) and fail if any walk leg crosses areas. Geometry in the mock is fake, so this checks the area logic, not distances.
- **Find places:** `S:Places()` = every zone 1411–1458 by `C_Map.GetMapInfo` name (destination: its flight master, else an innkeeper, else 50,50) plus every flight master town; up to 3 matching places (prefix first) go above NPC results, names in green.
- 299 tests pass. **Unverified in game:** that the north/south split matches real passes everywhere (e.g. whether Badlands ↔ Searing Gorge is walkable on Forever).

## Find categories + camera snap (2026-11-27)
- **`Search.lua`:** `CATEGORIES` maps words (ammo/arrows/bullets, food/water, pet food, reagents, poison, bandages, mount, bags, weapons, armor, pet trainer, class trainer) to title substrings; `S:FindCategory` lists every NPC with a matching title, nearest first, optionally filtered by a zone word before or after ("ironforge ammo"). Longest key wins ("pet food" before "food"). The hint line says "Everyone who sells ammo, nearest first (N found)".
- **`Camera.lua`** (`db.cameraSnap`, off by default): `GLOBAL_MOUSE_DOWN` LeftButton over `WorldFrame` → `SaveView(5)`; `GLOBAL_MOUSE_UP` (any length) without the right button held → `SetView(5)`, with CVar `cameraViewBlendStyle` 2 (original saved in `db.cameraBlendOrig` and put back on off). Wiki: SetView/SaveView have no protected tag. **Unverified in game:** whether saved views keep the yaw relative to the character (if not, it snaps to the old world angle), and that Forever still honours `cameraViewBlendStyle`.
- 284 tests pass.

## Renamed to CosmiksQL (2026-11-27)
- The user wanted it to read as a quality-of-life toolkit, so it's **CosmiksQL** now: TOCs `CosmiksQL*.toc`, saved variables `CosmiksQLDB` / `CosmiksQLCharDB`, all frame names `CosmiksQL*`, slash `/cql` (`/cosmiksql`, and `/cqh` still works), item key binding `CLICK CosmiksQLItemButton:LeftButton`, package `dist\CosmiksQL.zip`. The project folder is still `CosmiksQH/`.
- In the game, `AddOns\CosmiksQL` is a junction to this project folder (it replaced the `AddOns\CosmiksQH` junction). Each `CosmiksQH.lua` saved file was copied to `CosmiksQL.lua` with the variable names swapped; the originals are still there.

## Private markers (2026-11-27)
- **`Markers.lua`** (after `Options.lua`): icons only the user sees. `CosmiksQLCharDB.marks[guid] = { icon, name }`, one player per icon, players only. Bar `CosmiksQLMarkers` (8 icons + x) shows when `db.marks.on and db.marks.bar and (IsInGroup() or db.marks.barSolo)`. `/cql mark` toggles `bar` in a group and `barSolo` when solo; `/cql mark <name|1-8|clear>`.
- Shown on friendly nameplates (own child frame of the plate, as with the skulls; forbidden plates return nil and are skipped) and as `UIParent` overlays anchored to `TargetFrame`, `FocusFrame`, `PartyMemberFrame1-4`, `PartyFrame.MemberFrameN`, `CompactPartyFrameMemberN`, `CompactRaidFrameN`, `CompactRaidGroupNMemberM` (unit from `.unit` or the `unit` attribute; list rebuilt every 5 s or on roster change; 0.5 s redraw). Game frames are never modified. Secret GUIDs and names are skipped.
- Options row "Private markers" (`db.marks.on`). 23 tests (262 total pass). **Unverified in game:** which party frame names Forever uses, and whether friendly nameplates are addon-accessible there.

## Decisions
- Target is WoW Forever. Its addon API is modern (project ID 18), its map IDs match Classic, and coordinates differ in some zones. Learned from Questie's Forever docs.
- Data source: QuestieDB `data/Forever/*` and `data/Classic/*`, plus `support/Forever/QuestXP/xpDB-classic.lua`. These were downloaded into `dev/.cache/` (gitignore-worthy, ~30 MB).
- Skyborne (Forever's new Alliance race) has no route. Questie's Forever data has no spawn data for the new zones yet.
- Quests dropped for lack of location data: Gaffer Jacks, Electropellers, Cliffspring River.

## Validation
- `node tools/build-routes.js forever` and `node tools/build-routes.js classic`: `build ok`, no errors.
- `node run.js ..`: 51/51 tests pass (mocked WoW API, both quest APIs, outleveled-quest skipping, 1-40 route coverage).
- Build: `build ok` for both forever and classic. Steps per path: Human 579, Dwarf/Gnome 562, Night Elf 518.
- Next content to reduce grind: a Kalimdor 30-38 block (Stonetalon, Desolace, Thousand Needles), the Arathi Myzrael and Worth Its Weight chains, and Duskwood's Stalvan/Carevin chains.
- Syntax check of all 12 addon Lua files: 0 errors.
- Not run: a real Forever or Classic Era client.
- The level simulator is conservative. It estimates 2-3 levels of grinding before 20 on each path, but real players usually kill more mobs than the estimate.

## Next handoff
- Concrete next action: load the addon on Forever with a fresh Human, walk Northshire to Goldshire, and check three things:
  - the arrow's direction
  - auto-accept
  - that step syncing works with `C_QuestLog`
- Remaining issues:
  - Escort and "use item here" steps rely on notes.
  - A Skyborne route is needed.
  - Horde 1-20 is not written.
  - Grind estimates are approximate.
