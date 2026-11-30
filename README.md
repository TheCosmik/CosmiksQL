# CosmiksQL

A leveling guide addon for **WoW Forever**, which also works on Classic Era. It has one optimal route (no guide picker) for **Alliance 1–60**: Human, Dwarf, Gnome and Night Elf. It reads your level and quest log, works out which step you're on, and points you there with a draggable arrow.

## Install

Run `dev\tools\package.ps1`. It builds `dist\CosmiksQL.zip`, which contains only the files the game needs. Unzip it into your AddOns folder:

```
World of Warcraft\_forever_\Interface\AddOns\CosmiksQL\
```

On Classic Era, use the `_classic_era_` folder instead.

The game picks the right TOC on its own:

| TOC | Client | Interface |
|---|---|---|
| `CosmiksQL_Forever.toc` | WoW Forever | 16001 |
| `CosmiksQL_Vanilla.toc` | Classic Era | 11509 / 11508 |
| `CosmiksQL.toc` | Fallback for clients that don't use the flavor TOCs | 16001 / 11509 / 11508 |

Each client loads its own set of route coordinates. Forever re-mapped some zones (Redridge and Stormwind, for example), so the two sets differ.

## Routes

| Levels | Human | Dwarf / Gnome | Night Elf |
|---|---|---|---|
| 1–20 | Northshire, Elwynn, Westfall, Loch Modan, Redridge, then Westfall again (Defias chain) | Coldridge, Dun Morogh, Loch Modan, Westfall, Redridge | Shadowglen, Teldrassil, Darkshore |
| 20–28 | Redridge (leftover quests), Duskwood, Wetlands | same as Human | Ashenvale, Stonetalon, Wetlands |
| 28–33 | Ashenvale, Stonetalon, Desolace | same as Human | Desolace |
| 31–40 | Hillsbrad, Alterac, Arathi, Stormwind stop, Stranglethorn, Dustwallow, Badlands, Swamp of Sorrows, Stranglethorn again | same | same |
| 40–50 | Thousand Needles, Tanaris, Feralas, Hinterlands, Ironforge stop, Searing Gorge | same | same |
| 50–56 | Un'Goro, Azshara, Felwood, Winterspring, Silithus | same | same |
| 56–60 | Burning Steppes, Western Plaguelands, Eastern Plaguelands | same | same |

Some of these zones were written by hand. The rest are filled in from the quest data by the builder: it adds every solo quest there that's worth doing at your level, including quests picked up in one zone and finished in the next few.

Elite, group, dungeon, profession and raid-attunement quests are left out. The route ends with a "grind to 60" step.

**Travel steps** ("Fly to …") point at that zone's gryphon or hippogryph master, using positions from the data.

**Grind steps:** when questing alone would leave you too low for the next quest, the route builder adds a "Grind to X on mobs nearby" step just before that quest. These steps are skipped automatically if you're already high enough. The builder's level estimate is cautious, so in practice most of them should never appear.

## Use

- **Arrow**: drag it anywhere. Right-click opens the guide. Green means you're facing the right way, red means it's behind you, and "Here" means you've arrived.
- **Nearest objective first**: when several kill/collect objectives are open at once, the arrow points at the closest unfinished one. It re-checks every 2 seconds as you move.
- **Route on/off** (Options > Questing > "Use the CosmiksQL route", or `/cql routing`): with the route off, CosmiksQL suggests no route steps or new quests and the arrow follows **the quests you track yourself**, nearest unfinished objective first, then the turn-in. The guide shows the tracked quest and your other tracked ones. Route-only helpers (auto accept/turn-in of route quests, the route quest highlight) go quiet; everything else works as usual.
- **CosmiksQL friends** (`/cql friends`, or **Friends** on the guide): add people who also have CosmiksQL, by character name (same realm) or from your Battle.net friends in WoW (any realm). They get a request with Accept and Decline. **Share my location** (off by default) sends your zone and spot to accepted friends every few seconds (in a dungeon only its name). Friends who share show as dots in their class colour on the world map and minimap. Click one (or **Go** in the friends window) and the arrow takes you to them by the fastest travel, following them as they move; it lets go when you reach them. Works over hidden addon messages; nothing shows in chat.
- **Quest log cleanup** (`/cql cleanup`, or Options > Leveling > Clean up quest log): a review window of the quests in your log that aren't on the CosmiksQL route (ticked) and route quests you've outleveled (unticked), each with its level and why it's listed. Quests ready to turn in and ones you track start unticked. **Abandon N quests** asks once more (no undo: you lose their progress and quest items), then abandons the ticked ones and tells you how many quest slots are free.
- **Look:** every CosmiksQL window uses the Cosmik style: near-black panels with a neon green (#3fe066) edge and flat buttons that light up green on hover.
- **Guide window**: shows the current step, live objective counts, and the next 3 steps. Its one row of buttons is **Skip**, **Back** (undo a skip), **Find**, **Sync** and **Options**.
- **Options window** (**Options** on the guide, or `/cql options`): tabs down the left, **Leveling**, **Quest tracker**, **Map**, **Combat & group**, **Look & controls**, **Vendors & loot** and **Friends**, each with a few settings and a short line under each saying what it does. Actions are buttons (move the cooldown pop-ups, show an example, open the friends list). It remembers the last tab. A **search box** at the top right finds settings by name or related words ("lag", "gold", "fog", "dps", "taxi"...; the start of a word is enough) and lets you tick them right in the results, which say which tab each is on. Esc closes it.
- **Corpse arrow**: when you release as a ghost, the arrow points at your corpse and the guide says **Ghost: Run back to your corpse**. Once you're alive the arrow goes back to your route (or focus quest).
- **XP tracker** (on by default, `/cql xp`): a line at the top of the guide, e.g. `XP 62% - 12.3k/hr - ~38m to 21 - ~9 quests - Rested 12%`. The rate is for this play session, which survives `/reload` and breaks under 30 minutes; `/cql xp reset` starts a new one. "Quests" is how many more turn-ins at this session's average quest XP.
- **Quest item button** (on by default, `/cql item`): when a quest needs you to use an item (a torch, a bottle to fill), a button with that item appears below the arrow. It follows the arrow's quest first, then any other unfinished quest in your log with a usable item. Click it, or bind a key under **Key Bindings > AddOns > CosmiksQL**. Shift-drag to move it. The game locks action buttons in combat, so the button only changes between fights (it still works during them).
- **Trainer reminder** (on by default, `/cql trainer off`): class trainers have new spells every even level. When you reach one you haven't trained at, the guide shows **Train: new spells since level N** with a **Train** button (or `/cql trainer`) that points the arrow at your nearest class trainer. Opening a class trainer clears it.
- **Private markers** (on by default): raid-style icons on party members that **only you** see. The game's raid markers aren't used, so nobody else in the group sees anything.
  - **Marker bar:** shows while you're in a group (drag to move; `/cql mark` shows or hides it, also when solo). Target someone and click an icon to mark them; click it again to remove it. Right-click an icon to take it off whoever has it; **x** clears all. Each icon goes on one player at a time. Or type `/cql mark star` (or circle, diamond, triangle, moon, square, cross, skull, 1-8, clear).
  - **Where they show:** over the player's friendly nameplate (turn friendly nameplates on with **Shift+V**), and on their party, raid, target and focus frames. In dungeons the game may stop addons touching friendly nameplates; the frames still show the marker.
  - Saved per character, by player, so they're still there after a `/reload`.
- **Cooldown alerts** (on by default; Options > Display, or `/cql cooldowns`; `/cql cooldowns test` shows an example): when a spell or item on your action bars comes off cooldown, its icon pulses in the middle of the screen. Press something that isn't ready and its icon pops up greyed with the time left and a clock sweep. The global cooldown is ignored. If WoW Forever hides cooldown times in combat, the "not ready" pop-up follows the game's own "not ready" error and lets the game's sweep show the time, and the ready pulse works outside combat.
  - **Cooldown row** (on by default, `/cql cooldowns row`; its own switch, separate from the pop-ups): a row of icons for everything on your bars that's on cooldown right now, soonest first, each with a clock sweep and the time left; an icon goes away the moment it's ready. Every cast by you or your pet starts its own timer from the spell's normal cooldown, so icons stay up with their countdown even in combat when the game hides cooldown times (and pet abilities show too); exact numbers from your bars correct it when available. `/cql cooldowns debug` saves what the game reports.
  - **Moving them:** `/cql cooldowns move` (or "Move cooldown pop-ups" in Options) shows the pop-up and the row as placeholders; drag them, then run it again (or untick) to save the spots.
- **Reskin the game's UI** (off by default; Options > Display, or `/cql skin`): the default layout in the CosmiksQL look. Action bars get flat square buttons with a thin dark edge that turns green on hover, the bar art and gryphon end caps go away, and a dark strip sits behind each bar; bag slots and the menu buttons (bottom right) get the same dark squares; nameplates (the names and health bars over heads) get flat health bars with a thin edge (green for friends), lose the thick frame and level box art, and get a bigger area to click on; chat windows get a dark green-edged panel, plain tabs (the selected one green) and a dark typing box; player, target, focus, pet and party frames get flat health and mana bars on a dark green-edged panel, with Blizzard's frame art hidden (names, levels and portraits stay); tooltips become near-black with a green edge. The quest tracker keeps the game's own look. Nothing moves. It's applied outside combat; turning it off needs a `/reload`. `/cql skin debug` lists which frames it found (for fixing anything it misses). More parts (minimap, buffs) are planned.
- **Camera snap-back** (off by default; Options > Display, or `/cql camera`): when you look around by holding left-click, letting go snaps the camera straight back to where it was instead of drifting back slowly. Holding right-click to steer skips it; a plain click snaps back to the same spot, so nothing visibly changes. It uses camera view slot 5 and sets the game's view switching to instant; turning it off puts that setting back.
- **Auction house prices** (on by default; Options > Vendors & loot, or `/cql ah`): addons can only read prices at an auctioneer, so CosmiksQL remembers them. A **CosmiksQL Prices** panel sits beside the auction house: **Scan all prices** (the game allows a full scan about every 15 minutes), progress, and what your bags are worth. Prices you see while browsing are saved too. Item tooltips everywhere show the last price (and the stack's total) and how old it is. Put an item in the sell slot and it suggests a price 1 copper under the cheapest; **Use this price** fills in the boxes, and you click Create Auction. Kept per realm and faction. **Look prices up anywhere** with `/cql prices` (or Options > Vendors & loot > Open price list): type part of an item name, or leave it empty to see your bags with prices, most valuable first. `/cql ah scan`, `/cql ah value`, `/cql ah debug`. Works with both the classic and the newer auction house.
- **Vendors**: grey items are sold and gear is repaired when you open a vendor (`/cql sell`, `/cql repair`; hold **Shift** to skip both once). If you can't afford the repair until the greys are sold, it waits for them.
- **Quest markers on the world map** (on by default, `/cql mapquests` or Options > Display): a yellow **!** at every quest giver you can pick up from, even in areas you haven't explored yet. Done quests and quests already in your log disappear; quests whose earlier quests you haven't done, or that are for another race or class, don't show. A grey **!** means you're a level or two short; quests far below your level are left off. Hover a marker for its quests and levels; click it to point the arrow at the giver. Covers about 2,375 Alliance quests (item-started, holiday and dungeon-only quests aren't included).
  - **Quests in your log:** a yellow **?** where to turn in a finished quest, and small yellow dots at its unfinished objectives. Click either to point the arrow at that quest.
  - **Continent map too:** everything shows on the continent map (smaller, and only quests you can pick up now) as well as on zone maps.
- **Arrow target on the map** (on by default, `/cql maptarget`): a green arrow on the world map and the continent map where the CosmiksQL arrow is pointing, and a green dot at the next travel stop on the way (the flight master or boat you're heading for).
- **Reveal unexplored areas** (on by default; Options > Display, or `/cql reveal`): the world map shows every part of each zone, not only the parts you've been to. Unexplored parts are drawn a little darker. A **Show unexplored** check box in the top-right corner of the world map flips it right there. The map pieces come from the game's own map tables (`dev/tools/build-mapreveal.js`), the same way addons like Leatrix Maps do it. `/cql reveal debug` checks them against what you've explored.
- **Flight ETA** (on by default; Options > Display, or `/cql flight`): on a flight, a bar at the top of the screen shows where you're flying, the time left (a guess marked ~ the first time, the real time after that) and what the arrow will point at when you land.
- **Markers on the minimap** (on by default, `/cql minimap`): the same **!**, **?** and objective dots on the minimap for whatever is in its range, and the green arrow target, which stays on the minimap's edge when it's further away so it points the way. Follows the minimap's zoom and the game's Rotate Minimap setting. Hover and click work as on the world map.
- **Quest mob skulls**: a skull appears above every mob you still need to kill for a quest in your log, whether for a kill objective or because it drops an item you're collecting. It disappears once that objective is done. Only you see it.
  - Needs **enemy nameplates** on (press **V**).
  - **Range:** skulls can only appear on mobs that have a nameplate. CosmiksQL raises the game's nameplate distance (`nameplateMaxDistance`) to 41 yards, or the most your client allows. `/cql farplates` turns this off and puts your old distance back.
- **Focus quests**: click a quest in the quest tracker on the right side of your screen and the arrow takes you to it. Highlighting it, or tracking a quest yourself from the quest log, does the same. The arrow goes to the nearest unfinished objective first, then the turn-in once it's complete. The guide shows **Focus** and the Find button becomes **Route**.
  - Clicking another quest on the tracker switches to that one.
  - **Back to the route:** automatic when the quest is turned in, abandoned or untracked, or its highlight is cleared. You can also press **Route** or type `/cql route`. Your route progress isn't affected.
  - **No mix-ups from new quests:** CosmiksQL turns off the game's "track every quest you accept" setting while it's loaded, so only quests you track yourself, plus the current route quest CosmiksQL tracks for you, land on the tracker. If a quest still gets auto-tracked as you accept it, CosmiksQL untracks it again. `/cql autowatch` puts the game's setting back.
  - **Locations:** route quests use the route's own spots; every other Alliance quest uses the objective and turn-in spots in `Routes/<Flavor>/QuestLocs.lua`.
- **Damage meter**: laid out like the popular meter addons. One class-colored bar per group member, with their spec icon, rank and name on the left and **total (share)** on the right, e.g. `1. Cosmik  45.6K (42.0%)`. During a fight the total counts up live; the share appears when it ends.
  - **Modes:** click the title for the next mode, right-click for the previous one: Damage Done, Healing Done, Absorbs, Damage Taken, Interrupts, Dispels. Classic Era clients without the game's meter data get Damage and Healing only.
  - **Fight:** click **[Current]** to switch to **[Overall]**. **Reset** clears all fights.
  - **Spells:** hover a bar for that player's top spells.
  - **Move and size:** drag the window to move it, drag the bottom-right corner to resize it (more or fewer rows). `/cql lock` locks it along with the arrow and guide.
  - **Where the numbers come from:** on WoW Forever, the game's own meter data (`C_DamageMeter`). During a fight the game hides the exact numbers from addons: the bars and numbers still update live, but the share percentages and spell breakdowns appear once the fight ends. Addons aren't allowed to read the combat log on Forever. On older Classic Era clients without the game's meter data, CosmiksQL reads the combat log itself.
- **Auto quest handling**: accepts and turns in route quests only. When there's a choice of rewards, it lets you pick. Hold **Shift** while talking to an NPC to turn it off for that NPC.

| Command | What it does |
|---|---|
| `/cql` | Show or hide the guide |
| `/cql sync` | Re-read your level and quests, then print a report: your step, quests ready to turn in, and quests not on the route |
| `/cql skip` / `/cql back` | Skip the current step / undo the last skip |
| `/cql arrow` / `/cql lock` / `/cql scale 1.3` | Show/hide, lock, or resize the arrow |
| `/cql auto` | Turn auto accept / turn-in on or off |
| `/cql autoskip` | Turn skipping of outleveled quests on or off (on by default) |
| `/cql fastloot` | Turn instant auto loot on or off (on by default). It needs the game's **Auto Loot** setting; you can hold the auto-loot key to loot normally once |
| `/cql repair` | Turn auto repair on or off (on by default). At any vendor that repairs, all your gear is repaired with your gold and the cost is printed. Hold **Shift** while opening the vendor to skip it once |
| `/cql options` | Open or close the options window |
| `/cql sell` | Turn selling grey items at vendors on or off (on by default) |
| `/cql xp` / `/cql xp reset` | Show or hide the XP tracker / start a new XP session |
| `/cql item` | Turn the quest item button on or off |
| `/cql mark` / `/cql mark star` / `/cql mark clear` | Show or hide the private marker bar / mark your target / remove all your markers |
| `/cql trainer` / `/cql trainer off` | Point the arrow at your nearest class trainer / turn trainer reminders on or off |
| `/cql perf` | How much time and memory CosmiksQL uses, from the game's addon profiler where available (for tracking down lag) |
| `/cql log` | Show your recorded level progress (used to tune the route's level estimates) |
| `/cql highlight` | Turn on or off coloring the current route quest green in the quest tracker on the right (on by default) |
| `/cql focus` | Turn focus quests on or off (on by default) |
| `/cql autowatch` | Turn on or off stopping the game from tracking every quest you accept (on by default). Turning it off puts the game's own setting back |
| `/cql dps` | Show or hide the damage meter |
| `/cql skulls` | Turn quest mob skulls on or off (on by default) |
| `/cql farplates` | Turn on or off raising the nameplate distance so skulls show from further away (on by default) |
| `/cql track` | Turn on or off adding the current route quest to the quest tracker automatically. It's on by default and happens once per step, so a quest you untrack stays untracked |

**Find an NPC:** press **Find** in the guide window, or type `/cql find <name or title>`.
- **Quick picks:** before you type, Find shows buttons for what you need most: Flight Master, Innkeeper, Repair, Auction House, Bank, Class Trainer, Food & Water, Bags, First Aid, plus class extras (Ammo, Pet Food, Stable Master and Pet Trainer for hunters, Reagents for casters, Poisons for rogues). **Click** one and the arrow goes to the nearest; **right-click** to list them all, nearest first.
- **What you can search:** a name, a title or a service: innkeeper, repair, **flight master**, **auction house** (or **ah**), bank, stable, a trainer, a named mob like Hogger. Add a zone to narrow it down: **stormwind flight master**, **ironforge ah**. You get the best name matches first, then the nearest.
- **What you need:** type **ammo** (or arrows, bullets), **food** (or water, drink), **pet food**, **reagents**, **poison**, **bandages**, **mount**, **bags**, **weapons**, **armor**, **pet trainer** or **class trainer**, and you get everyone who sells or does that, nearest first ("Everyone who sells ammo, nearest first (42 found)"). Add a zone here too: **ironforge ammo**, **darkshore food**.
- **Places:** type a zone or a town, e.g. **redridge**, **lakeshire**, **thelsamar** (a few letters are enough). Zones and towns show in green at the top of the list. A zone takes you to its main town: its flight master, or its inn if it has no flight master.
- **What a click does:** the arrow takes you there by the fastest route. The guide window shows **Going to …**, and the Find button becomes **Route**.
- **Getting back:** when you arrive, the arrow returns to your route. You can also press **Route** or type `/cql route`. Your route progress isn't affected either way.

The list covers about 3,500 entries: every NPC friendly to the Alliance, plus rare mobs and named quest targets. It's generated by `dev/tools/build-npcs.js`.

**Fastest travel:** for every step, CosmiksQL works out the quickest way there. It weighs these options:
- walking or riding (faster once you have a mount at 40);
- the flight paths **you** know;
- the boats: Stormwind Harbor ⇄ Auberdine, Menethil ⇄ Theramore, Auberdine ⇄ Rut'theran, Booty Bay ⇄ Ratchet, the Feathermoon ferry, and Forever's one-way loop Menethil → Southshore → Auberdine → Menethil (it tells you when to stay aboard). Classic Era uses its original boats instead;
- the Darnassus ⇄ Rut'theran portal and the Deeprun Tram (Stormwind ⇄ Ironforge).

The arrow points at the first leg, for example "Go to Gryth Thurden (flight master, Ironforge) and fly to Booty Bay". The guide window lists the whole trip under **Travel:**.

**Flight paths:** CosmiksQL learns which ones you know every time you open a flight master's map. It starts with your race's capital.

**Mountain walls:** the Eastern Kingdoms are split into areas you can actually walk between: the south (Stormwind, Elwynn, Westfall, Redridge, Duskwood, Stranglethorn, Burning Steppes, Swamp of Sorrows, Blasted Lands), the north (Ironforge, Dun Morogh, Loch Modan, Wetlands, Badlands, Arathi, Hillsbrad and on to the Plaguelands) and Searing Gorge. Going from one to another always uses a flight, the Deeprun Tram or a boat, never a walk straight through the mountains. If no known way exists (Searing Gorge before you have its flight path), the arrow falls back to the straight line.

**What the planner can't see:** inside an area, walking legs are straight lines with a detour allowance; it doesn't know about individual hills or passes. The Riverglades boat (Steamwheedle Port ⇄ Powderfuse Port) isn't used yet.
| `/cql here` | Print your map ID and coordinates |
| `/cql reset` | Clear all skips |

## How "what's next" is decided

1. The current step is **the first step on the route that isn't done yet**. Done means:
   - an accepted quest is in your log or turned in
   - a "complete" step's objectives are finished
   - a turned-in quest is flagged by the game
   - a grind step's level is reached
   - a goto step is reached, or the step after it is done
2. **Outleveled quests drop out.** Quest XP falls once you're 6+ levels above a quest, so the addon skips those quests automatically, along with all their steps. It still keeps a low quest if:
   - it's already in your log (it always gets finished and turned in), or
   - it unlocks a later quest that's still worth doing. For example, at level 14 *The Fargodeep Mine* (level 7) stays because it leads to the level 10 Jasperlode chain.

   A fresh level 14 character therefore skips Northshire and starts at the first quest still worth its time. The sync report says how many quests were skipped. `/cql autoskip` turns this off.
3. If that step is one of several "complete" steps in a row, the **nearest** unfinished one is chosen instead.
4. The route order is written by hand. The build tool checks it against real quest data (see below).

## Editing routes (dev/)

Routes aren't written as Lua by hand. You write them as a quest order in `dev/routes/*.js`:

```js
F(352, "Stormwind"),                         // go to a flight master (NPC id) and fly
A(7, "Kobold Camp Cleanup"),                 // accept
C(7, "Kobold Camp Cleanup", { note: "..." }), // complete objectives
T(7, "Kobold Camp Cleanup"),                 // turn in
G("Fly to Stormwind", 56.6, 52.6),           // go to a spot
L(20),                                       // grind to level 20
```

Then build:

```
cd dev
npm install fengari@0.1.4
node tools/convert-db.js forever
node tools/convert-db.js classic
node tools/build-routes.js forever
node tools/build-routes.js classic
node run.js ..
```

`convert-db.js` needs the Questie data files in `dev/.cache/`. The handoff file explains where they come from.

`build-routes.js` does three things:
- **Fills in locations from data:** every NPC location and objective area comes from the Questie data, with the densest mob or loot cluster picked for objectives.
- **Simulates the run:** it checks quest prerequisites, race limits, level requirements, the 20-quest log cap, and that each quest is completed before it's turned in.
- **Estimates your level along the way:** it uses real quest XP plus estimated kill XP. The result is written to `dev/reports/<flavor>-<path>.txt`.

If the build prints any `ERROR` lines, fix the route before shipping.

**Auto-fill:** a zone section with `fill: {}` also picks up that zone's remaining solo quests. A quest qualifies when:
- its giver is in that zone and it's within a few levels of you;
- its objectives and turn-in are in that zone or in one of the next 3 zones on the route.

The builder adds them in waves: pick up, objectives nearest-first, turn in, then repeat for chain follow-ups. Parts that belong to a later zone are queued for it, and your quest log is kept under 20. From level 45 up it also takes quests up to 3 levels above you, with a short grind step first, because unlocking a zone's quests beats grinding at the end.

`node tools/chain-gaps.js ../Routes/Forever/Human.lua 44 56` ranks the unused quest chains in a level range by XP, so you can see what's worth adding by hand.

`node tools/build-questmobs.js forever` (and `classic`) regenerates the creature list for the quest mob skulls. `node tools/build-questlocs.js forever` (and `classic`) regenerates the quest locations used by focus quests.

`dev/routes/fillzones.js` has the zones that are entirely auto-filled. Each one only sets where you arrive and how you leave.

`node tools/check-quests.js <ids>` (or `--zone <areaId> --min 40 --max 60`) shows whether the data has locations for a quest.

## Fast auto-loot
When the game's Auto Loot is on, CosmiksQL loots everything the moment you open a corpse, and the loot window never appears. If something can't be looted, the normal loot window opens so nothing is lost. That includes full bags and bind-on-pickup confirmations.

## Calibrating the level estimates
CosmiksQL records your level and XP each time you enter a new route section and at every level-up. The data is stored per character in SavedVariables.

After playing for a while, log out or `/reload` so the game saves the data, then run this from `dev/`:

```
node tools/calibrate.js
```

The tool does four things:
1. Finds every character's SavedVariables in the WoW Forever folder.
2. Compares your real level entering each zone with the builder's estimate.
3. Finds the kill-XP multiplier that makes them match.
4. Writes that multiplier to `dev/calibration.json`.

Then rebuild the routes. The grind steps and auto-fill level windows will follow your real pace.

## Credits

Quest, NPC, object and quest-XP data comes from [Questie](https://github.com/Questie/Questie) / [QuestieDB](https://github.com/Questie/QuestieDB). Check their license terms before publishing this addon publicly.
