-- CosmiksQL tests against the mocked WoW API in mock.lua. Run with: node run.js ..
local fails = 0
local function check(cond, msg)
    if cond then print("PASS " .. msg) else fails = fails + 1; print("FAIL " .. msg) end
end
local function settle() for _ = 1, 3 do RunTimers() end end

local function LoadAddon()
    local ns = {}
    for _, f in ipairs(FILES) do
        local chunk, err = load(SRC[f], "@" .. f)
        assert(chunk, err)
        chunk("CosmiksQL", ns)
    end
    return ns
end

-- A small extra route for engine behaviour, only for the "Tester" race.
local function AddTestRoute(ns)
    ns:RegisterRoute({
        id = "test", name = "Test", faction = "Alliance", races = { Tester = true }, order = 1, map = 1429,
        steps = {
            { type = "accept", qid = 9001, quest = "Near", npc = "A", x = 50, y = 50 },
            { type = "accept", qid = 9002, quest = "Far", npc = "A", x = 50, y = 50 },
            { type = "complete", qid = 9001, quest = "Near", x = 40, y = 40 },
            { type = "complete", qid = 9002, quest = "Far", x = 60, y = 60 },
            { type = "turnin", qid = 9001, quest = "Near", npc = "A", x = 50, y = 50 },
            { type = "turnin", qid = 9002, quest = "Far", npc = "A", x = 50, y = 50 },
            { type = "goto", text = "Walk to the bridge", x = 30, y = 30 },
            { type = "turnin", qid = 9003, quest = "After bridge", npc = "B", x = 20, y = 20 },
            { type = "grind", level = 6, x = 20, y = 20 },
        },
    })
end

------------------------------------------------------------------ real routes (legacy quest API)
local ns = LoadAddon()
AddTestRoute(ns)
local function cur() return ns.Engine:Current() end

Fire("ADDON_LOADED", "CosmiksQL")
Fire("PLAYER_LOGIN")
settle()
local human = #ns.Engine.steps
check(human > 700, "human 1-60 route built (" .. human .. " steps)")
check(cur().type == "accept" and cur().qid == 783, "fresh human starts at Accept A Threat Within")
check(PRINTED[#PRINTED]:find("step 1/" .. human), "login prints sync line: " .. PRINTED[#PRINTED])

local last = ns.Engine.steps[human]
check(last.type == "grind" and last.level == 60, "human route ends with the level 60 gate")
local maps = {}
for _, s in ipairs(ns.Engine.steps) do maps[s.map] = true end
check(maps[1429] and maps[1436] and maps[1433] and maps[1453], "human route spans Elwynn, Westfall, Redridge and Stormwind")
check(maps[1431] and maps[1437] and maps[1424] and maps[1434] and maps[1445] and maps[1418],
    "human 20-40 covers Duskwood, Wetlands, Hillsbrad, Stranglethorn, Dustwallow and Badlands")
check(maps[1446] and maps[1444] and maps[1449] and maps[1448] and maps[1452] and maps[1428] and maps[1422] and maps[1423],
    "human 40-60 covers Tanaris, Feralas, Un'Goro, Felwood, Winterspring, Burning Steppes and both Plaguelands")

for _, race in ipairs({ "Dwarf", "Gnome", "NightElf" }) do
    RACE = race
    ns.Engine:Build(); ns:Refresh()
    check(#ns.Engine.steps > 700 and ns.Engine.steps[#ns.Engine.steps].level == 60, race .. " gets a 1-60 route (" .. #ns.Engine.steps .. " steps)")
end
RACE = "NightElf"; ns.Engine:Build()
local ashen = false
for _, s in ipairs(ns.Engine.steps) do if s.map == 1440 then ashen = true end end
check(ashen, "Night Elf 20-40 opens in Ashenvale")
RACE = "Human"; ns.Engine:Build(); ns:Refresh()

-- Arrow direction
local arrow = CosmiksQLArrow
PLAYER = { x = 0.40, y = 0.429 }; FACING = 0
arrow.scripts.OnUpdate(arrow, 0.05)
check(math.abs(arrow.tex.rot + math.pi / 2) < 0.01, "target due east, facing north -> arrow turned 90 degrees right")
check(arrow.dist.text == "246 yd", "distance in yards: " .. arrow.dist.text)
FACING = -math.pi / 2
arrow.scripts.OnUpdate(arrow, 0.05)
check(math.abs(arrow.tex.rot) < 0.01, "facing the target -> arrow straight up")
FACING = math.pi / 2
arrow.scripts.OnUpdate(arrow, 0.05)
check(math.abs(math.abs(arrow.tex.rot) - math.pi) < 0.01, "facing away -> arrow points down")
PLAYER = { x = 0.482, y = 0.43 }
arrow.scripts.OnUpdate(arrow, 0.05)
check(arrow.dist.text:find("Here"), "standing at the NPC shows Here")
GetPlayerFacing = function() error("secret value") end
arrow.scripts.OnUpdate(arrow, 0.05)
check(true, "a failing GetPlayerFacing doesn't break the arrow")
GetPlayerFacing = function() return FACING end

-- Progressing through quests
LOG = { { id = 783, title = "A Threat Within", complete = true } }
Fire("QUEST_ACCEPTED"); settle()
check(cur().type == "turnin" and cur().qid == 783, "after pickup -> Turn in A Threat Within")

-- Auto-track the current quest (once per step)
WATCH_CALLS = {}
ns.Highlight:Tick()
check(#WATCH_CALLS == 1 and WATCH_CALLS[1] == 2, "current quest gets added to the quest tracker")
WATCHED = {}; ns.Highlight:Tick()
check(#WATCH_CALLS == 1, "if you untrack it yourself, it isn't re-added for the same step")

-- Quest tracker highlight
local isGreen = function(fs) return fs.color[1] == 0.25 and fs.color[2] == 1 end
TRACKER_LINES = { FS("[1] A Threat Within"), FS("- Speak with Marshal McBride"), FS("[5] Some Other Quest") }
ns.Highlight:Tick()
check(isGreen(TRACKER_LINES[1]), "current quest's title is green in the tracker")
check(not isGreen(TRACKER_LINES[2]) and not isGreen(TRACKER_LINES[3]), "other tracker lines keep their colors")
TRACKER_LINES[1].color = { 1, 0.82, 0 } -- the tracker redraws and resets the color
ns.Highlight:Tick()
check(isGreen(TRACKER_LINES[1]), "green is re-applied after the tracker redraws")
SlashCmdList.COSMIKSQL("highlight")
check(not isGreen(TRACKER_LINES[1]) and TRACKER_LINES[1].color[2] == 0.82, "/cql highlight off restores the original color")
SlashCmdList.COSMIKSQL("highlight")
check(isGreen(TRACKER_LINES[1]), "/cql highlight on colors it again")
local threatLine = TRACKER_LINES[1]
LOG = {}; Fire("QUEST_TURNED_IN", 783); settle()
check(cur().type == "accept" and cur().qid == 7, "after turn-in -> Accept Kobold Camp Cleanup")
ns.Highlight:Tick()
check(not isGreen(threatLine) and threatLine.color[2] == 0.82, "when the step moves on, the old quest's color is restored")
TRACKER_LINES = {}

-- Automation
GOSSIP_AVAILABLE = { { questID = 9999 }, { questID = 7 } }
Fire("GOSSIP_SHOW")
check(SELECTED[#SELECTED] == "avail:7", "gossip picks only the route quest")
DIALOG_QUEST = 9999; SELECTED = {}; Fire("QUEST_DETAIL")
check(#SELECTED == 0, "does not accept an off-route quest")
DIALOG_QUEST = 7; Fire("QUEST_DETAIL")
check(SELECTED[1] == "accept:7", "accepts a route quest")
CHOICES = 2; SELECTED = {}; Fire("QUEST_COMPLETE")
check(#SELECTED == 0, "does not pick between multiple rewards")
CHOICES = 1; Fire("QUEST_COMPLETE")
check(SELECTED[1] == "reward:1", "takes a single reward")

-- Fast auto-loot
check(not LootFrame.registered.LOOT_OPENED, "fast loot takes over the loot window's LOOT_OPENED")
AUTOLOOT = true; LOOT = { { name = "Wolf Meat" }, { name = "Copper" } }; LOOTED = {}; LOOTFRAME_SHOWN = 0
Fire("LOOT_READY"); Fire("LOOT_OPENED"); settle()
check(#LOOTED == 2 and LOOTFRAME_SHOWN == 0, "auto loot on: everything looted, no loot window")
Fire("LOOT_CLOSED")
LOOT = { { name = "Big Sword", stuck = true } }; LOOTED = {}
Fire("LOOT_READY"); Fire("LOOT_OPENED"); settle()
check(LOOTFRAME_SHOWN == 1, "something left (bags full): the normal loot window opens")
Fire("LOOT_CLOSED")
AUTOLOOT = false; LOOT = { { name = "Linen Cloth" } }; LOOTED = {}; LOOTFRAME_SHOWN = 0
Fire("LOOT_READY"); Fire("LOOT_OPENED"); settle()
check(#LOOTED == 0 and LOOTFRAME_SHOWN == 1, "auto loot off: normal loot window, nothing taken")
Fire("LOOT_CLOSED")
AUTOLOOT = true; ns.db.fastLoot = false; LOOT = { { name = "Linen Cloth" } }; LOOTFRAME_SHOWN = 0
Fire("LOOT_READY"); Fire("LOOT_OPENED"); settle()
check(#LOOTED == 0 and LOOTFRAME_SHOWN == 1, "/cql fastloot off: normal loot window")
Fire("LOOT_CLOSED"); ns.db.fastLoot = true; LOOT = {}

-- Auto repair
MERCHANT_REPAIR, REPAIR_COST, MONEY, REPAIRED = false, 1234, 50000, 0
Fire("MERCHANT_SHOW")
check(REPAIRED == 0, "auto repair: a vendor that can't repair is left alone")
MERCHANT_REPAIR = true; SHIFT = true; Fire("MERCHANT_SHOW"); SHIFT = false
check(REPAIRED == 0, "auto repair: holding Shift skips it")
Fire("MERCHANT_SHOW")
check(REPAIRED == 1 and MONEY == 50000 - 1234, "auto repair: repairs all at a repair vendor")
Fire("MERCHANT_SHOW")
check(REPAIRED == 1, "auto repair: nothing to repair, nothing happens")
REPAIR_COST, MONEY = 9000, 100; Fire("MERCHANT_SHOW")
check(REPAIRED == 1 and PRINTED[#PRINTED]:find("Not enough gold"), "auto repair: too little gold prints a warning")
REPAIR_COST, MONEY = 500, 50000; SlashCmdList.COSMIKSQL("repair"); Fire("MERCHANT_SHOW")
check(REPAIRED == 1 and ns.db.autoRepair == false, "/cql repair turns it off")
SlashCmdList.COSMIKSQL("repair"); Fire("MERCHANT_SHOW")
check(REPAIRED == 2, "/cql repair turns it back on")
MERCHANT_REPAIR = false

-- Travel planner
local function plan(race, pmap, px, py, smap, sx, sy)
    RACE = race; PLAYER_MAP = pmap; PLAYER = { x = px / 100, y = py / 100 }; ns.Travel.cache = nil
    return ns.Travel:Hop({ map = smap, x = sx, y = sy })
end
wipe(ns.char.flights)
-- Elwynn -> Stranglethorn, knowing only Stormwind: no flight to use, so it rides straight there.
local h = plan("Human", 1429, 48, 43, 1434, 35, 10)
check(h == nil, "flight path to the destination unknown: arrow goes straight")
-- After learning Booty Bay from the flight map, it flies.
TAXI = { { "Stormwind, Elwynn", "CURRENT" }, { "Booty Bay, Stranglethorn", "REACHABLE" }, { "Auberdine, Darkshore", "NONE" } }
PLAYER_MAP = 1453; PLAYER = { x = 0.71, y = 0.725 }
Fire("TAXIMAP_OPENED")
check(ns.char.flights[352] and ns.char.flights[2859] and not ns.char.flights[3841], "flight map teaches Stormwind and Booty Bay, not unreachable Auberdine")
h, trip = plan("Human", 1429, 48, 43, 1434, 35, 10)
check(h and h.map == 1453 and h.text:find("fly to Booty Bay"), "Elwynn -> Stranglethorn: go to the Stormwind gryphon master and fly to Booty Bay")
-- Short trips stay on foot.
h = plan("Human", 1429, 48, 43, 1429, 42, 66)
check(h == nil, "a short trip in the same zone: straight arrow, no flight")
-- Teldrassil: portal down, then the boat (Night Elf knows only Rut'theran).
wipe(ns.char.flights)
h, trip = plan("NightElf", 1438, 56, 58.7, 1439, 46, 38)
check(h and h.map == 1457 and h.text:find("portal"), "Dolanaar -> Darkshore: first the Darnassus portal")
check(trip and #trip >= 2 and trip[2].text:find("boat to Auberdine"), "...then the boat from Rut'theran to Auberdine")
h = plan("NightElf", 1438, 55, 95, 1439, 46, 38)
check(h and h.text:find("boat to Auberdine"), "in Rut'theran -> walk to the pier and take the boat")
h = plan("NightElf", 1438, 55, 95, 1438, 56, 60)
check(h and h.text:find("portal"), "in Rut'theran, step on top of Teldrassil -> portal up")
-- Other continent: boat from Menethil.
wipe(ns.char.flights)
h = plan("Human", 1437, 9, 60, 1439, 46, 38)
check(h and h.text:find("boat to Auberdine"), "Wetlands -> Darkshore: boat from Menethil to Auberdine")
check(h and h.text:find("north pier in Menethil"), "the Auberdine boat leaves from Menethil's north pier")
check(h and h.text:find("Southshore") and h.text:find("stay aboard"), "Menethil -> Auberdine is the one-way loop via Southshore: stay aboard")
h = plan("Human", 1439, 36, 45, 1437, 10, 60)
check(h and h.text:find("boat to Menethil Harbor") and not h.text:find("Southshore"), "Auberdine -> Menethil is the loop's first stop, direct")
-- Auberdine -> Stormwind: Forever's direct boat from its own pier (30.5, 40.9), not the Menethil loop.
wipe(ns.char.flights)
h = plan("Human", 1439, 36, 45, 1453, 50, 50)
check(h and h.text:find("boat to Stormwind") and h.x == 30.5 and h.y == 40.9, "Auberdine -> Stormwind: the Stormwind boat's own pier")
h = plan("NightElf", 1453, 50, 50, 1439, 36, 45)
check(h and h.text:find("southernmost dock in Stormwind Harbor") and h.text:find("boat to Auberdine"), "Stormwind -> Darkshore: harbor boat to Auberdine")
-- Deeprun Tram: Stormwind -> Ironforge without the Ironforge flight path.
wipe(ns.char.flights)
h = plan("Human", 1453, 50, 50, 1455, 40, 40)
check(h and h.text:find("Deeprun Tram in the Dwarven District") and h.text:find("take the Deeprun Tram to Ironforge"), "Stormwind -> Ironforge: the Deeprun Tram")
-- Feathermoon is on an island: the ferry, never a walk across the sea.
h = plan("Human", 1444, 50, 50, 1444, 30, 45)
check(h and h.text:find("ferry dock on the Forgotten Coast") and h.text:find("boat to Feathermoon"), "Feralas mainland -> Feathermoon: the ferry")
h = plan("Human", 1444, 30, 45, 1444, 60, 60)
check(h and h.text:find("Feathermoon ferry dock") and h.text:find("boat to the Forgotten Coast"), "Feathermoon -> mainland: the ferry back")
-- The loop's Southshore stop: Menethil -> Southshore is the next stop.
h = plan("Human", 1437, 9, 60, 1424, 50, 60)
check(h and h.text:find("north pier in Menethil") and h.text:find("boat to Southshore") and not h.text:find("stay aboard"), "Menethil -> Hillsbrad: the loop's next stop, Southshore")
h = plan("Human", 1437, 9, 60, 1445, 66, 49)
check(h and h.text:find("south pier in Menethil") and h.text:find("boat to Theramore") and h.x == 5.3 and h.y == 63.1,
    "the Theramore boat leaves from Menethil's south pier (5.3, 63.1, Adam Lind)")
-- The arrow shows the first leg.
RACE = "NightElf"; PLAYER_MAP = 1438; PLAYER = { x = 0.56, y = 0.587 }; ns.Travel.cache = nil
ns.Arrow:SetStep({ map = 1439, x = 46, y = 38, key = "t", type = "complete", quest = "Bashal'Aran" })
arrow.scripts.OnUpdate(arrow, 0.05)
check(arrow.label.text:find("portal"), "arrow label tells you to take the portal")
RACE = "Human"; PLAYER_MAP = 1429; PLAYER = { x = 0.48, y = 0.43 }; wipe(ns.char.flights); TAXI = {}; ns.Travel.cache = nil
ns:Refresh()

-- NPC search
local r = ns.Search:Find("gryth")
check(r[1] and r[1].e[1] == "Gryth Thurden", "search 'gryth' finds Gryth Thurden first")
r = ns.Search:Find("hogger")
check(r[1] and r[1].e[1] == "Hogger" and r[1].e[2] == "Quest target", "search finds named quest targets like Hogger")
r = ns.Search:Find("innkeeper", 50)
local farley = false
for _, h in ipairs(r) do if h.e[1] == "Innkeeper Farley" then farley = true end end
check(#r > 5 and farley, "search by title 'innkeeper' lists innkeepers (" .. #r .. ")")
check(#ns.Search:Find("x") == 0, "one letter: no results yet")
-- Services and zones: "flight master" finds gryphon masters, a zone narrows it down.
local function has(res, name) for _, h in ipairs(res) do if h.e[1] == name then return true end end end
r = ns.Search:Find("flight master", 50)
check(has(r, "Dungar Longdrink") and has(r, "Gryth Thurden"), "search 'flight master' lists the gryphon masters (Dungar Longdrink, Gryth Thurden)")
r = ns.Search:Find("stormwind flight master", 50)
check(r[1] and r[1].e[1] == "Dungar Longdrink" and not has(r, "Gryth Thurden"), "search 'stormwind flight master' finds Dungar Longdrink only")
r = ns.Search:Find("auction house", 50)
check(has(r, "Auctioneer Chilton") and has(r, "Auctioneer Buckler"), "search 'auction house' lists auctioneers (Stormwind, Ironforge)")
r = ns.Search:Find("stormwind ah", 50)
check(#r >= 1 and has(r, "Auctioneer Chilton") and not has(r, "Auctioneer Buckler"), "search 'stormwind ah' finds the Stormwind auction house")
check(has(ns.Search:Find("bank", 50), "Olivia Burnside"), "search 'bank' lists bankers")
check(not has(ns.Search:Find("elwynn ah", 50), "Sarah Raycroft"), "multi-word search matches word starts only ('ah' is not 'Sarah')")
-- Open the window, type, click the top result: the arrow goes to that NPC.
ns.Search:Open("farley")
local search = CosmiksQLSearch
check(search.rows[1].entry and search.rows[1].entry[1] == "Innkeeper Farley", "Find window lists Innkeeper Farley for 'farley'")
search.rows[1].scripts.OnClick(search.rows[1])
check(ns.manual and ns.manual.npc == "Innkeeper Farley" and arrow.label.text ~= nil, "clicking a result points the arrow at that NPC")
arrow.scripts.OnUpdate(arrow, 0.05)
check(arrow.label.text:find("Farley"), "arrow label shows the NPC")
check(CosmiksQLGuide.current.text:find("Going to") and CosmiksQLGuide.find.text == "Route", "guide shows 'Going to' and the Route button")
-- Walking up to the NPC goes back to the route.
PLAYER = { x = 0.438, y = 0.658 }
arrow.scripts.OnUpdate(arrow, 0.05); settle()
check(ns.manual == nil and CosmiksQLGuide.find.text == "Find", "arriving at the NPC returns the arrow to the route")
-- /cql route also goes back.
ns:GoTo("Hogger", "Quest target", 1429, 26.3, 91.2)
SlashCmdList.COSMIKSQL("route")
check(ns.manual == nil, "/cql route goes back to the route")
SlashCmdList.COSMIKSQL("find gryth")
check(search.rows[1].entry and search.rows[1].entry[1] == "Gryth Thurden", "/cql find gryth opens the search with results")
search:Hide()
PLAYER = { x = 0.48, y = 0.43 }; ns:Refresh()

-- The guide has one row of actions; every on/off setting is in the Options window.
local guide = CosmiksQLGuide
local function click(b) b.scripts.OnClick(b) end
local opt = ns.Options.rows
check(guide.options and guide.options.text == "Options" and not CosmiksQLOptions.shown, "guide has an Options button; the window starts closed")
click(guide.options)
check(CosmiksQLOptions.shown, "Options button opens the options window")
SlashCmdList.COSMIKSQL("options")
check(not CosmiksQLOptions.shown, "/cql options closes it again")
check(opt.loot.on, "Instant loot starts on")
click(opt.loot)
check(ns.db.fastLoot == false and not opt.loot.on, "Instant loot row turns fast loot off")
click(opt.loot)
check(ns.db.fastLoot == true and opt.loot.on, "...and back on")
click(opt.arrow)
check(ns.db.arrow.shown == false and not CosmiksQLArrow.shown and not opt.arrow.on, "Show the arrow row hides the arrow")
click(opt.arrow)
check(ns.db.arrow.shown and CosmiksQLArrow.shown and opt.arrow.on, "...and shows it again")
click(opt.quests)
check(ns.db.auto.accept == false and ns.db.auto.turnin == false and not opt.quests.on, "Auto accept row turns auto accept/turn-in off")
SlashCmdList.COSMIKSQL("auto")
check(ns.db.auto.accept and opt.quests.on, "/cql auto turns it back on and updates the options window")
for _, key in ipairs({ "autoskip", "focus", "autowatch", "track", "highlight", "item", "trainer", "xp", "skulls", "farplates",
    "lock", "repair", "sell", "marks", "camera", "mapquests", "maptarget", "minimap", "skin", "cooldowns", "cdbar", "reveal", "flight", "route", "ah" }) do
    local r = opt[key]
    local before = r and r.on
    if r then click(r) end
    local flipped = r and r.on ~= before
    if r then click(r) end
    check(flipped and r.on == before, "options: '" .. (r and r.name or key) .. "' toggles and toggles back")
end

-- Quest mob skulls on nameplates
local skulls = ns.QuestMobs
check(ns.QuestMobData[6] and ns.QuestMobData[6][1] == 7, "quest mob data: Kobold Vermin (6) is wanted by Kobold Camp Cleanup (7)")
check(ns.QuestMobData[478] and ns.QuestMobData[478][2] == "Painted Gnoll Armband", "quest mob data: Riverpaw Outrunner drops the gnoll armbands")
local savedLog = LOG
LOG = { { id = 7, title = "Kobold Camp Cleanup", complete = false } }
ns:Refresh()
local MOBNAMES = { [6] = "Kobold Vermin", [299] = "Young Wolf", [257] = "Kobold Worker" }
local function plate(unit, npc)
    PLATES[unit] = CreateFrame("Frame")
    GUIDS[unit] = npc and ("Creature-0-4170-0-12-" .. npc .. "-0000ABCDEF") or "Player-4170-00ABCDEF"
    NAMES[unit] = npc and MOBNAMES[npc] or "Somebody"
    Fire("NAME_PLATE_UNIT_ADDED", unit)
    return PLATES[unit]
end
local vermin, wolf, player = plate("nameplate1", 6), plate("nameplate2", 299), plate("nameplate3")
check(skulls.icons[vermin] and skulls.icons[vermin].shown, "skull shows over a mob a quest in your log needs")
check(not (skulls.icons[wolf] and skulls.icons[wolf].shown), "no skull over a mob for a quest you don't have")
check(not skulls.icons[player], "no skull over players")

-- Objective lines decide: done objective -> no skull, even while the quest's other objectives aren't.
ns.Quests.log[7].objectives = { { text = "Kobold Vermin slain: 10/10", done = true }, { text = "Other: 1/5", done = false } }
skulls:UpdateAll()
check(not skulls.icons[vermin].shown, "skull goes away once that mob's objective is done")
ns.Quests.log[7].objectives = { { text = "Kobold Vermin slain: 4/10", done = false } }
skulls:UpdateAll()
check(skulls.icons[vermin].shown, "skull is back while the objective is unfinished")
click(opt.skulls)
check(ns.db.questMobs == false and not skulls.icons[vermin].shown and not opt.skulls.on, "Skulls option hides them")
SlashCmdList.COSMIKSQL("skulls")
check(ns.db.questMobs and skulls.icons[vermin].shown and opt.skulls.on, "/cql skulls shows them again")
LOG[1].complete = true
ns:Refresh()
check(not skulls.icons[vermin].shown, "skull goes away when the quest is complete")
Fire("NAME_PLATE_UNIT_REMOVED", "nameplate1")
check(skulls.units.nameplate1 == nil, "removed nameplates are forgotten")
-- Far nameplates: raised at login, original put back when turned off.
check(CVARS.nameplateMaxDistance == "41" and ns.db.plateRangeOrig == 20, "far nameplates: distance raised from 20 to 41 at login")
SlashCmdList.COSMIKSQL("farplates")
check(CVARS.nameplateMaxDistance == "20" and ns.db.plateRangeOrig == nil, "/cql farplates off puts the original 20 back")
COMBAT = true
SlashCmdList.COSMIKSQL("farplates")
check(CVARS.nameplateMaxDistance == "20" and skulls.rangePending, "far nameplates wait for combat to end")
COMBAT = false
Fire("PLAYER_REGEN_ENABLED")
check(CVARS.nameplateMaxDistance == "41", "far nameplates apply once combat ends")
LOG = savedLog; PLATES, GUIDS = {}, {}
ns:Refresh()

-- Progress log (for calibrating the route's level estimates)
local prog = ns.char.progress
check(#prog >= 1 and prog[1].ev == "section" and prog[1].route == "human_northshire", "progress log records the first route section")
local before = #prog
Fire("PLAYER_LEVEL_UP", 2); settle()
check(#prog == before + 1 and prog[#prog].ev == "level" and prog[#prog].lvl == 2, "progress log records level-ups")
ns.pendingLevel = nil

-- Mid-route sync: a character who did quests without the addon
COMPLETED = { [783] = true, [7] = true, [5261] = true, [33] = true, [15] = true }
LOG = { { id = 21, title = "Skirmish at Echo Ridge", complete = false },
        { id = 18, title = "Brotherhood of Thieves", complete = true },
        { id = 5000, title = "Some Random Quest", complete = false } }
ns:Refresh()
check(cur().type == "accept" and cur().qid == 3903, "sync finds the first missing step (Accept Milly Osworth)")
PRINTED = {}
ns.Engine:Report(false)
local all = table.concat(PRINTED, "\n")
check(all:find("Ready to turn in") and all:find("Brotherhood"), "report lists ready turn-ins")
check(all:find("Some Random Quest"), "report flags off-route quests")

ns.Engine:Skip()
check(cur().type == "accept" and cur().qid == 3904, "skipping a pickup drops that quest's later steps")
ns.Engine:Unskip()
check(cur().qid == 3903, "back restores the skipped step")

-- Collapsed headers (legacy API)
local realTitle = GetQuestLogTitle
local expanded = false
GetQuestLogTitle = function(i) if i == 1 then return "Elwynn Forest", 0, nil, true, not expanded end return realTitle(i) end
ExpandQuestHeader = function() expanded = true end
ns:Refresh()
check(ns.Quests.log[21] ~= nil, "quests under a collapsed header are still read")
GetQuestLogTitle = realTitle

------------------------------------------------------------------ outleveled quests
-- A level 14 Human who never quested: Northshire and low Elwynn quests aren't worth it.
COMPLETED = {}; LOG = {}; LEVEL = 14; ns.pendingLevel = nil
wipe(ns.char.skipped); wipe(ns.char.skippedQuests); wipe(ns.char.skipOrder); wipe(ns.char.reached)
wipe(ns.char.turnedIn)
ns:Refresh()
local s14 = cur()
check(s14.type == "accept" and s14.qid == 62,
    "level 14 skips Northshire and lands on The Fargodeep Mine (level 7, kept because it unlocks the level 10 Jasperlode chain)")
check(ns.Engine:Outleveled(47), "Gold Dust Exchange (level 7, unlocks nothing) is skipped at 14")
check(ns.Engine:Outleveled(783), "A Threat Within (level 1) is outleveled at 14")
check(not ns.Engine:Outleveled(109), "Report to Gryan Stoutmantle (level 10) is still worth it at 14")
PRINTED = {}; ns.Engine:Report(true)
check(table.concat(PRINTED, "\n"):find("Skipped %d+ quests too low"), "sync report says how many quests were skipped for level")

LOG = { { id = 7, title = "Kobold Camp Cleanup", complete = false } }
ns:Refresh()
check(cur().type == "complete" and cur().qid == 7, "a quest already in your log is never skipped, however low")
LOG = {}

GOSSIP_AVAILABLE = { { questID = 783 } }; SELECTED = {}
Fire("GOSSIP_SHOW")
check(#SELECTED == 0, "auto-accept leaves outleveled quests alone")

ns.db.autoSkip = false; ns:Refresh()
check(cur().qid == 783, "with /cql autoskip off, the route starts from the beginning again")
ns.db.autoSkip = true; LEVEL = 1; ns:Refresh()

-- A low quest that unlocks a high one stays on the route.
ns:RegisterRoute({
    id = "chain", name = "Chain", faction = "Alliance", races = { Chainer = true }, order = 1, map = 1429,
    steps = {
        { type = "accept", qid = 9101, quest = "Old Errand", ql = 1, unlocks = { 9102 }, x = 50, y = 50 },
        { type = "turnin", qid = 9101, quest = "Old Errand", ql = 1, x = 50, y = 50 },
        { type = "accept", qid = 9102, quest = "Big Payoff", ql = 20, x = 50, y = 50 },
        { type = "turnin", qid = 9102, quest = "Big Payoff", ql = 20, x = 50, y = 50 },
    },
})
RACE = "Chainer"; LEVEL = 15; COMPLETED = {}; LOG = {}
ns.Engine:Build(); ns:Refresh()
check(cur().qid == 9101 and not ns.Engine:Outleveled(9101), "outleveled quest is kept when it unlocks one still worth doing")
COMPLETED[9102] = true; ns:Refresh()
check(ns.Engine:Outleveled(9101), "once the payoff quest is done, the old prerequisite is dropped")
RACE = "Human"; LEVEL = 1; COMPLETED = {}; LOG = {}
ns.Engine:Build(); ns:Refresh()

------------------------------------------------------------------ engine behaviour on the test route
RACE = "Tester"; COMPLETED = {}; LOG = {}; wipe(ns.char.reached); LEVEL = 5
ns.Engine:Build(); ns:Refresh()
LOG = { { id = 9001, title = "Near", complete = false }, { id = 9002, title = "Far", complete = false } }
PLAYER = { x = 0.59, y = 0.59 }
ns:Refresh()
check(cur().qid == 9002, "two open objectives: arrow picks the closer one (Far)")
PLAYER = { x = 0.41, y = 0.41 }
for _ = 1, 40 do arrow.scripts.OnUpdate(arrow, 0.05) end
check(cur().qid == 9001, "walking toward the other objective switches the pick (Near)")
LOG[1].complete = true; ns:Refresh()
check(cur().qid == 9002, "finished objective drops out of the pick")

LOG = { { id = 9003, title = "After bridge", complete = true } }
COMPLETED[9001] = true; COMPLETED[9002] = true
ns:Refresh()
check(cur().type == "goto", "goto step shows until you arrive")
PLAYER = { x = 0.30, y = 0.30 }
arrow.scripts.OnUpdate(arrow, 0.05); settle()
check(cur().type == "turnin" and cur().qid == 9003, "arriving at the goto point advances")
COMPLETED[9003] = true; LOG = {}; ns:Refresh()
check(cur().type == "grind", "level 5 stops at the level 6 grind gate")
Fire("PLAYER_LEVEL_UP", 6); settle()
check(cur() == nil and CosmiksQLGuide.current.text:find("complete"), "reaching the level finishes the route")

RACE = "Orc"
ns.Engine:Build(); ns:Refresh()
PRINTED = {}; ns.Engine:Report(true)
check(#ns.Engine.steps == 0 and PRINTED[1]:find("No route yet"), "Horde character gets the no-route message")

for _, c in ipairs({ "", "sync", "here", "lock", "auto", "scale 1.2", "arrow", "reset", "help" }) do
    SlashCmdList.COSMIKSQL(c)
end
check(true, "slash commands ran")

------------------------------------------------------------------ focus quests (tracked by you)
check(CVARS.autoQuestWatch == "0" and ns.db.autoWatchOrig.autoQuestWatch == "1", "auto-track: the game's setting is off after login, old value saved")
ns.QuestLocData[99001] = { "Farmer Ray", 1429, 30, 30, "Wolf Pelt", 1429, 60, 60, "Bear Claw", 1429, 45, 45 }
PLAYER_MAP, PLAYER = 1429, { x = 0.5, y = 0.5 }
LOG = { { id = 99001, title = "Side Job", objs = { { "Wolf Pelt: 2/5", false }, { "Bear Claw: 0/3", false } } } }
WATCHED = {}; wipe(ns.char.focus); ns.Focus.known = nil
ns:Refresh(); NOW = NOW + 10; ns.Focus:Tick()
check(not ns.Focus:Active(), "focus: nothing focused to start")
LOG[2] = { id = 99002, title = "Fresh", objs = { { "Thing: 0/1", false } } }
Fire("QUEST_ACCEPTED", 3, 99002); ns:Refresh(); WATCHED[3] = true; ns.Focus:Tick()
check(not WATCHED[3] and not ns.Focus:Active(), "a quest the game auto-tracks when you accept it is untracked, not focused")
NOW = NOW + 10; WATCHED[2] = true; ns.Focus:Tick()
check(ns.char.focus[99001], "tracking a quest yourself makes it the focus")
local t = ns:ArrowTarget()
check(t and t.focus and t.qid == 99001 and t.x == 45 and t.note == "Bear Claw", "focus: arrow points at the nearest unfinished objective")
check(ns.Guide.frame.find.text == "Route" and ns.Guide.frame.current.text:find("Focus"), "focus: guide shows Focus and the Route button")
LOG[1].objs[2][2] = true; ns:Refresh()
check(ns:ArrowTarget().x == 60, "focus: a finished objective is skipped")
LOG[1].complete = true; ns:Refresh()
t = ns:ArrowTarget()
check(t.type == "turnin" and t.npc == "Farmer Ray" and t.x == 30, "focus: once complete, the arrow points at the turn-in")
WATCHED[2] = nil; NOW = NOW + 10; ns.Focus:Tick()
check(not ns.Focus:Active() and not (ns:ArrowTarget() or {}).focus, "untracking the focus quest puts the arrow back on the route")
WATCHED[2] = true; NOW = NOW + 10; ns.Focus:Tick()
check(ns.Focus:Active(), "tracking it again refocuses")
SlashCmdList.COSMIKSQL("route")
check(not ns.Focus:Active() and WATCHED[2], "/cql route clears the focus but leaves the quest tracked")
NOW = NOW + 10; ns.Focus:Tick()
check(not ns.Focus:Active(), "a quest that just stays tracked doesn't refocus")
LOG[3] = { id = 99003, title = "Ours", objs = { { "Thing: 0/1", false } } }
ns:Refresh(); NOW = NOW + 10; ns.Focus:Tick()
ns.Focus.Watch(99003); ns.Focus:Tick()
check(WATCHED[4] and not ns.char.focus[99003], "quests CosmiksQL tracks itself are not focus quests")
SlashCmdList.COSMIKSQL("focus"); NOW = NOW + 10; WATCHED[3] = true; ns.Focus:Tick()
check(not ns.Focus:Active(), "/cql focus off: tracking a quest doesn't move the arrow")
SlashCmdList.COSMIKSQL("focus")
SlashCmdList.COSMIKSQL("autowatch")
check(CVARS.autoQuestWatch == "1" and ns.db.autoWatchOrig.autoQuestWatch == nil, "/cql autowatch off puts the game's setting back")
LOG[4] = { id = 99004, title = "Kept", objs = { { "Thing: 0/1", false } } }
NOW = NOW + 10; Fire("QUEST_ACCEPTED", 5, 99004); ns:Refresh(); WATCHED[5] = true; ns.Focus:Tick()
check(WATCHED[5] and not ns.Focus:Active(), "with blocking off, auto-tracked new quests stay tracked and aren't focused")
SlashCmdList.COSMIKSQL("autowatch")
check(CVARS.autoQuestWatch == "0", "/cql autowatch on turns the game's setting off again")
-- picking a quest on the tracker (right side of the screen)
local function Obj(t) return { text = t, done = false } end
LOG = { { id = 99001, title = "Side Job", objs = { { "Wolf Pelt: 2/5", false } } },
        { id = 99005, title = "Wolves at Bay", objs = { { "Wolf Pelt: 0/5", false } } },
        { id = 99006, title = "Wolves", objs = { { "Wolf Fang: 0/5", false } } } }
WATCHED = { [2] = true, [3] = true, [4] = true }; wipe(ns.char.focus)
ns:Refresh(); NOW = NOW + 10; ns.Focus:Tick(); wipe(ns.char.focus); ns:Refresh()
ns.QuestLocData[99005] = { "Ray", 1429, 30, 30, "Wolf Pelt", 1429, 55, 55 }
ns.QuestLocData[99006] = { "Ray", 1429, 30, 30, "Wolf Fang", 1429, 56, 56 }
local inTracker = function() return ObjectiveTrackerFrame end
MOUSE = { id = 99005, GetParent = inTracker }; Fire("GLOBAL_MOUSE_UP", "LeftButton")
check(ns.char.focus[99005] and ns:ArrowTarget().qid == 99005, "clicking a quest on the tracker makes it the focus")
MOUSE = { GetParent = inTracker, GetRegions = function() return FS("[12] Wolves") end }; Fire("GLOBAL_MOUSE_UP", "LeftButton")
check(ns.char.focus[99006] and not ns.char.focus[99005], "tracker click by title: only the clicked quest is focused")
MOUSE = { GetParent = inTracker, GetRegions = function() return FS("Wolves at Bay") end }; Fire("GLOBAL_MOUSE_UP", "LeftButton")
check(ns.char.focus[99005] and not ns.char.focus[99006], "tracker click by title picks the longest matching title")
MOUSE = { id = 99001, GetParent = inTracker }; Fire("GLOBAL_MOUSE_UP", "RightButton")
check(not ns.char.focus[99001], "right-clicks on the tracker are ignored")
MOUSE = { id = 99001, GetParent = function() return UIParent end }; Fire("GLOBAL_MOUSE_UP", "LeftButton")
check(not ns.char.focus[99001], "clicks outside the tracker are ignored")
ns:GoTo("Hogger", "", 1429, 26, 91)
MOUSE = { id = 99005, GetParent = inTracker }; Fire("GLOBAL_MOUSE_UP", "LeftButton")
check(not ns.manual and ns:ArrowTarget().qid == 99005, "picking the focus quest again replaces a Find target")
MOUSE = nil
SUPER = 0
C_SuperTrack = { GetSuperTrackedQuestID = function() return SUPER end }
SUPER = 99001; NOW = NOW + 10; Fire("SUPER_TRACKING_CHANGED")
check(ns.char.focus[99001] and not ns.char.focus[99005], "highlighting a quest (super tracking) makes it the focus")
SUPER = 0; Fire("SUPER_TRACKING_CHANGED")
check(not ns.Focus:Active(), "clearing the highlight goes back to the route")
NOW = NOW + 10; Fire("QUEST_ACCEPTED", 9, 99099); SUPER = 99006; Fire("SUPER_TRACKING_CHANGED")
check(not ns.char.focus[99006], "the game moving the highlight right after a quest change is ignored")
C_SuperTrack = nil
-- A quest our data doesn't know: fall back to the game's own map marker, and note it.
LOG[#LOG + 1] = { id = 99777, title = "Unknown Errand", objs = { { "Thing: 0/1", false } } }
ns:Refresh()
local oldOnMap = C_QuestLog.GetQuestsOnMap
C_QuestLog.GetQuestsOnMap = function(map) if map == 1429 then return { { questID = 99777, x = 0.4, y = 0.7 } } end return {} end
ns.char.missingLocs = nil
MOUSE = { id = 99777, GetParent = inTracker }; NOW = NOW + 10; Fire("GLOBAL_MOUSE_UP", "LeftButton"); MOUSE = nil
local tgt = ns:ArrowTarget()
check(tgt and tgt.qid == 99777 and tgt.map == 1429 and math.abs(tgt.x - 40) < 0.01 and math.abs(tgt.y - 70) < 0.01,
    "a quest missing from our data uses the game's map marker")
check(ns.char.missingLocs and ns.char.missingLocs[99777] and ns.char.missingLocs[99777]:find("game marker"),
    "...and is noted so its data can be added")
C_QuestLog.GetQuestsOnMap = oldOnMap
LOG, WATCHED = {}, {}; wipe(ns.char.focus); ns:Refresh(); settle()

------------------------------------------------------------------ corpse arrow
GHOST, CORPSE = true, { 1429, 0.30, 0.60 }
PRINTED = {}; Fire("PLAYER_ALIVE"); RunTimers()
local ct = ns:ArrowTarget()
check(ct and ct.type == "corpse" and ct.map == 1429 and math.abs(ct.x - 30) < 0.01 and math.abs(ct.y - 60) < 0.01,
    "as a ghost the arrow points at your corpse")
check(ns.Guide.frame.current.text:find("corpse") and PRINTED[1] and PRINTED[1]:find("corpse"), "the guide and chat say so")
ns:GoTo("Hogger", "", 1429, 26, 91)
check(ns:ArrowTarget().type == "corpse", "your corpse comes before a found NPC")
ns:ClearGoTo()
GHOST, CORPSE = false, nil; Fire("PLAYER_UNGHOST")
check(ns:ArrowTarget() == nil or ns:ArrowTarget().type ~= "corpse", "alive again: back to the route")
-- The corpse position shows up late: keep looking while you're a ghost.
local corpseFrame
for _, f in ipairs(FRAMES) do if f.events.PLAYER_UNGHOST then corpseFrame = f end end
GHOST = true; Fire("PLAYER_ALIVE"); RunTimers()
check(not ns.Corpse:Target() and ns.db.corpseDebug and #ns.db.corpseDebug > 0, "no corpse position yet: no target, and what the game said is saved")
CORPSE = { 1429, 0.5, 0.5 }
corpseFrame.scripts.OnUpdate(corpseFrame, 1.1)
check(ns:ArrowTarget() and ns:ArrowTarget().type == "corpse", "...it keeps checking and finds the corpse once the game has it")
GHOST, CORPSE = false, nil
corpseFrame.scripts.OnUpdate(corpseFrame, 1.1)
check(not ns.Corpse:Target(), "...and notices you're alive again even without an event")

------------------------------------------------------------------ selling greys
BAGS = { [0] = { [1] = { id = 901, quality = 0, count = 3 }, [2] = { id = 902, quality = 1 } },
    [1] = { [4] = { id = 903, quality = 0 } } }
ITEMS[901] = { name = "Broken Fang", price = 5 }
ITEMS[902] = { name = "Linen Cloth", price = 100 }
ITEMS[903] = { name = "Worthless Rock", price = 0 } -- vendors won't buy it
SOLD, MONEY, REPAIRED, SHIFT = {}, 0, 0, false
MERCHANT_REPAIR, REPAIR_COST = true, 10
PRINTED = {}; Fire("MERCHANT_SHOW")
check(#SOLD == 1 and SOLD[1] == 901, "greys with a sell price are sold; whites and worthless greys stay")
check(REPAIRED == 1 and MONEY == 5, "then repairs with the gold the greys brought in")
check(table.concat(PRINTED, "\n"):find("Sold 1 grey item for 0g 0s 15c") and not table.concat(PRINTED, "\n"):find("Not enough gold"),
    "prints what the greys sold for, no false 'not enough gold'")
RunTimers(); Fire("MERCHANT_CLOSED")
-- More greys than one batch: sold a few at a time, the repair waits for the gold.
BAGS = { [0] = {} }
for i = 1, 12 do BAGS[0][i] = { id = 901, quality = 0 } end
SOLD, MONEY, REPAIRED, REPAIR_COST = {}, 0, 0, 58
PRINTED = {}; Fire("MERCHANT_SHOW")
check(#SOLD == 10 and REPAIRED == 0, "a big pile sells in batches; the repair waits")
RunTimers(); RunTimers()
check(#SOLD == 12 and REPAIRED == 1 and MONEY == 2 and not table.concat(PRINTED, "\n"):find("Not enough gold"),
    "...then sells the rest and repairs")
Fire("MERCHANT_CLOSED")
BAGS[0] = { { id = 901, quality = 0 }, { id = 901, quality = 0 } }
for i = 3, 12 do BAGS[0][i] = { id = 901, quality = 0 } end
SOLD = {}; Fire("MERCHANT_SHOW"); Fire("MERCHANT_CLOSED"); RunTimers(); RunTimers()
check(#SOLD == 10, "walking away from the vendor stops the selling")
-- WoW Forever has no global GetItemInfo, only C_Item.GetItemInfo.
local oldGII = GetItemInfo
C_Item, GetItemInfo = { GetItemInfo = oldGII }, nil
BAGS = { [0] = { { id = 901, quality = 0 } } }
SOLD, MONEY, REPAIR_COST, ns.db.errors = {}, 0, 0, nil
Fire("MERCHANT_SHOW"); RunTimers(); Fire("MERCHANT_CLOSED")
check(#SOLD == 1 and ns.db.errors == nil, "sells greys with only C_Item.GetItemInfo (WoW Forever)")
C_Item, GetItemInfo = nil, oldGII
BAGS = { [0] = {} }
Fire("MERCHANT_CLOSED")
BAGS[0][1] = { id = 901, quality = 0 }; SOLD = {}
SlashCmdList.COSMIKSQL("sell")
Fire("MERCHANT_SHOW"); RunTimers()
check(#SOLD == 0 and not ns.db.autoSell, "/cql sell turns it off")
SlashCmdList.COSMIKSQL("sell"); Fire("MERCHANT_CLOSED")
SHIFT = true; Fire("MERCHANT_SHOW"); RunTimers(); SHIFT = false; Fire("MERCHANT_CLOSED")
check(#SOLD == 0, "holding Shift skips selling")
BAGS, MERCHANT_REPAIR, REPAIR_COST = {}, false, 0

------------------------------------------------------------------ XP tracker
local realTime, realXP, realMax, realLevel = time, UnitXP, UnitXPMax, LEVEL
LEVEL, ns.pendingLevel = 5, nil
local T, XPV = 100000, 50
time = function() return T end
UnitXP = function() return XPV end
UnitXPMax = function() return 400 end
ns.XP:NewSession()
T, XPV = T + 600, 250; Fire("PLAYER_XP_UPDATE")
Fire("QUEST_TURNED_IN", 7, 100, 0)
local xpLine = ns.XP:Line()
-- 200 XP in 10 minutes; 150 to go = 7.5 minutes; quests average 100 XP.
check(xpLine and xpLine:find("6[23]%%") and xpLine:find("1.2k/hr") and xpLine:find("~7m to 6") and xpLine:find("~2 quests"),
    "XP line: percent, XP per hour, time and quests to level")
check(ns.Guide.frame.xp.text == xpLine, "the XP line is on the guide")
LEVEL, XPV = 6, 30; Fire("PLAYER_LEVEL_UP", 6); Fire("PLAYER_XP_UPDATE")
check(ns.char.xp.gained == 380, "XP across a level-up is counted (150 to finish the level + 30)")
RESTED = 200
check(ns.XP:Line():find("Rested 50%%"), "rested XP shows as a share of the level")
SlashCmdList.COSMIKSQL("xp")
check(ns.XP:Line() == nil and not ns.Guide.frame.xp.shown, "/cql xp hides it")
SlashCmdList.COSMIKSQL("xp")
time, UnitXP, UnitXPMax, LEVEL, RESTED, ns.pendingLevel = realTime, realXP, realMax, realLevel, nil, nil

------------------------------------------------------------------ quest item button
local btn = CosmiksQLItemButton
ns.QuestItemData[99800] = { 555 }
ns.QuestItemData[99801] = { 556 }
ITEMS[555] = { name = "Torch", spell = "Light", icon = 1 }
ITEMS[556] = { name = "Old Letter" } -- no Use: effect
LOG = { { id = 99800, title = "Burn the Nests", objs = { { "Nest burned: 0/3", false } } },
    { id = 99801, title = "Deliver the Letter", objs = { { "Letter delivered", false } } } }
BAGS = { [1] = { [1] = { id = 555, quality = 1 }, [2] = { id = 556, quality = 1 } } }
ns:Refresh()
check(btn.shown and btn.attrs.type == "item" and btn.attrs.item == "item:555", "button shows the usable quest item")
check(btn.label.text:find("Torch") and btn.label.text:find("Burn the Nests"), "...labelled with the item and its quest")
COMBAT = true
BAGS[1][1] = nil
local okCombat = pcall(function() Fire("BAG_UPDATE_DELAYED") end)
check(okCombat and btn.shown and ns.QuestItem.pending, "in combat the button isn't touched (the game locks it)")
COMBAT = false; Fire("PLAYER_REGEN_ENABLED")
check(not btn.shown and not ns.QuestItem.pending, "after the fight it updates: item used up, button hidden")
BAGS[1][1] = { id = 555, quality = 1 }; Fire("BAG_UPDATE_DELAYED")
SlashCmdList.COSMIKSQL("item")
check(not btn.shown and not ns.db.itemButton.shown, "/cql item turns the button off")
SlashCmdList.COSMIKSQL("item")
check(btn.shown, "...and back on")
LOG, BAGS = {}, {}; ns:Refresh()

------------------------------------------------------------------ trainer reminder
ns.char.trainedLevel, LEVEL = 10, 11
ns:Refresh()
check(not ns.Trainer:Due() and not ns.Guide.frame.trainBtn.shown, "no reminder between training levels")
LEVEL = 12; PRINTED = {}; Fire("PLAYER_LEVEL_UP", 12); ns:Refresh()
check(ns.Trainer:Due() and ns.Guide.frame.trainBtn.shown and ns.Guide.frame.train.text:find("Mage Trainer"),
    "even level: the guide reminds you to train")
check(PRINTED[1] and PRINTED[1]:find("class trainer"), "...and says so in chat")
click(ns.Guide.frame.trainBtn)
check(ns.manual and ns.manual.title == "Mage Trainer", "Train button points the arrow at a mage trainer")
Fire("TRAINER_SHOW")
check(not ns.Trainer:Due() and ns.char.trainedLevel == 12 and not ns.manual, "opening the trainer counts as trained")
SlashCmdList.COSMIKSQL("trainer off"); LEVEL = 14
check(not ns.Trainer:Due(), "/cql trainer off turns the reminders off")
SlashCmdList.COSMIKSQL("trainer on"); LEVEL, ns.pendingLevel = realLevel, nil; ns:Refresh()

------------------------------------------------------------------ private markers
local mk, bar = ns.Markers, CosmiksQLMarkers
check(not bar.shown, "marker bar is hidden while you're solo")
IN_GROUP = true; Fire("GROUP_ROSTER_UPDATE")
check(bar.shown, "...and shows when you join a group")
local JACK, ANN = "Player-1-0000JACK", "Player-1-00000ANN"
PartyMemberFrame1 = CreateFrame("Frame"); PartyMemberFrame1.unit = "party1"
PartyMemberFrame2 = CreateFrame("Frame"); PartyMemberFrame2.unit = "party2"
GUIDS.party1, NAMES.party1, GUIDS.party2, NAMES.party2 = JACK, "Jack", ANN, "Ann"
GUIDS.target, NAMES.target = JACK, "Jack"
mk.frameList = nil
PRINTED = {}; click(bar.icons[2])
check(ns.char.marks[JACK] and ns.char.marks[JACK].icon == 2 and PRINTED[1]:find("only you can see"), "clicking an icon marks your target, privately")
local o1 = mk.overlays[PartyMemberFrame1]
check(o1 and o1.shown and o1.tex.texture:find("Icon_2"), "the marker shows on their party frame")
check(not (mk.overlays[PartyMemberFrame2] and mk.overlays[PartyMemberFrame2].shown), "...and not on anyone else's")
PLATES.nameplate7, GUIDS.nameplate7 = CreateFrame("Frame"), JACK
Fire("NAME_PLATE_UNIT_ADDED", "nameplate7")
local pi = mk.plates[PLATES.nameplate7]
check(pi and pi.shown and pi.tex.texture:find("Icon_2"), "...and over their nameplate")
Fire("NAME_PLATE_UNIT_REMOVED", "nameplate7")
check(not pi.shown, "the nameplate icon goes when the nameplate does")
PLATES.nameplate7, GUIDS.nameplate7 = nil, nil
click(bar.icons[2])
check(ns.char.marks[JACK] == nil and not o1.shown, "clicking the same icon again removes it")
SlashCmdList.COSMIKSQL("mark skull")
check(ns.char.marks[JACK].icon == 8, "/cql mark skull marks your target")
GUIDS.target, NAMES.target = ANN, "Ann"
SlashCmdList.COSMIKSQL("mark 8")
check(ns.char.marks[ANN].icon == 8 and ns.char.marks[JACK] == nil, "each icon is on one player at a time")
click(bar.icons[1])
check(ns.char.marks[ANN].icon == 1, "marking someone again swaps their icon")
bar.icons[1].scripts.OnClick(bar.icons[1], "RightButton")
check(next(ns.char.marks) == nil, "right-click an icon to take it off whoever has it")
GUIDS.target, NAMES.target = "Creature-0-1-2-3-299-0", "Wolf"
PRINTED = {}; click(bar.icons[3])
check(next(ns.char.marks) == nil and PRINTED[1]:find("Target a player"), "only players can be marked")
GUIDS.target = JACK; click(bar.icons[3]); GUIDS.target = ANN; click(bar.icons[4])
click(bar.clear)
check(next(ns.char.marks) == nil, "x clears every marker")
GUIDS.target = JACK; click(bar.icons[5]); ns.Options.rows.marks.scripts.OnClick(ns.Options.rows.marks)
mk:UpdateFrames()
check(not ns.db.marks.on and not bar.shown and not o1.shown and ns.char.marks[JACK], "turning markers off hides them but keeps them")
ns.Options.rows.marks.scripts.OnClick(ns.Options.rows.marks); mk:UpdateFrames()
check(ns.db.marks.on and o1.shown, "...and on again shows them")
IN_GROUP = false; Fire("GROUP_ROSTER_UPDATE")
check(not bar.shown, "leaving the group hides the bar")
SlashCmdList.COSMIKSQL("mark")
check(bar.shown, "/cql mark shows the bar even solo")
SlashCmdList.COSMIKSQL("mark")
check(not bar.shown, "...and hides it again")
IN_GROUP = true; Fire("GROUP_ROSTER_UPDATE")
check(bar.shown, "hiding it solo doesn't hide it in a group")
SlashCmdList.COSMIKSQL("mark")
check(not bar.shown and not ns.db.marks.bar, "in a group /cql mark hides the bar")
SlashCmdList.COSMIKSQL("mark")
check(bar.shown, "...and shows it again")
IN_GROUP = false; Fire("GROUP_ROSTER_UPDATE")
wipe(ns.char.marks); GUIDS.target, NAMES.target, GUIDS.party1, GUIDS.party2 = nil, nil, nil, nil
PartyMemberFrame1, PartyMemberFrame2 = nil, nil; mk.frameList = nil; mk:Refresh()

------------------------------------------------------------------ general searches in Find
local S = ns.Search
local AMMO = { bowyer = true, ["bow merchant"] = true, fletcher = true, gunsmith = true, ["gun merchant"] = true }
local ammo = S:Find("ammo", 50)
local allAmmo, sorted = #ammo > 5, true
for i, h in ipairs(ammo) do
    local t = h.e[2]:lower()
    if not (t:find("bow") or t:find("gun") or t:find("fletcher") or t:find("general") or t:find("trade")) then allAmmo = false end
    local prev = ammo[i - 1]
    if prev and prev.dist and h.dist and h.dist < prev.dist then sorted = false end
    if prev and not prev.dist and h.dist then sorted = false end
end
check(allAmmo and S.category and S.category.label == "sells ammo", "'ammo' lists everyone who sells ammo")
check(sorted and ammo[1].dist ~= nil, "...nearest first")
local ifAmmo = S:Find("ironforge ammo", 50)
local allIF = #ifAmmo > 0
for _, h in ipairs(ifAmmo) do if h.e[3] ~= 1455 then allIF = false end end
check(allIF, "'ironforge ammo' narrows it to Ironforge")
local pf = S:Find("stormwind pet food", 50)
check(S.category and S.category.label:find("pet food"), "'stormwind pet food' is the pet food search, not plain food")
local food, cooking = S:Find("food", 200), false
for _, h in ipairs(food) do if h.e[2]:lower():find("cooking") then cooking = true end end
check(#food > 10 and not cooking, "'food' finds food sellers, not cooking supply vendors")
local tr, mage = S:Find("class trainer", 50), true
for _, h in ipairs(tr) do if h.e[2] ~= "Mage Trainer" then mage = false end end
check(#tr > 0 and mage, "'class trainer' finds trainers for your class")
local hog = S:Find("hogger", 5)
check(hog[1] and hog[1].e[1] == "Hogger" and S.category == nil, "name searches still work as before")
S:Open("bullets")
check(CosmiksQLSearch.hint.text:find("Everyone who sells bullets"), "the Find window says what the general search found")
CosmiksQLSearch:Hide()
-- Quick picks while the box is empty.
local sf = CosmiksQLSearch
S:Open("")
local labels = {}
for _, b in ipairs(sf.quick) do labels[b.text] = b end
check(labels["Flight Master"] and labels["Auction House"] and labels["Repair"] and labels["Class Trainer"] and labels["Flight Master"].shown,
    "Find opens with quick picks: flight master, auction house, repair, class trainer...")
check(not labels["Ammo"] and not labels["Poisons"] and labels["Reagents"], "quick picks fit your class (a mage gets reagents, not ammo or poisons)")
ns.manual = nil
click(labels["Auction House"])
check(ns.manual and ns.manual.title == "Auctioneer" and not sf.shown, "clicking a quick pick points the arrow at the nearest one")
ns:ClearGoTo()
S:Open("")
labels["Innkeeper"].scripts.OnClick(labels["Innkeeper"], "RightButton"); S:Refresh()
check(sf.box.text == "innkeeper" and sf.rows[1].shown and sf.rows[2].shown and not labels["Innkeeper"].shown,
    "right-clicking a quick pick lists them all instead")
local flights = S:Find("flight master", 5)
check(flights[1] and flights[1].e[2]:find("Master") and S.category.label == "is a flight master", "'flight master' is a general search too")
sf:Hide()
-- Zones and towns by name.
S.places = nil
local rr = S:Find("redridge", 12)
check(rr[1] and rr[1].e.place and rr[1].e[1] == "Redridge Mountains" and rr[1].e[3] == 1433 and rr[1].e[4] == 25.5,
    "'redridge' finds Redridge Mountains, headed for its Lakeshire flight master")
local ls = S:Find("lakeshire", 12)
check(ls[1] and ls[1].e.place and ls[1].e[1] == "Lakeshire", "'lakeshire' finds the town")
local th = S:Find("thels", 12)
check(th[1] and th[1].e[1] == "Thelsamar", "a few letters are enough ('thels' finds Thelsamar)")
ns.manual = nil; S:Pick(rr[1].e)
check(ns.manual and ns.manual.npc == "Redridge Mountains", "picking a zone points the arrow there")
ns:ClearGoTo()
check(S:Find("hogger", 5)[1].e[1] == "Hogger", "NPC names still come first when no place matches")

------------------------------------------------------------------ world map quest markers
local MQ = ns.MapQuests
local savedLevel, savedLog, savedRace = LEVEL, LOG, RACE
RACE = "Human"
LEVEL, ns.pendingLevel, LOG = 1, nil, {}
ns:Refresh()
for _, q in ipairs({ 783, 7, 5261 }) do COMPLETED[q] = nil; ns.char.turnedIn[q] = nil end
local function Has(map, qid)
    for _, m in ipairs(MQ:Markers(map)) do for _, q in ipairs(m.quests) do if q[1] == qid then return m, q[2] end end end
end
check(ns.QuestStartData[783] and Has(1429, 783), "map markers: A Threat Within shows at Deputy Willem in Northshire")
check(not Has(1429, 7), "...but not Kobold Camp Cleanup until A Threat Within is done")
COMPLETED[783] = true
check(not Has(1429, 783) and Has(1429, 7) and Has(1429, 5261), "turn it in: its marker goes, and the quests it unlocks appear")
LOG = { { id = 7, title = "Kobold Camp Cleanup", complete = false } }; ns:Refresh()
check(not Has(1429, 7), "a quest in your log isn't shown")
LOG = {}; ns:Refresh()
-- Race, class and level rules (made-up quests).
ns.QuestStartData[999001] = { 5, 1, 4, 0, "Dwarven Business", "Ironbeard", 0, 0, 0, { 1429, 10, 10 } }   -- Dwarves only
ns.QuestStartData[999002] = { 5, 1, 0, 4, "Hunter Business", "Huntsman", 0, 0, 0, { 1429, 20, 20 } }    -- Hunters only
ns.QuestStartData[999003] = { 4, 3, 0, 0, "Bit Later", "Farmer", 0, 0, 0, { 1429, 30, 30 } }            -- needs level 3
ns.QuestStartData[999004] = { 12, 10, 0, 0, "Much Later", "Elder", 0, 0, 0, { 1429, 40, 40 } }          -- needs level 10
ns.QuestStartData[999005] = { 6, 1, 0, 0, "Choice A", "Chooser", 0, 0, { 999006 }, { 1429, 50, 50 } }
ns.QuestStartData[999006] = { 6, 1, 0, 0, "Choice B", "Chooser", 0, 0, { 999005 }, { 1429, 50, 50 } }
MQ.byMap = nil
check(not Has(1429, 999001), "a quest for another race isn't shown")
check(not Has(1429, 999002), "a quest for another class isn't shown")
local _, soon = Has(1429, 999003)
check(soon == "soon", "a quest a level or two away shows greyed out")
check(not Has(1429, 999004), "a quest far above your level isn't shown")
COMPLETED[999005] = true
check(not Has(1429, 999006), "doing one of two either-or quests hides the other")
LEVEL = 20
check(not Has(1429, 999003), "quests far below your level are left off")
LEVEL = 1
-- Drawing.
MAP_SHOWN, MAP_ID = true, 1429
MQ:Refresh()
local pinsShown = 0
for _, p in ipairs(MQ.pins) do if p.shown and p.marker then pinsShown = pinsShown + 1 end end
check(pinsShown > 0 and pinsShown == MQ.shownCount, "opening the map draws the markers (" .. pinsShown .. " in Elwynn)")
local onePin
for _, p in ipairs(MQ.pins) do if p.shown and p.marker and p.marker.giver == "Farmer" then onePin = p end end
check(onePin and not onePin.marker.open, "a not-yet quest's marker is drawn greyed")
ns.manual = nil; click(onePin)
check(ns.manual and ns.manual.npc == "Farmer" and ns.manual.map == 1429 and ns.manual.x == 30, "clicking a marker points the arrow at its giver")
ns:ClearGoTo()
-- The continent map: zone markers drawn at their place on the continent, only the open ones.
local function Find(items, kind, test) for _, it in ipairs(items) do if it.kind == kind and (not test or test(it)) then return it end end end
local cont, isCont = MQ:Items(1415)
local th = Find(cont, "start", function(it) return it.marker.giver == "Deputy Willem" end)
check(isCont and th and math.abs(th.x - 44.82) < 0.01 and math.abs(th.y - 74.29) < 0.01,
    "continent map: Elwynn's markers are drawn at their spot on the Eastern Kingdoms")
check(not Find(cont, "start", function(it) return it.marker.giver == "Farmer" end), "continent map: greyed not-yet quests are left off to keep it tidy")
-- Quests in your log: a ? at the turn-in when finished, dots at unfinished objectives.
ns.QuestLocData[999010] = { "Farmer Ray", 1429, 30, 30, "Wolf Pelt", 1429, 60, 60 }
LOG = { { id = 999010, title = "Pelts for Ray", objs = { { "Wolf Pelt: 1/5", false } } } }; ns:Refresh()
local zone = MQ:Items(1429)
local dot = Find(zone, "objective", function(it) return it.qid == 999010 end)
check(dot and dot.x == 60 and dot.y == 60 and not Find(zone, "turnin", function(it) return it.qid == 999010 end),
    "a quest in your log: a dot where its unfinished objective is")
LOG[1].complete = true; LOG[1].objs[1][2] = true; ns:Refresh()
zone = MQ:Items(1429)
local qm = Find(zone, "turnin", function(it) return it.qid == 999010 end)
check(qm and qm.x == 30 and qm.npc == "Farmer Ray" and not Find(zone, "objective", function(it) return it.qid == 999010 end),
    "...and once it's finished, a ? at the turn-in instead")
ns.char.focus = ns.char.focus or {}
MQ:Click(qm)
check(ns.char.focus[999010], "clicking a ? points the arrow at that quest")
ns.Focus:Clear()
LOG = {}; ns:Refresh(); ns.QuestLocData[999010] = nil
-- The arrow's target, on the zone map and the continent map.
ns:GoTo("Hogger", "", 1429, 26, 91)
local tz = Find(MQ:Items(1429), "target")
local tc = Find(MQ:Items(1415), "target")
check(tz and tz.x == 26 and tz.y == 91 and tc and math.abs(tc.x - 42.6) < 0.01 and math.abs(tc.y - 79.1) < 0.01,
    "the arrow's target shows on the zone map and on the continent map")
SlashCmdList.COSMIKSQL("maptarget")
check(not Find(MQ:Items(1429), "target"), "/cql maptarget hides it")
SlashCmdList.COSMIKSQL("maptarget")
ns:ClearGoTo()
SlashCmdList.COSMIKSQL("maptarget") -- off for the next check
SlashCmdList.COSMIKSQL("mapquests")
local anyShown = false
for _, p in ipairs(MQ.pins) do if p.shown then anyShown = true end end
check(not ns.db.mapQuests and not anyShown, "/cql mapquests hides them all")
SlashCmdList.COSMIKSQL("maptarget")
SlashCmdList.COSMIKSQL("mapquests")
MAP_SHOWN = false; MQ:Refresh()
for id = 999001, 999006 do ns.QuestStartData[id] = nil; COMPLETED[id] = nil end
COMPLETED[783] = nil; MQ.byMap = nil
LEVEL, LOG, RACE = savedLevel, savedLog, savedRace; ns:Refresh()

------------------------------------------------------------------ minimap markers
local MMq = ns.MinimapQuests
local savedL, savedLg, savedR = LEVEL, LOG, RACE
LEVEL, ns.pendingLevel, LOG, RACE = 1, nil, {}, "Human"
PLAYER_MAP, PLAYER, FACING = 1429, { x = 0.48, y = 0.43 }, 0
for _, q in ipairs({ 783, 7, 5261 }) do COMPLETED[q] = nil; ns.char.turnedIn[q] = nil end
MQ.byMap = nil; ns:Refresh()
local function MPin(kind, test)
    for _, p in ipairs(MMq.pins) do
        if p.shown and p.item and p.item.kind == kind and (not test or test(p.item)) then return p end
    end
end
MMq:Collect(); MMq:Draw()
local willem = MPin("start", function(it) return it.marker.giver == "Deputy Willem" end)
-- Deputy Willem stands about 6 yards east and 3 north of you; zoomed out the minimap shows 233 yards each way.
check(willem and willem.dx > 0 and willem.dy > 0 and math.abs(willem.dx - 6 * 70 / 233.33) < 0.1,
    "minimap: a nearby quest giver shows at the right spot around you")
ns.QuestStartData[999020] = { 1, 1, 0, 0, "Far Away", "Faraway Fred", 0, 0, 0, { 1429, 90, 90 } }
MQ.byMap = nil; MMq:Collect(); MMq:Draw()
check(not MPin("start", function(it) return it.marker.giver == "Faraway Fred" end), "minimap: givers out of range aren't shown")
ns:GoTo("Hogger", "", 1429, 26, 91)
MMq:Collect(); MMq:Draw()
local tgt = MPin("target")
check(tgt and math.abs(math.sqrt(tgt.dx ^ 2 + tgt.dy ^ 2) - 64) < 0.01 and tgt.dx < 0 and tgt.dy < 0,
    "minimap: a far-away arrow target sits on the edge, pointing the way (south-west to Hogger)")
CVARS.rotateMinimap, FACING = "1", math.pi / 2 -- facing west, minimap turning with you
MMq:Draw()
tgt = MPin("target")
check(tgt and tgt.dx < 0 and tgt.dy > 0, "minimap: with Rotate Minimap on, it turns with you (Hogger ahead and to the left)")
CVARS.rotateMinimap, FACING = nil, 0
SlashCmdList.COSMIKSQL("minimap")
local anyMM = false
for _, p in ipairs(MMq.pins) do if p.shown then anyMM = true end end
check(not ns.db.minimapQuests and not anyMM, "/cql minimap hides them")
SlashCmdList.COSMIKSQL("minimap")
ns:ClearGoTo(); ns.QuestStartData[999020] = nil; MQ.byMap = nil
LEVEL, LOG, RACE = savedL, savedLg, savedR; ns:Refresh()

------------------------------------------------------------------ travel across mountain walls
local Tr = ns.Travel
local savedFlights = {}
for k, v in pairs(ns.char.flights) do savedFlights[k] = v end
wipe(ns.char.flights); ns.char.flights[1572] = true; ns.char.flights[352] = true -- Thelsamar, Stormwind
local legs = Tr.Plan({ map = 1432, x = 35, y = 47 }, { map = 1433, x = 26, y = 46 })
local walkedOver = false
for _, l in ipairs(legs or {}) do
    if l.kind == "walk" and Tr.Region(l.from.p) ~= Tr.Region(l.to.p) then walkedOver = true end
end
local usedLink = false
for _, l in ipairs(legs or {}) do if l.kind == "fly" or l.kind == "portal" then usedLink = true end end
check(legs and usedLink and not walkedOver, "Loch Modan to Redridge: flies or takes the tram, never walks through the mountains")
-- Every flight master town to every other, with every flight path known and with only the
-- capital: no walking leg ever crosses from one walkable area to another.
local fms = ns.TravelData.flightMasters
local function CheckAll(label)
    local bad, planned = {}, 0
    for _, a in ipairs(fms) do
        for _, b in ipairs(fms) do
            if a ~= b then
                local l = Tr.Plan({ map = a.map, x = a.x, y = a.y }, { map = b.map, x = b.x, y = b.y })
                if l then
                    planned = planned + 1
                    for _, leg in ipairs(l) do
                        if leg.kind == "walk" and Tr.Region(leg.from.p) ~= Tr.Region(leg.to.p) then bad[#bad + 1] = a.town .. " -> " .. b.town end
                    end
                end
            end
        end
    end
    check(#bad == 0 and planned > 0, label .. " (" .. planned .. " trips planned" .. (#bad > 0 and (", bad: " .. bad[1]) or "") .. ")")
end
wipe(ns.char.flights); for _, fm in ipairs(fms) do ns.char.flights[fm.id] = true end
CheckAll("all flight paths known: no trip walks through a mountain wall")
wipe(ns.char.flights)
CheckAll("only your capital known: no trip walks through a mountain wall")
local sg = Tr.Plan({ map = 1453, x = 50, y = 50 }, { map = 1427, x = 38, y = 27 })
check(sg == nil, "Searing Gorge can't be walked to from Stormwind without its flight path...")
PLAYER_MAP, PLAYER = 1453, { x = 0.5, y = 0.5 }; Tr.cache = nil
local hop, list = Tr:Hop({ map = 1427, x = 38, y = 27 })
check(list ~= nil, "...but the arrow still gets a way to point (the old straight line as a last resort)")
PLAYER_MAP, PLAYER = 1429, { x = 0.48, y = 0.43 }; Tr.cache = nil
wipe(ns.char.flights); for k, v in pairs(savedFlights) do ns.char.flights[k] = v end

------------------------------------------------------------------ UI skin
local function FakeButton(name)
    local b = CreateFrame("Button", name)
    b.icon = CreateFrame("Frame")
    b.NormalTexture = CreateFrame("Frame")
    b.SlotBackground = CreateFrame("Frame")
    return b
end
for i = 1, 12 do FakeButton("ActionButton" .. i) end
for i = 1, 12 do FakeButton("MultiBarBottomLeftButton" .. i) end
MainMenuBarLeftEndCap, MainMenuBarRightEndCap = CreateFrame("Frame"), CreateFrame("Frame")
local Sk = ns.Skin
check(not ns.db.skin and not Sk.buttons[ActionButton1], "UI skin is off by default and leaves the game's UI alone")
ns.db.errors = nil
SlashCmdList.COSMIKSQL("skin")
check(ns.db.skin and Sk.buttons[ActionButton1] and Sk.buttons[ActionButton12] and Sk.buttons[MultiBarBottomLeftButton7],
    "/cql skin reskins the action buttons on every bar it finds")
check(ActionButton1.NormalTexture.alpha == 0 and ActionButton1.SlotBackground.alpha == 0 and rawget(ActionButton1, "cqlEdge") and rawget(ActionButton1, "cqlBg"),
    "buttons lose the round slot art and get the flat dark square with a thin edge")
check(MainMenuBarLeftEndCap.alpha == 0 and MainMenuBarRightEndCap.alpha == 0, "the bar end caps (gryphons) are hidden")
check(Sk.strips.ActionButton and Sk.strips.MultiBarBottomLeftButton, "a dark strip goes behind each bar")
check(ns.db.errors == nil, "skinning raised no errors")
local edges = 0
for b in pairs(Sk.buttons) do edges = edges + 1 end
Sk:Apply(); Sk:Apply()
local again = 0
for b in pairs(Sk.buttons) do again = again + 1 end
check(again == edges, "applying it again doesn't skin anything twice")
-- Never in combat: the game locks action buttons then.
FakeButton("MultiBarRightButton1")
COMBAT = true; Sk:Apply()
check(not Sk.buttons[MultiBarRightButton1] and Sk.pending, "in combat nothing is touched; it waits")
COMBAT = false; Fire("PLAYER_REGEN_ENABLED")
check(Sk.buttons[MultiBarRightButton1] and not Sk.pending, "...and skins the rest once the fight ends")
-- Bags, menu buttons and the quest tracker.
FakeButton("MainMenuBarBackpackButton"); FakeButton("CharacterBag0Slot")
-- Newer clients put bag art back with SetNormalAtlas, and the backpack has a round cutout.
CharacterBag0Slot.GetNormalTexture = function(self) return self.NormalTexture end
CharacterBag0Slot.SetNormalAtlas = function(self) self.NormalTexture.alpha = 1 end
CharacterBag0Slot.CircleMask = CreateFrame("Frame")
CharacterBag0Slot.icon.removed = {}
CharacterBag0Slot.icon.RemoveMaskTexture = function(self, m) self.removed[m] = true end
local micro = CreateFrame("Button", "QuestLogMicroButton")
local savedTracker = ObjectiveTrackerFrame
ObjectiveTrackerFrame = CreateFrame("Frame")
ObjectiveTrackerFrame.Header = CreateFrame("Frame"); ObjectiveTrackerFrame.Header.Text = FS("All Objectives")
Sk:Apply()
check(Sk.buttons[MainMenuBarBackpackButton] and Sk.buttons[CharacterBag0Slot] and MainMenuBarBackpackButton.NormalTexture.alpha == 0,
    "bag slots get the flat square look")
CharacterBag0Slot:SetNormalAtlas("bag-border")
check(CharacterBag0Slot.NormalTexture.alpha == 0 and CharacterBag0Slot.icon.removed[CharacterBag0Slot.CircleMask],
    "bag slots stay flat when the game puts their art back, and lose the round cutout")
check(Sk.buttons[micro] and rawget(micro, "cqlEdge") and rawget(micro, "cqlBg"), "menu buttons get the dark square and edge (their icons stay)")
check(not Sk.trackerPanel, "the quest tracker keeps the game's own look")
ObjectiveTrackerFrame = savedTracker
-- Nameplates: flat bar, Blizzard's frame hidden, a bigger click area (size kept to put back).
local PLATE_SIZES = { friendly = { 110, 45 }, enemy = { 110, 45 } }
C_NamePlate.GetNamePlateFriendlySize = function() return PLATE_SIZES.friendly[1], PLATE_SIZES.friendly[2] end
C_NamePlate.GetNamePlateEnemySize = function() return PLATE_SIZES.enemy[1], PLATE_SIZES.enemy[2] end
C_NamePlate.SetNamePlateFriendlySize = function(w, h) PLATE_SIZES.friendly = { w, h } end
C_NamePlate.SetNamePlateEnemySize = function(w, h) PLATE_SIZES.enemy = { w, h } end
local np = CreateFrame("Frame")
np.UnitFrame = CreateFrame("Frame")
np.UnitFrame.healthBar = CreateFrame("Frame")
np.UnitFrame.healthBar.border = CreateFrame("Frame")
np.UnitFrame.healthBar.SetStatusBarTexture = function(self, t) self.barTexture = t end
PLATES.nameplate9, GUIDS.nameplate9 = np, "Player-1-0000JACK"
UnitIsFriend = function() return true end
ns.db.plateSizeOrig = nil
Sk:Apply()
Fire("NAME_PLATE_UNIT_ADDED", "nameplate9")
local hbar = np.UnitFrame.healthBar
check(hbar.barTexture == "Interface\\Buttons\\WHITE8X8" and hbar.border.alpha == 0 and rawget(hbar, "cqlEdge") and rawget(hbar, "cqlBg"),
    "nameplates: flat health bar, Blizzard's frame hidden, our thin edge")
check(PLATE_SIZES.friendly[1] > 110 and PLATE_SIZES.friendly[2] > 45 and PLATE_SIZES.enemy[2] > 45,
    "nameplates: a bigger area to click on")
local grown = PLATE_SIZES.friendly[2]
Sk:Apply()
check(PLATE_SIZES.friendly[2] == grown, "...made bigger only once")
PLATES.nameplate9, GUIDS.nameplate9, UnitIsFriend = nil, nil, nil
-- Chat: a dark panel behind each window, Blizzard's background and tab art hidden, the selected tab green.
ChatFrame1, ChatFrame1Background, ChatFrame1TabLeft = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
ChatFrame1Tab = CreateFrame("Button"); ChatFrame1Tab.Text = FS("General")
ChatFrame1EditBox = CreateFrame("EditBox"); ChatFrame1EditBoxLeft = CreateFrame("Frame")
ChatFrame2, ChatFrame2Tab = CreateFrame("Frame"), CreateFrame("Button"); ChatFrame2Tab.Text = FS("Combat Log")
SELECTED_CHAT_FRAME = ChatFrame1
Sk:Apply()
check(Sk.strips.chat1 and Sk.strips.chat2 and ChatFrame1Background.alpha == 0 and ChatFrame1TabLeft.alpha == 0,
    "chat: a dark panel behind each window, Blizzard's background and tab art hidden")
check(ChatFrame1Tab.Text.color[2] > 0.8 and ChatFrame1Tab.Text.color[1] < 0.3 and ChatFrame2Tab.Text.color[1] > 0.8,
    "chat: the selected tab's name is green, the others white")
check(ChatFrame1EditBoxLeft.alpha == 0 and rawget(ChatFrame1EditBox, "cqlBox"), "chat: the typing box gets the dark green-edged look")
ChatFrame1, ChatFrame2, SELECTED_CHAT_FRAME = nil, nil, nil
PRINTED = {}; SlashCmdList.COSMIKSQL("skin debug")
check(ns.db.skinDebug and table.concat(ns.db.skinDebug, "\n"):find("ActionButton x12"), "/cql skin debug lists what it found")
PRINTED = {}; SlashCmdList.COSMIKSQL("skin")
check(not ns.db.skin and PRINTED[1]:find("/reload"), "turning it off says a /reload brings the default look back")
check(PLATE_SIZES.friendly[1] == 110 and PLATE_SIZES.friendly[2] == 45 and ns.db.plateSizeOrig == nil, "turning it off puts the nameplate click size back right away")

------------------------------------------------------------------ cooldown alerts
local CDm = ns.Cooldowns
local cdFrame
for _, f in ipairs(FRAMES) do if f.events.SPELL_UPDATE_COOLDOWN and f.events.UI_ERROR_MESSAGE then cdFrame = f end end
local function CdTick() cdFrame.scripts.OnUpdate(cdFrame, 0.2) end
ACTIONS = { [1] = { "spell", 133, 135812 }, [2] = { "spell", 116, 135846 }, [3] = { "item", 6948, 134414 } }
ACTION_CD = { [1] = { NOW, 8 }, [2] = { NOW, 1.5 } }
Fire("SPELL_UPDATE_COOLDOWN"); CdTick()
check(CDm.ends["spell:133"] == NOW + 8 and not CDm.ends["spell:116"], "cooldowns: real cooldowns are watched, the global cooldown isn't")
NOW = NOW + 2; CDm.lastShown = nil
UseAction(1)
check(CDm.lastShown and CDm.lastShown.mode == "notready" and CosmiksQLCooldown.shown and CosmiksQLCooldown.until_ == NOW + 6,
    "pressing a spell that's on cooldown pops up its icon with the time left")
CDm.lastShown = nil; UseAction(2)
check(CDm.lastShown == nil, "...but not for the global cooldown")
NOW = NOW + 6.1; ACTION_CD[1] = nil; CDm.lastShown = nil
CdTick()
check(CDm.lastShown and CDm.lastShown.mode == "ready" and CDm.lastShown.icon == 135812 and not CDm.ends["spell:133"],
    "when the cooldown ends, its icon pulses in the middle of the screen (once)")
CDm.lastShown = nil; CdTick()
check(CDm.lastShown == nil, "...and only once")
ACTION_CD[3] = { NOW, 30 }; Fire("BAG_UPDATE_COOLDOWN"); CdTick()
check(CDm.ends["item:6948"], "item cooldowns are watched too")
ACTION_CD[3] = { 0, 0 }; Fire("BAG_UPDATE_COOLDOWN"); CDm.lastShown = nil; CdTick()
check(not CDm.ends["item:6948"] and CDm.lastShown == nil, "a cooldown reset early (a proc) doesn't pulse")
-- Hidden numbers in combat (WoW Forever): no maths on them; the pop-up only follows the game's own "not ready" error.
local HID = {}
local function H(v) return setmetatable({ v = v }, HID) end
local oldSecret = issecretvalue
issecretvalue = function(v) return getmetatable(v) == HID end
ACTION_CD[1] = { H(NOW), H(8) }
Fire("SPELL_UPDATE_COOLDOWN"); CdTick()
check(not CDm.ends["spell:133"], "hidden cooldown numbers aren't used for the ready pulse")
CDm.lastShown = nil; UseAction(1)
check(CDm.lastShown == nil, "hidden numbers and no 'not ready' error: no pop-up (could be the global cooldown)")
NOW = NOW + 0.2; Fire("UI_ERROR_MESSAGE", 0, SPELL_FAILED_NOT_READY); UseAction(1)
check(CDm.lastShown and CDm.lastShown.mode == "notready" and rawget(CosmiksQLCooldown, "until_") == nil,
    "with the game's 'not ready' error it pops up and lets the game's sweep show the time")
issecretvalue = oldSecret; ACTION_CD = {}; CDm.notReadyError = nil
SlashCmdList.COSMIKSQL("cooldowns")
CDm.lastShown = nil; ACTION_CD[1] = { NOW, 8 }; UseAction(1)
check(not ns.db.cooldowns.on and CDm.lastShown == nil, "/cql cooldowns turns the pop-ups off")
SlashCmdList.COSMIKSQL("cooldowns")
ACTIONS, ACTION_CD = {}, {}; wipe(CDm.ends)
-- The cooldown row: everything on cooldown, soonest first; each goes when it's ready.
ACTIONS = { [1] = { "spell", 133, 135812 }, [3] = { "item", 6948, 134414 } }
ACTION_CD = { [1] = { NOW, 20 }, [3] = { NOW, 8 } }
Fire("SPELL_UPDATE_COOLDOWN"); CdTick()
local row = CosmiksQLCooldownBar
check(row and row.shown and CDm.barCount == 2 and row.icons[1].icon.texture == 134414 and row.icons[1].time.text == "8.0",
    "cooldown row: shows everything on cooldown, soonest first, with the time left")
NOW = NOW + 8.5; ACTION_CD[3] = nil; CdTick()
check(CDm.barCount == 1 and row.icons[1].icon.texture == 135812 and not row.icons[2].shown, "...an icon goes the moment it's ready")
NOW = NOW + 12; ACTION_CD[1] = nil; CdTick()
check(CDm.barCount == 0 and not row.shown, "...and the row hides when nothing is on cooldown")
SlashCmdList.COSMIKSQL("cooldowns row")
ACTION_CD[1] = { NOW, 20 }; Fire("SPELL_UPDATE_COOLDOWN"); CdTick()
check(not ns.db.cooldowns.bar and not row.shown, "/cql cooldowns row turns the row off")
SlashCmdList.COSMIKSQL("cooldowns row")
-- Move mode: placeholders you can drag; the spots are saved.
SlashCmdList.COSMIKSQL("cooldowns move")
check(CDm.moving and row.shown and CosmiksQLCooldown.shown, "/cql cooldowns move shows both so you can drag them")
row.GetPoint = function() return "BOTTOM", nil, "BOTTOM", 12, 300 end
row.scripts.OnDragStop(row)
CosmiksQLCooldown.GetPoint = function() return "TOP", nil, "TOP", -40, -220 end
CosmiksQLCooldown.scripts.OnDragStop(CosmiksQLCooldown)
check(ns.db.cooldowns.barPoint == "BOTTOM" and ns.db.cooldowns.barY == 300 and ns.db.cooldowns.point == "TOP" and ns.db.cooldowns.y == -220,
    "dragging them saves where they go")
SlashCmdList.COSMIKSQL("cooldowns move")
check(not CDm.moving and not CosmiksQLCooldown.shown, "...and /cql cooldowns move again finishes")
ACTIONS, ACTION_CD = {}, {}; wipe(CDm.ends); CdTick()
-- In combat the game may hide cooldown numbers: casts start our own timer from the spell's normal cooldown.
local HID2 = {}
local function H2(v) return setmetatable({ v = v }, HID2) end
local oldSec = issecretvalue
issecretvalue = function(v) return getmetatable(v) == HID2 end
BASECD = { [3044] = 6000, [17253] = 10000, [75] = 0 } -- Arcane Shot 6 s, pet Bite 10 s, Auto Shot none
ACTIONS = { [2] = { "spell", 3044, 132218 } }
ACTION_CD = { [2] = { H2(NOW), H2(6) } }
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 3044); Fire("SPELL_UPDATE_COOLDOWN"); CdTick()
check(CDm.ends["spell:3044"] and math.abs(CDm.ends["spell:3044"] - (NOW + 6)) < 0.01 and CDm.barCount == 1,
    "hidden numbers in combat: a cast still puts its icon and timer on the cooldown row")
Fire("UNIT_SPELLCAST_SUCCEEDED", "pet", "Cast-2", 17253); CdTick()
check(CDm.ends["spell:17253"] and CDm.barCount == 2, "your pet's abilities are timed too (they aren't on your bars)")
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", 75); CdTick()
check(not CDm.ends["spell:75"], "spells with no cooldown of their own aren't added")
CDm.lastShown = nil; UseAction(2)
check(CDm.lastShown and CDm.lastShown.mode == "notready" and rawget(CosmiksQLCooldown, "until_") == NOW + 6,
    "pressing it again shows the time left from our own timer")
NOW = NOW + 3; CdTick()
check(CDm.barCount == 2 and CosmiksQLCooldownBar.icons[1].time.text == "3.0", "the icon stays on the row with its timer the whole time")
NOW = NOW + 3.1; CDm.lastShown = nil; CdTick()
check(not CDm.ends["spell:3044"] and CDm.barCount == 1 and CDm.lastShown and CDm.lastShown.mode == "ready",
    "...until it's ready: then it leaves the row and pulses")
NOW = NOW + 5; CdTick()
check(CDm.barCount == 0, "the pet's goes when its 10 seconds are up")
-- What WoW Forever actually does: the cast event's spell ID is hidden too. The button you pressed tells us.
wipe(CDm.ends)
ACTION_CD = { [2] = { H2(NOW), H2(6) } }
NOW = NOW + 1; UseAction(2)
Fire("UNIT_SPELLCAST_SUCCEEDED", "player", H2("Cast-1"), H2(3044)); CdTick()
check(CDm.ends["spell:3044"] and math.abs(CDm.ends["spell:3044"] - (NOW + 6)) < 0.01,
    "hidden spell ID in the cast event: the timer starts from the button you pressed")
local firstEnd = CDm.ends["spell:3044"]
NOW = NOW + 0.5; Fire("UNIT_SPELLCAST_SUCCEEDED", "player", H2("Cast-2"), H2(75)) -- Auto Shot, firing away
check(CDm.ends["spell:3044"] == firstEnd, "...and Auto Shot firing afterwards doesn't restart it")
-- No cast events at all: the press starts it, unless the game answers with an error.
wipe(CDm.ends); CDm.castEvents = 0; TIMERS = {}
NOW = NOW + 1; UseAction(2); RunTimers()
check(CDm.ends["spell:3044"], "no cast event at all: the press itself starts the timer a moment later")
wipe(CDm.ends); TIMERS = {}
NOW = NOW + 1; UseAction(2); Fire("UI_ERROR_MESSAGE", 0, "Out of range."); RunTimers()
check(not CDm.ends["spell:3044"], "...but not when the game says no (out of range, not ready)")
-- The pet bar.
PET_ACTIONS[4] = { "Dash", 132120, 23099 }; BASECD[23099] = 30000
wipe(CDm.ends); TIMERS = {}
NOW = NOW + 1; CastPetAction(4); RunTimers()
check(CDm.ends["spell:23099"] and math.abs(CDm.ends["spell:23099"] - (NOW + 30)) < 0.01, "pressing a pet ability times it too")
PET_ACTIONS = {}
SlashCmdList.COSMIKSQL("cooldowns debug")
check(table.concat(ns.db.cooldownDebug, "\n"):find("presses seen") and table.concat(ns.db.cooldownDebug, "\n"):find("last cast event"),
    "the debug report now says what the cast events and presses looked like")
issecretvalue = oldSec; BASECD = {}; ACTIONS, ACTION_CD = {}, {}; wipe(CDm.ends); CdTick()
PRINTED = {}; SlashCmdList.COSMIKSQL("cooldowns debug")
check(ns.db.cooldownDebug and #ns.db.cooldownDebug > 1, "/cql cooldowns debug saves what the game reports")

------------------------------------------------------------------ reveal unexplored map areas
do
local MR = ns.MapReveal
local elwynn = ns.MapRevealData[1429]
check(elwynn and #elwynn > 5, "map reveal data: Elwynn Forest's map pieces are there (" .. (elwynn and #elwynn or 0) .. ")")
local totalTiles = 0
for _, o in ipairs(elwynn) do totalTiles = totalTiles + math.ceil(o[1] / 256) * math.ceil(o[2] / 256) end
local first = elwynn[1]
local firstTiles = math.ceil(first[1] / 256) * math.ceil(first[2] / 256)
EXPLORED[1429] = { { first[3], first[4], first[5] } }
MAP_SHOWN, MAP_ID = true, 1429
MR:Refresh()
check(MR.shownTiles == totalTiles - firstTiles, "the world map draws every piece you haven't explored, and leaves the explored ones to the game")
check(MR.textures[1].texture and MR.textures[1].shown, "...using the game's own map art")
SlashCmdList.COSMIKSQL("reveal")
check(not ns.db.mapReveal and MR.shownTiles == 0, "/cql reveal turns it off")
check(MR.mapCheck and not MR.mapCheck.on, "...and the box on the map follows")
MR.mapCheck.scripts.OnClick(MR.mapCheck)
check(ns.db.mapReveal and MR.mapCheck.on and MR.shownTiles > 0, "the 'Show unexplored' box on the world map turns it back on")
PLAYER_MAP = 1429; SlashCmdList.COSMIKSQL("reveal debug")
check(ns.db.revealDebug and ns.db.revealDebug[1]:find("1 explored, 1 of those match"), "/cql reveal debug checks our data against what you've explored")
MAP_SHOWN, EXPLORED = false, {}; MR:Refresh()

end
------------------------------------------------------------------ flight ETA
do
local FE = ns.FlightETA
ns.db.flightTimes = {}
TAXI = { { "Stormwind, Elwynn", "CURRENT" }, { "Lakeshire, Redridge", "REACHABLE" } }
ns:GoTo("Ariena Stormfeather", "Flight Master", 1433, 25.5, 59.4)
TakeTaxiNode(2)
ONTAXI = true; FE:Tick()
check(CosmiksQLFlight and CosmiksQLFlight.shown and CosmiksQLFlight.bar.text and CosmiksQLFlight.text.text:find("Flying to Lakeshire")
    and CosmiksQLFlight.text.text:find("~"), "on a flight: a bar says where you're going, with a first guess at the time")
check(CosmiksQLFlight.next.text:find("When you land"), "...and what the arrow points at when you land")
NOW = NOW + 75; FE:Tick()
ONTAXI = false; FE:Tick()
check(ns.db.flightTimes["Stormwind>Lakeshire"] == 75 and not CosmiksQLFlight.shown, "landing remembers how long the flight took")
TakeTaxiNode(2); ONTAXI = true; FE:Tick()
NOW = NOW + 15; FE:Tick()
check(CosmiksQLFlight.text.text:find("1:00 left") and not CosmiksQLFlight.text.text:find("~"), "next time it counts down from the real time")
ONTAXI = false; NOW = NOW + 60; FE:Tick(); TAXI = {}; ns:ClearGoTo()

end
------------------------------------------------------------------ unit frames (UI skin)
do
local function Bar()
    local b = CreateFrame("StatusBar")
    b.SetStatusBarTexture = function(self, t) self.barTexture = t end
    b.SetStatusBarColor = function(self, r, g, bb) self.barColor = { r, g, bb } end
    return b
end
PlayerFrame = CreateFrame("Button")
PlayerFrame.unit, PlayerFrame.healthbar, PlayerFrame.manabar = "player", Bar(), Bar()
PlayerFrame.PlayerFrameContainer = CreateFrame("Frame"); PlayerFrame.PlayerFrameContainer.FrameTexture = CreateFrame("Frame")
PartyFrame = CreateFrame("Frame"); PartyFrame.MemberFrame1 = CreateFrame("Button")
PartyFrame.MemberFrame1.healthbar, PartyFrame.MemberFrame1.manabar = Bar(), Bar()
ns.db.skin = true; Sk:Apply()
local ph = PlayerFrame.healthbar
check(ph.barTexture == "Interface\\Buttons\\WHITE8X8" and ph.barColor[2] > 0.6 and PlayerFrame.manabar.barColor[3] == 1,
    "unit frames: flat health bar (green) and mana bar (in its power colour)")
check(PlayerFrame.PlayerFrameContainer.FrameTexture.alpha == 0 and rawget(PlayerFrame, "cqlPanel"), "...Blizzard's frame art hidden, our dark panel behind the bars")
ph:SetStatusBarTexture("UI-HUD-UnitFrame-Player-PortraitOn-Bar-Health")
check(ph.barTexture == "Interface\\Buttons\\WHITE8X8", "...and it stays flat when the game puts its bar art back")
check(PartyFrame.MemberFrame1.healthbar.barTexture == "Interface\\Buttons\\WHITE8X8", "party frames get the same look")
ns.db.skin = false; PlayerFrame, PartyFrame = nil, nil

end
------------------------------------------------------------------ route off: follow the quests you track
do
local savedLog2, savedWatched, savedRace2 = LOG, WATCHED, RACE
RACE = "Human"; ns.Engine:Build()
PLAYER_MAP, PLAYER = 1429, { x = 0.48, y = 0.43 }
ns.QuestLocData[999030] = { "Farmer Ray", 1429, 30, 30, "Wolf Pelt", 1429, 60, 60 }
ns.QuestLocData[999031] = { "Ann", 1429, 80, 80, "Bear Claw", 1429, 20, 20 }
LOG = { { id = 999030, title = "Pelts", objs = { { "Wolf Pelt: 0/5", false } } },
        { id = 999031, title = "Claws", objs = { { "Bear Claw: 0/5", false } } } }
WATCHED = { [2] = true, [3] = true }
wipe(ns.char.focus); ns.manual = nil
SlashCmdList.COSMIKSQL("routing")
ns:Refresh(); ns.Focus:Update(); ns.Guide:Update()
check(ns.db.route == false and ns.Engine:Current() == nil, "route off: no route step is suggested")
local rt = ns:ArrowTarget()
check(rt and rt.qid == 999030 and rt.x == 60, "route off: the arrow goes to the nearest objective of the quests you track")
check(ns.Guide.frame.title.text:find("Route off") and ns.Guide.frame.current.text:find("Tracked") and ns.Guide.frame.next.text:find("Claws"),
    "route off: the guide shows the tracked quest, and your other tracked quests")
WATCHED[2] = nil; ns:Refresh(); ns.Focus:Update()
check(ns:ArrowTarget() and ns:ArrowTarget().qid == 999031, "untrack it and the arrow moves to your next tracked quest")
WATCHED = {}; ns:Refresh(); ns.Focus:Update(); ns.Guide:Update()
check(ns:ArrowTarget() == nil and ns.Guide.frame.current.text:find("Route off"), "nothing tracked: the guide says to track a quest")
PRINTED = {}; ns.Engine:Report(false)
check(PRINTED[1]:find("route is off"), "the sync report says the route is off")
SlashCmdList.COSMIKSQL("routing")
ns:Refresh()
check(ns.db.route and ns.Engine:Current() ~= nil, "route back on: the route picks up again")
ns.QuestLocData[999030], ns.QuestLocData[999031] = nil, nil
LOG, WATCHED, RACE = savedLog2, savedWatched, savedRace2; ns.Engine:Build(); ns:Refresh()

end
------------------------------------------------------------------ addon message test (friends, step 1)
do
NAMES.player = "Cosmik"
SENT_ADDON = {}; TIMERS = {}
SlashCmdList.COSMIKSQL("comm test")
check(SENT_ADDON[1] and SENT_ADDON[1][1] == "CosmiksQL" and SENT_ADDON[1][3] == "WHISPER" and SENT_ADDON[1][4] == "Cosmik",
    "/cql comm test sends an invisible test message to yourself")
for _ = 1, 4 do RunTimers() end -- the message comes back, the channel test, the 5-second check
local cr = table.concat(ns.db.commDebug or {}, "\n")
check(cr:find("prefix registered: true") and cr:find("received on WHISPER from Cosmik"), "...and saves what came back")
local gotChannel = false
for _, r in ipairs(ns.Comm.received) do if r.channel == "CHANNEL" then gotChannel = true end end
check(cr:find("hidden channel 5: sent") and gotChannel and not JOINED.CosmiksQLnet,
    "it also tests a hidden channel, and leaves it afterwards")
check(cr:find("addon messages arriving from any addon: %d+"), "...and counts every addon message that arrives")
check(#SENT_ADDON == 2 and SENT_ADDON[2][3] == "CHANNEL", "nothing is sent to anyone else (not in a party or guild)")
NAMES.player = nil

end
------------------------------------------------------------------ CosmiksQL friends
do
local FRm = ns.Friends
NAMES.player = "Cosmik"
local function From(who, text) Fire("CHAT_MSG_ADDON", "CosmiksQL", text, "WHISPER", who) end
local function LastSent() return SENT_ADDON[#SENT_ADDON] end
SENT_ADDON = {}
ns.db.friends = nil
SlashCmdList.COSMIKSQL("friend add jack")
check(ns.db.friends.list["Jack-Forever"] and ns.db.friends.list["Jack-Forever"].status == "sent"
    and LastSent()[2] == "REQ" and LastSent()[4] == "Jack-Forever", "add a friend by name: a hidden request goes to them")
From("Jack-Forever", "ACC")
check(ns.db.friends.list["Jack-Forever"].status == "friend", "...and when they accept you're friends")
From("Ann", "REQ")
check(ns.db.friends.list["Ann-Forever"].status == "incoming" and CosmiksQLFriendRequest.shown, "someone with CosmiksQL asks you: a pop-up with Accept and Decline")
click(CosmiksQLFriendRequest.accept)
check(ns.db.friends.list["Ann-Forever"].status == "friend" and LastSent()[2] == "ACC" and not CosmiksQLFriendRequest.shown, "Accept makes you friends")
check(not ns.db.friends.share, "location sharing is off until you turn it on")
local sentBefore = #SENT_ADDON
FRm:Share(true)
check(#SENT_ADDON == sentBefore, "...so nothing about where you are is sent")
PLAYER_MAP, PLAYER = 1429, { x = 0.48, y = 0.43 }
SlashCmdList.COSMIKSQL("share")
local posMsgs = 0
for i = sentBefore + 1, #SENT_ADDON do if SENT_ADDON[i][2]:find("^POS:1429:48.0:43.0:") then posMsgs = posMsgs + 1 end end
check(ns.db.friends.share and posMsgs == 2, "turn sharing on: your spot goes to your two friends, only them")
-- Their positions.
From("Jack-Forever", "POS:1429:30.0:60.0:22:HUNTER:Elwynn Forest")
local known = FRm:Known()
check(#known == 1 and known[1].label == "Jack" and known[1].x == 30 and known[1].zone == "Elwynn Forest", "a friend's location comes in")
From("Stranger-Forever", "POS:1429:10.0:10.0:20:MAGE:Elwynn Forest")
check(#FRm:Known() == 1, "locations from people who aren't your friends are ignored")
local fdot
for _, it in ipairs(ns.MapQuests:Items(1429)) do if it.kind == "friend" then fdot = it end end
check(fdot and fdot.x == 30 and fdot.friend.key == "Jack-Forever", "friends show as a dot on the world map")
ns.MinimapQuests:Collect()
local mdot
for _, it in ipairs(ns.MinimapQuests.items) do if it.kind == "friend" then mdot = it end end
check(mdot, "...and on the minimap")
-- Click a friend: the arrow takes you there, and follows them.
ns.manual = nil
ns.MapQuests:Click(fdot)
check(ns.manual and ns.manual.friend == "Jack-Forever" and ns.manual.x == 30 and ns.manual.y == 60, "clicking a friend points the arrow at them")
From("Jack-Forever", "POS:1429:35.0:62.0:22:HUNTER:Elwynn Forest")
check(ns.manual and ns.manual.x == 35 and ns.manual.y == 62, "...and the arrow follows them as they move")
From("Jack-Forever", "INST:The Deadmines:22:HUNTER")
check(FRm:Known()[1].inside == "The Deadmines", "in a dungeon only its name comes through")
-- Battle.net friends (any realm).
BNET = { { "Kay#1234", 77, "Kayla", "Other Realm" } }
BN_SENT = {}
FRm:Add("bnet:Kay#1234")
check(BN_SENT[1] and BN_SENT[1][1] == 77 and BN_SENT[1][3] == "REQ", "a Battle.net friend gets the request over Battle.net (any realm)")
Fire("BN_CHAT_MSG_ADDON", "CosmiksQL", "ACC", "WHISPER", 77)
check(ns.db.friends.list["bnet:Kay#1234"].status == "friend", "...and can accept it")
-- Whispering a friend who is offline: the game's "no player named" line is hidden.
local filter = CHAT_FILTERS.CHAT_MSG_SYSTEM
FRm:Send("Jack-Forever", "HI")
check(filter and filter(nil, "CHAT_MSG_SYSTEM", "No player named 'Jack' is currently playing.") == true, "no chat spam when a friend is offline")
-- Remove.
SlashCmdList.COSMIKSQL("friend remove jack")
check(not ns.db.friends.list["Jack-Forever"] and LastSent()[2] == "DEL" and not (ns.manual and ns.manual.friend), "remove a friend: they're told, and the arrow lets go")
SlashCmdList.COSMIKSQL("friends")
check(CosmiksQLFriends.shown and CosmiksQLFriends.rows[1].shown, "/cql friends opens the friends window with your list")
CosmiksQLFriends:Hide()
ns:ClearGoTo(); ns.db.friends = nil; BNET = {}; NAMES.player = nil

end
------------------------------------------------------------------ the options window: tabs
do
local Op = ns.Options
check(#Op.tabs == 7 and Op.tabs[1].text == "Leveling" and Op.tabs[7].text == "Friends", "options: seven tabs, Leveling to Friends")
click(Op.tabs[3])
local shownPages = 0
for _, p in ipairs(Op.pages) do if p.shown then shownPages = shownPages + 1 end end
check(Op.pages[3].shown and shownPages == 1 and ns.db.options.tab == 3, "clicking a tab shows just that page, and it's remembered")
check(Op.rows.route.desc and Op.rows.route.desc.text:find("best leveling route"), "every setting has a line saying what it does")
check(Op.rows.share and Op.buttons.friendslist and Op.buttons.cdmove and Op.buttons.cdtest, "actions are buttons (move pop-ups, example, friends list)")
click(Op.buttons.cdmove)
check(ns.Cooldowns.moving and Op.buttons.cdmove.text == "Save positions", "'Move cooldown pop-ups' turns into 'Save positions' while moving")
click(Op.buttons.cdmove)
check(not ns.Cooldowns.moving and Op.buttons.cdmove.text == "Move cooldown pop-ups", "...and back")
click(Op.tabs[1])
-- Search.
local function Found(text)
    Op:Search(text)
    local names = {}
    for _, entry in ipairs(Op.results.entries) do
        if entry.widget.shown then names[#names + 1] = entry.e.item.key or entry.e.item[1] end
    end
    return names, table.concat(names, ",")
end
local _, lag = Found("lag")
check(lag:find("farplates"), "search 'lag' finds the longer nameplate range")
local gold, goldList = Found("gold")
check(goldList:find("sell") and goldList:find("repair"), "search 'gold' finds selling greys and repairing")
local _, fog = Found("fog")
check(fog == "reveal", "search 'fog' finds Reveal unexplored areas")
local _, rep = Found("rep")
check(rep:find("repair"), "the start of a word is enough ('rep' finds repair)")
local cdl = Found("cooldown")
check(cdl[1] == "cooldowns" or cdl[1] == "cdbar", "setting names count most: 'cooldown' lists the cooldown settings first")
local _, two = Found("map markers")
check(two:find("mapquests") and not two:find("sell"), "several words: every word has to match")
local _, none = Found("xyzzy")
check(none == "" and Op.results.empty.text:find("No settings match"), "nothing matches: it says so")
Found("sell")
local sellEntry
for _, entry in ipairs(Op.results.entries) do if entry.e.item[1] == "sell" then sellEntry = entry end end
local before = ns.db.autoSell
click(sellEntry.widget)
check(ns.db.autoSell ~= before and Op.rows.sell.on == ns.db.autoSell, "a result can be ticked right there (and its tab agrees)")
click(sellEntry.widget)
check(sellEntry.text.text:find("Vendors & loot"), "each result says which tab it's on")
CosmiksQLOptionsSearch.text = "sell"
click(Op.tabs[2])
check(CosmiksQLOptionsSearch.text == "" and Op.pages[2].shown and not Op.results.shown, "clicking a tab ends the search")
Op:Search(""); click(Op.tabs[1])

end
------------------------------------------------------------------ auction house prices
do
local AHm = ns.Auction
check(AHm:Kind() == "classic", "auction house: this client's kind is detected (classic here)")
AUCTIONS = { { 2589, 20, 4000 }, { 2589, 5, 1500 }, { 2592, 1, 12000 }, { 2770, 10, 0 } } -- Linen x20 for 40s, x5 for 15s, Wool 1g20s, bid-only ore
Fire("AUCTION_HOUSE_SHOW")
check(CosmiksQLAuction and CosmiksQLAuction.shown, "opening the auction house shows the CosmiksQL prices panel beside it")
click(CosmiksQLAuction.scan)
check(AH_QUERIES[1] and AH_QUERIES[1][7] == true, "Scan all prices asks the game for a full scan")
for _ = 1, 3 do RunTimers() end
local ahFrame
for _, f in ipairs(FRAMES) do if f.events.AUCTION_ITEM_LIST_UPDATE and f.events.REPLICATE_ITEM_LIST_UPDATE then ahFrame = f end end
for _ = 1, 3 do ahFrame.scripts.OnUpdate(ahFrame, 0.1) end
local p, t = AHm:Price(2589)
check(p == 200 and t and not AHm.scanning, "the scan saves the lowest price per item (Linen: 2s each, from the cheaper stack)")
check(AHm:Price(2592) == 12000 and AHm:Price(2770) == nil, "...a single item's price, and bid-only auctions are skipped")
check(AHm:Store().lastFull, "...and remembers when the full scan was")
-- Browsing a page updates prices.
AUCTIONS = { { 2592, 2, 18000 } }
Fire("AUCTION_ITEM_LIST_UPDATE")
check(AHm:Price(2592) == 9000, "browsing: prices you see on a page are saved (Wool now 90s each)")
-- Tooltips.
local a, b = AHm:TooltipLines(2589, 10)
check(a and a:find("each") and a:find("for 10") and b:find("scanned"), "item tooltips show the price, the stack's total and how old it is")
check(AHm:TooltipLines(99999) == nil, "...and nothing for items with no price yet")
-- Selling.
SELLITEM = { "Linen Cloth", 20, 2589 }
Fire("NEW_AUCTION_UPDATE")
check(CosmiksQLAuction.sell.text:find("Selling 20 Linen Cloth") and CosmiksQLAuction.use.shown, "putting an item in the sell slot shows a suggested price")
click(CosmiksQLAuction.use)
check(MONEY_SET[BuyoutPrice] == 199 * 20 and MONEY_SET[StartPrice] and MONEY_SET[StartPrice] < MONEY_SET[BuyoutPrice],
    "Use this price fills in a buyout just under the cheapest (1 copper less each) and a lower starting bid")
SELLITEM = nil
-- Bag value.
BAGS = { [0] = { [1] = { id = 2589, quality = 1, count = 10 } } }
ITEMS[2589] = { name = "Linen Cloth", price = 13 }
local total, priced = AHm:BagValue()
check(total == 2000 and priced == 1, "bag value: what your bags would fetch at auction")
BAGS = {}
-- Scans are limited (the game allows one about every 15 minutes).
CanSendAuctionQuery = function() return true, false end
PRINTED = {}; AHm:FullScan()
check(PRINTED[1] and PRINTED[1]:find("every 15 minutes"), "too soon for another full scan: it says so")
CanSendAuctionQuery = function() return true, true end
Fire("AUCTION_HOUSE_CLOSED")
check(not CosmiksQLAuction.shown, "closing the auction house hides the panel")
SlashCmdList.COSMIKSQL("ah debug")
check(ns.db.ahDebug and ns.db.ahDebug[1]:find("kind: classic"), "/cql ah debug says which auction house this client has")
-- The price list, anywhere.
check(AHm:Store().prices[2589].nm == "Item 2589", "scans save item names with the prices")
SlashCmdList.COSMIKSQL("prices")
local pl = CosmiksQLPrices
check(pl and pl.shown, "/cql prices opens the price list anywhere")
pl.box.text = "item 25"; AHm:RefreshList()
check(pl.rows[1].shown and pl.rows[1].name.text:find("Item 2589") and pl.rows[1].price.text:find("just now"),
    "search by name: the saved price and how old it is")
pl.box.text = "nothing like this"; AHm:RefreshList()
check(not pl.rows[1].shown and pl.hint.text:find("No saved price"), "no match: it says so")
BAGS = { [0] = { [1] = { id = 2589, quality = 1, count = 15 }, [2] = { id = 2592, quality = 1, count = 1 } } }
pl.box.text = ""; AHm:RefreshList()
check(pl.rows[1].name.text:find("Item 2592") and pl.rows[2].name.text:find("x15") and pl.hint.text:find("Your bags"),
    "with nothing typed it lists your bags with prices, most valuable first")
BAGS = {}
pl:Hide()
-- The newer kind of auction house (C_AuctionHouse).
local REPL = { { 4306, 20, 20000 }, { 4306, 1, 900 } } -- Silk x20 for 2g, x1 for 9s
C_AuctionHouse = {
    ReplicateItems = function() C_Timer.After(0, function() Fire("REPLICATE_ITEM_LIST_UPDATE") end) end,
    GetNumReplicateItems = function() return #REPL end,
    GetReplicateItemInfo = function(i) local a = REPL[i + 1]; if a then return "Silk", 1, a[2], 1, true, 1, 0, 1, 1, a[3], 0, nil, nil, "x", nil, 0, a[1], true end end,
    GetBrowseResults = function() return { { itemKey = { itemID = 4338 }, minPrice = 2500, totalQuantity = 40 } } end,
}
AHm:Store().lastFull = nil
check(AHm:Kind() == "modern", "the newer auction house is detected too")
Fire("AUCTION_HOUSE_SHOW"); AHm:FullScan(); RunTimers()
for _ = 1, 3 do ahFrame.scripts.OnUpdate(ahFrame, 0.1) end
check(AHm:Price(4306) == 900, "full scan on the newer auction house (cheapest Silk: 9s)")
Fire("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check(AHm:Price(4338) == 2500, "...and browsing it saves prices too")
Fire("AUCTION_HOUSE_CLOSED")
C_AuctionHouse = nil
end

------------------------------------------------------------------ quest log cleanup
do
local CLm = ns.Cleanup
local savedRace, savedLog, savedWatched, savedLevel = RACE, LOG, WATCHED, LEVEL
RACE, LEVEL, ns.pendingLevel = "Human", 1, nil
ns.Engine:Build()
check(ns.Engine.questIds[783], "cleanup test setup: A Threat Within is on the Human route")
LOG = { { id = 783, title = "A Threat Within", objs = { { "Speak", false } } },
        { id = 999040, title = "Side Errand", objs = { { "Thing: 0/1", false } } },
        { id = 999041, title = "Finished Errand", complete = true, objs = { { "Thing: 1/1", true } } },
        { id = 999042, title = "Tracked Errand", objs = { { "Thing: 0/1", false } } } }
WATCHED = { [5] = true } -- Tracked Errand is the 4th quest (log index 5)
wipe(ns.char.focus)
ns:Refresh()
SlashCmdList.COSMIKSQL("cleanup")
local listed = {}
for _, e in ipairs(CLm.list) do listed[e.qid] = e end
check(CosmiksQLCleanup.shown and listed[999040] and listed[999041] and listed[999042] and not listed[783],
    "cleanup lists the quests that aren't on the route (route quests stay off the list)")
check(CLm.picked[999040] and not CLm.picked[999041] and not CLm.picked[999042],
    "off-route quests are ticked; ready-to-turn-in and tracked ones are not")
check(CosmiksQLCleanup.go.text == "Abandon 1 quest", "the button says how many will go")
click(CosmiksQLCleanup.go)
check(CLm.confirming and CosmiksQLCleanup.go.text:find("Yes, abandon 1") and #ABANDONED == 0, "the first click only asks to be sure; nothing is abandoned yet")
click(CosmiksQLCleanup.cancel)
check(not CLm.confirming and #ABANDONED == 0, "Cancel backs out")
click(CosmiksQLCleanup.go); click(CosmiksQLCleanup.go)
for _ = 1, 4 do RunTimers() end
check(ABANDONED[1] == 999040 and #ABANDONED == 1, "confirmed: only the ticked quest is abandoned")
check(ns.Quests.log[783] and ns.Quests.log[999041] and ns.Quests.log[999042] and not ns.Quests.log[999040], "...everything else is still in your log")
CosmiksQLCleanup:Hide()
-- WoW Forever's newer quest log: select by quest ID, then abandon.
local calls = {}
C_QuestLog.SetSelectedQuest = function(id) calls[#calls + 1] = "select:" .. id end
C_QuestLog.SetAbandonQuest = function() calls[#calls + 1] = "set" end
C_QuestLog.AbandonQuest = function() calls[#calls + 1] = "abandon" end
CLm:Abandon(999042)
check(table.concat(calls, ",") == "select:999042,set,abandon", "on the newer quest log it selects the quest by ID, then abandons it")
C_QuestLog.SetSelectedQuest, C_QuestLog.SetAbandonQuest, C_QuestLog.AbandonQuest = nil, nil, nil
RACE, LOG, WATCHED, LEVEL = savedRace, savedLog, savedWatched, savedLevel
ns.Engine:Build(); ns:Refresh()
end

------------------------------------------------------------------ camera snap-back
local cam = ns.Camera
VIEWS = { saved = {}, set = {} }
MOUSE = WorldFrame
Fire("GLOBAL_MOUSE_DOWN", "LeftButton"); NOW = NOW + 1; Fire("GLOBAL_MOUSE_UP", "LeftButton")
check(#VIEWS.saved == 0 and #VIEWS.set == 0, "camera snap is off by default")
SlashCmdList.COSMIKSQL("camera")
check(ns.db.cameraSnap and CVARS.cameraViewBlendStyle == "2", "/cql camera turns it on and makes view changes instant")
Fire("GLOBAL_MOUSE_DOWN", "LeftButton"); NOW = NOW + 1; Fire("GLOBAL_MOUSE_UP", "LeftButton")
check(VIEWS.saved[1] == 5 and VIEWS.set[1] == 5, "left-drag on the world: camera saved on press, snapped back on release")
VIEWS = { saved = {}, set = {} }
Fire("GLOBAL_MOUSE_DOWN", "LeftButton"); NOW = NOW + 0.05; Fire("GLOBAL_MOUSE_UP", "LeftButton")
check(VIEWS.set[1] == 5, "a very quick drag snaps back too")
VIEWS = { saved = {}, set = {} }
RIGHT_DOWN = true
Fire("GLOBAL_MOUSE_DOWN", "LeftButton"); NOW = NOW + 1; Fire("GLOBAL_MOUSE_UP", "LeftButton")
RIGHT_DOWN = false
check(#VIEWS.set == 0, "steering with right-click held doesn't snap")
MOUSE = CosmiksQLGuide
Fire("GLOBAL_MOUSE_DOWN", "LeftButton"); NOW = NOW + 1; Fire("GLOBAL_MOUSE_UP", "LeftButton")
check(#VIEWS.set == 0, "dragging a window doesn't touch the camera")
MOUSE = nil
SlashCmdList.COSMIKSQL("camera")
check(not ns.db.cameraSnap and CVARS.cameraViewBlendStyle == "1", "turning it off puts the game's setting back")

------------------------------------------------------------------ damage meter
local meter = ns.Meter
local function Log(sub, sguid, sname, sflags, dguid, ...)
    CLEU = { 0, sub, false, sguid, sname, sflags, 0, dguid or "Creature-0-1-2-3-299-0", "Wolf", 0x848, 0, ... }
    meter:OnCombatLog(unpack(CLEU))
end
local cleuAsked = false
for _, f in ipairs(FRAMES) do if f.events.COMBAT_LOG_EVENT_UNFILTERED then cleuAsked = true end end
check(meter.blocked and not cleuAsked, "Forever: the meter never asks for the combat log (that's what the game blocks)")
check(ns.Options.rows.meter == nil, "Forever without meter data: no damage meter option")
PRINTED = {}; SlashCmdList.COSMIKSQL("dps")
check(not meter.frame:IsShown() and PRINTED[#PRINTED]:find("can't run a damage meter"), "no meter data and no combat log: /cql dps explains why")
Fire("ADDON_ACTION_FORBIDDEN", "CosmiksQL", "SomeProtectedThing()")
check(PRINTED[#PRINTED]:find("SomeProtectedThing"), "if the game blocks a call, CosmiksQL says which one")
-- The rest runs as Classic Era, where addons can read the combat log.
WOW_PROJECT_ID = 2
check(meter:CanRead(), "Classic Era: the meter can read the combat log")
meter.blocked = false
SlashCmdList.COSMIKSQL("dps")
check(meter.frame:IsShown(), "/cql dps shows the meter")
meter:Reset()
local ME, PAL, PET = "Player-1-AAA", "Player-1-BBB", "Pet-0-1-2-3-416-0"
NOW = 1000
Log("SWING_DAMAGE", ME, "Cosmik", 0x511, nil, 100)
Log("SPELL_DAMAGE", ME, "Cosmik", 0x511, nil, 133, "Fireball", 4, 300)
Log("SPELL_PERIODIC_DAMAGE", PAL, "Jack", 0x512, nil, 589, "Shadow Word: Pain", 32, 200)
Log("SPELL_DAMAGE", "Creature-0-1-2-3-299-0", "Wolf", 0xa48, ME, 1, "Bite", 1, 999)
Log("SPELL_SUMMON", ME, "Cosmik", 0x511, PET, 688, "Summon Imp", 32)
Log("SPELL_DAMAGE", PET, "Imp", 0x1111, nil, 3110, "Firebolt", 4, 50)
NOW = 1010; meter:EndFight()
local rows, sum, secs = meter:Rows(meter.current, "damage")
check(#rows == 2 and rows[1].name == "Cosmik" and rows[1].total == 450 and rows[2].total == 200, "meter: your damage and party damage, enemies ignored, pet counts for you")
check(secs == 10 and rows[1].perSecond == 45 and math.floor(rows[1].share + 0.5) == 69, "meter: DPS over the fight's length and share of the total")
check(rows[1].actor.spells.damage["Firebolt (pet)"] == 50 and rows[1].actor.spells.damage.Melee == 100, "meter: spell breakdown, pet spells marked")
meter:Refresh()
check(meter.frame.bars[1].rank.text == "1." and meter.frame.bars[1].name.text == "Cosmik" and meter.frame.bars[1].total.text == "450 (69.2%)" and meter.frame.bars[1].shown and not meter.frame.bars[3].shown,
    "meter window: one bar per player, total and share")
Log("SPELL_HEAL", PAL, "Jack", 0x512, ME, 2061, "Flash Heal", 2, 500, 120)
local heals = meter:Rows(meter.current, "healing")
check(#heals == 1 and heals[1].total == 380, "meter: healing counts without overhealing")
NOW = 1100; Fire("PLAYER_REGEN_DISABLED")
Log("SWING_DAMAGE", ME, "Cosmik", 0x511, nil, 70)
local cur = meter:Rows(meter.current, "damage")
local all = meter:Rows(meter.overall, "damage")
check(#cur == 1 and cur[1].total == 70 and all[1].total == 520, "meter: a new fight starts fresh; overall keeps adding up")
meter:NextMode(); meter:NextSegment()
check(ns.db.meter.mode == "healing" and ns.db.meter.segment == "overall", "meter: title switches to healing, fight label to overall")
meter:NextMode(); meter:NextSegment()
NOW = NOW + 10; meter:Tick()
check(not meter.inFight, "meter: a fight ends 5 seconds after the last hit when you're out of combat")
check(meter.Short(1234) == "1234" and meter.Short(45600) == "45.6K" and meter.Short(2500000) == "2.50M", "meter: number formatting")
SlashCmdList.COSMIKSQL("dps")
check(not meter.frame:IsShown(), "/cql dps hides it again")
WOW_PROJECT_ID = 18

-- The game's own meter data (C_DamageMeter), as on Forever.
Enum = Enum or {}
Enum.DamageMeterSessionType = { Overall = 0, Current = 1, Expired = 2 }
Enum.DamageMeterType = { DamageDone = 0, Dps = 1, HealingDone = 2, Hps = 3, Absorbs = 4, Interrupts = 5, Dispels = 6, DamageTaken = 7 }
METER = { [1] = { [0] = { maxAmount = 900, totalAmount = 1500, combatSources = {
    { name = "Jack", classFilename = "PRIEST", specIconID = 136207, totalAmount = 600, amountPerSecond = 60, sourceGUID = "Player-1-BBB" },
    { name = "Cosmik", classFilename = "MAGE", specIconID = 135932, totalAmount = 900, amountPerSecond = 90, sourceGUID = "Player-1-AAA", isLocalPlayer = true },
    { name = "Idle", classFilename = "ROGUE", totalAmount = 0, amountPerSecond = 0 } } } }, [0] = {} }
METER_CALLS, METER_RESETS, SPELL_ARGS = {}, 0, nil
C_DamageMeter = {
    GetCombatSessionFromType = function(st, mt) METER_CALLS[#METER_CALLS + 1] = { st, mt }; return (METER[st] or {})[mt] or { combatSources = {} } end,
    GetCombatSessionSourceFromType = function(st, mt, guid)
        SPELL_ARGS = { st, mt, guid }
        return { combatSpells = { { spellID = 133, totalAmount = 700 }, { spellID = 116, totalAmount = 200 } } }
    end,
    ResetAllCombatSessions = function() METER_RESETS = METER_RESETS + 1 end,
}
C_Spell = { GetSpellName = function(id) return ({ [133] = "Fireball", [116] = "Frostbolt" })[id] end }
ns.db.meter.mode, ns.db.meter.segment, ns.db.meter.shown = "damage", "current", false
check(meter:Native() and meter:Available() and not meter:CanRead(), "game meter data: used when the game has it, never the combat log")
meter:Toggle()
check(meter.frame:IsShown(), "game meter data: /cql dps opens the meter on Forever")
local b1, b2 = meter.frame.bars[1], meter.frame.bars[2]
check(b1.rank.text == "1." and b1.name.text == "Cosmik" and b1.total.text == "900 (60.0%)" and b2.name.text == "Jack"
    and not meter.frame.bars[3].shown, "game meter data: sorted bars with total (DPS, share); empty rows dropped")
check(METER_CALLS[#METER_CALLS][1] == 1 and METER_CALLS[#METER_CALLS][2] == 0, "game meter data: asks for this fight's damage done")
meter:ShowSpells(b1)
check(SPELL_ARGS and SPELL_ARGS[3] == "Player-1-AAA", "game meter data: hover asks for that player's spells")
-- The first instant of a fight: per second is enormous or infinite. Never a long string of digits.
check(meter.Short(5e9) == "5.00B" and meter.Short(1 / 0) == "-" and meter.Short(0 / 0) == "-" and meter.Short(3e13) == ">999B",
    "huge, infinite and not-a-number values stay short")
local savedSrc = METER[1][0]
METER[1][0] = { maxAmount = 900, totalAmount = 900, durationSeconds = 0.01, combatSources = {
    { name = "Cosmik", classFilename = "MAGE", totalAmount = 900, amountPerSecond = 90000, sourceGUID = "Player-1-AAA" } } }
meter:Refresh()
check(b1.total.text == "900 (100.0%)", "bars show the total and share only")
METER[1][0] = savedSrc; meter:Refresh()
meter:NextMode(); local m1 = ns.db.meter.mode
meter:NextMode(-1); meter:NextMode(-1); local m2 = ns.db.meter.mode
check(m1 == "healing" and m2 == "dispels", "meter modes: click for next, right-click for previous (wraps around)")
ns.db.meter.mode = "taken"; meter:Refresh()
check(METER_CALLS[#METER_CALLS][2] == 7 and meter.frame.empty.text:find("damage taken"), "meter: damage taken mode asks the game for it")
ns.db.meter.mode = "damage"; meter:NextSegment()
check(METER_CALLS[#METER_CALLS][1] == 0, "meter: overall asks the game for the whole session")
meter:NextSegment()
-- In combat the game hands over hidden numbers: no math on them, straight onto bars and text.
local SECRET = {}
local function S(v) return setmetatable({ v = v }, SECRET) end
issecretvalue = function(v) return getmetatable(v) == SECRET end
AbbreviateNumbers = function(v) return issecretvalue(v) and "~" .. v.v or tostring(v) end
local hiddenName = S("Cosmik")
METER[1][0] = { maxAmount = S(900), totalAmount = S(1500), combatSources = {
    { name = hiddenName, classFilename = S("MAGE"), specIconID = S(135932), totalAmount = S(900), amountPerSecond = S(90), sourceGUID = S("Player-1-AAA") },
    { name = S("Jack"), classFilename = "PRIEST", totalAmount = S(600), amountPerSecond = S(60), sourceGUID = S("Player-1-BBB") } } }
-- Like the game: looking a hidden value up in a table is an error.
local function Strict(t) return setmetatable({}, { __index = function(_, k)
    if issecretvalue(k) then error("attempt to index with a secret value") end
    return t[k] end }) end
local oldColors, oldCoords = RAID_CLASS_COLORS, CLASS_ICON_TCOORDS
RAID_CLASS_COLORS, CLASS_ICON_TCOORDS = Strict(RAID_CLASS_COLORS or {}), Strict(CLASS_ICON_TCOORDS or {})
ns.db.errors = nil
meter:Refresh()
check(ns.db.errors == nil, "in combat: hidden class and spec values don't break the meter")
RAID_CLASS_COLORS, CLASS_ICON_TCOORDS = oldColors, oldCoords
check(b1.shown and b1.name.text == hiddenName and b1.total.text == "~900" and b1.rate.text == "" and b2.shown,
    "in combat: hidden numbers go straight onto the bars and text, in the game's order")
SPELL_ARGS = nil; meter:ShowSpells(b1)
check(SPELL_ARGS == nil, "in combat: hidden player IDs are never passed back to the game")
issecretvalue, AbbreviateNumbers = nil, nil
-- After the fight the game files it under a session ID and the current slot is empty.
METER[1][0] = { combatSources = {} }
local ID_ARGS
C_DamageMeter.GetAvailableCombatSessions = function() return { { sessionID = 3 }, { sessionID = 7 } } end
C_DamageMeter.GetCombatSessionFromID = function(id, mt)
    if id ~= 7 then return { combatSources = {} } end
    return { maxAmount = 500, totalAmount = 500, combatSources = {
        { name = "Cosmik", classFilename = "MAGE", totalAmount = 500, amountPerSecond = 50, sourceGUID = "Player-1-AAA" } } }
end
C_DamageMeter.GetCombatSessionSourceFromID = function(id, mt, guid) ID_ARGS = { id, mt, guid }; return { combatSpells = {} } end
meter:Refresh()
check(b1.shown and b1.name.text == "Cosmik" and b1.total.text == "500 (100.0%)" and not b2.shown,
    "after the fight: shows the newest finished fight instead of the empty current slot")
meter:ShowSpells(b1)
check(ID_ARGS and ID_ARGS[1] == 7 and ID_ARGS[3] == "Player-1-AAA", "after the fight: hover asks for spells from that fight")
GetBuildInfo = GetBuildInfo or function() return "1.60.1", "1", "", 16001 end
meter:Debug()
check(type(ns.db.meterDebug) == "table" and #ns.db.meterDebug > 5
    and table.concat(ns.db.meterDebug, "\n"):find("FromID 7: max=500"), "/cql dps debug saves what the game returns")
meter:Reset()
check(METER_RESETS == 1, "meter Reset clears the game's meter data too")
C_DamageMeter, C_Spell = nil, nil
meter.frame:Hide(); ns.db.meter.shown = false

------------------------------------------------------------------ modern quest API (WoW Forever)
FRAMES = {}; TIMERS = {}; RACE = "Human"; LEVEL = 3
CosmiksQLDB, CosmiksQLCharDB = nil, nil
COMPLETED = { [783] = true }
local modernLog = {
    { questID = 7, title = "Kobold Camp Cleanup", done = false },
    { questID = 5261, title = "Eagan Peltskinner", done = true, hidden = true }, -- e.g. collapsed
}
C_QuestLog.GetNumQuestLogEntries = function() return 1 end
C_QuestLog.GetInfo = function(i)
    if i == 1 then return { title = modernLog[1].title, questID = 7, isHeader = false, level = 2 } end
end
C_QuestLog.IsOnQuest = function(id) for _, q in ipairs(modernLog) do if q.questID == id then return true end end return false end
C_QuestLog.IsComplete = function(id) for _, q in ipairs(modernLog) do if q.questID == id then return q.done end end return false end
C_QuestLog.IsFailed = function() return false end
C_QuestLog.GetTitleForQuestID = function(id) for _, q in ipairs(modernLog) do if q.questID == id then return q.title end end end
C_QuestLog.GetQuestObjectives = function(id)
    if id == 7 then return { { text = "Kobold Vermin slain: 4/10", finished = false } } end
    return {}
end
local ns2 = LoadAddon()
Fire("ADDON_LOADED", "CosmiksQL"); Fire("PLAYER_LOGIN"); settle()
check(ns2.Quests.log[7] and ns2.Quests.log[7].objectives[1].text:find("4/10"), "modern API: reads objectives by quest ID")
check(ns2.Quests.log[5261] ~= nil, "modern API: finds route quests missing from the visible list")
check(ns2.Engine:Current().type == "turnin" and ns2.Engine:Current().qid == 5261, "modern API: sync lands on Turn in Eagan Peltskinner")
-- A feature that fails at login must not stop the route and arrow.
local ns3 = LoadAddon()
ns3.Meter.Enable = function() error("boom") end
Fire("ADDON_LOADED", "CosmiksQL"); Fire("PLAYER_LOGIN"); settle()
check(ns3.ready and ns3.Engine:Current().qid == 5261, "a feature failing at login doesn't stop the route syncing")
check(ns3.db.errors and ns3.db.errors[1]:find("damage meter") and ns3.db.errors[1]:find("boom"), "...and its error is saved for fixing")

print(fails == 0 and "ALL PASSED" or (fails .. " FAILED"))
