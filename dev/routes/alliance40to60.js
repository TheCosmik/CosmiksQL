// Alliance 40-60, shared by every race. Continent blocks keep boat trips down:
//   Kalimdor (40-46): Tanaris -> Feralas
//   Eastern Kingdoms (46-50): Hinterlands -> Searing Gorge
//   Kalimdor (49-56): Un'Goro -> Felwood -> Winterspring
//   Eastern Kingdoms (56-60): Burning Steppes -> Western Plaguelands -> Eastern Plaguelands
// Elite, group, dungeon, profession and raid-attunement quests are left out.
// F(npcId, ...) steps stand on a flight master from the data.
const { A, C, T, G, L, F } = require("./dsl");

function tanaris() {
  return {
    id: "tanaris", name: "Tanaris (40-44)", area: 440, fill: {},
    steps: [
      A(1690, "Wastewander Justice", { note: "From Booty Bay take the boat to Ratchet, then run south through the Barrens and Thousand Needles to Gadgetzan." }),
      A(1707, "Water Pouch Bounty"),
      A(2781, "WANTED: Caliph Scorpidsting"),
      A(8365, "Pirate Hats Ahoy!"),
      A(8366, "Southsea Shakedown"),
      A(2875, "WANTED: Andre Firebeard"),
      C(8365, "Pirate Hats Ahoy!"),
      C(8366, "Southsea Shakedown"),
      C(2875, "WANTED: Andre Firebeard"),
      T(8365, "Pirate Hats Ahoy!"),
      T(8366, "Southsea Shakedown"),
      T(2875, "WANTED: Andre Firebeard"),
      C(1690, "Wastewander Justice"),
      C(1707, "Water Pouch Bounty"),
      C(2781, "WANTED: Caliph Scorpidsting"),
      T(1690, "Wastewander Justice"),
      A(1691, "More Wastewander Justice"),
      T(1707, "Water Pouch Bounty"),
      T(2781, "WANTED: Caliph Scorpidsting"),
      A(5863, "The Dunemaul Compound"),
      A(2605, "The Thirsty Goblin"),
      C(1691, "More Wastewander Justice"),
      C(5863, "The Dunemaul Compound"),
      C(2605, "The Thirsty Goblin"),
      T(1691, "More Wastewander Justice"),
      T(5863, "The Dunemaul Compound"),
      T(2605, "The Thirsty Goblin"),
      A(2606, "In Good Taste"),
      T(2606, "In Good Taste"),
      A(2641, "Sprinkle's Secret Ingredient"),
      C(2641, "Sprinkle's Secret Ingredient"),
      T(2641, "Sprinkle's Secret Ingredient"),
      A(2661, "Delivery for Marin"),
      T(2661, "Delivery for Marin"),
    ],
  };
}

function feralas() {
  return {
    id: "feralas", name: "Feralas (44-47)", area: 357, fill: {},
    steps: [
      A(7721, "Fuel for the Zapping"),
      A(2866, "The Ruins of Solarsal", { note: "Take the ferry from the coast to Feathermoon Stronghold." }),
      A(4124, "The Missing Courier"),
      A(2982, "The High Wilderness"),
      T(4124, "The Missing Courier"),
      A(4125, "The Missing Courier"),
      T(2866, "The Ruins of Solarsal"),
      A(2867, "Return to Feathermoon Stronghold"),
      T(2867, "Return to Feathermoon Stronghold"),
      A(3130, "Against the Hatecrest"),
      T(3130, "Against the Hatecrest"),
      A(2869, "Against the Hatecrest"),
      C(2869, "Against the Hatecrest"),
      T(2869, "Against the Hatecrest"),
      A(2870, "Against Lord Shalzaru"),
      C(2870, "Against Lord Shalzaru"),
      T(2870, "Against Lord Shalzaru"),
      C(7721, "Fuel for the Zapping"),
      T(7721, "Fuel for the Zapping"),
      T(4125, "The Missing Courier"),
      A(4127, "Boat Wreckage"),
      C(2982, "The High Wilderness"),
      A(2844, "The Giant Guardian"),
      T(2844, "The Giant Guardian"),
      A(2845, "Wandering Shay"),
      C(2845, "Wandering Shay", { at: [42.4, 22.0], note: "Escort Shay to Rockbiter. Ring Shay's Bell if she wanders off." }),
      T(2845, "Wandering Shay"),
      T(4127, "Boat Wreckage"),
      T(2982, "The High Wilderness"),
      A(4129, "The Knife Revealed"),
      T(4129, "The Knife Revealed"),
      A(4130, "Psychometric Reading"),
      T(4130, "Psychometric Reading"),
      A(4131, "The Woodpaw Gnolls"),
      T(4131, "The Woodpaw Gnolls"),
      A(4135, "The Writhing Deep"),
      T(4135, "The Writhing Deep"),
      A(4265, "Freed from the Hive"),
      A(2969, "Freedom for All Creatures"),
      T(2969, "Freedom for All Creatures", { note: "Escort Kindal's sprite darters, then turn in." }),
      A(2970, "Doling Justice"),
      C(2970, "Doling Justice"),
      T(2970, "Doling Justice"),
      T(4265, "Freed from the Hive"),
      A(4266, "A Hero's Welcome"),
      T(4266, "A Hero's Welcome"),
      F(8019, "Theramore, then take the boat to Menethil Harbor"),
    ],
  };
}

function hinterlands() {
  return {
    id: "hinterlands", name: "The Hinterlands (47-48)", area: 47, fill: {},
    steps: [
      A(2988, "Witherbark Cages", { note: "Fly to Southshore in Hillsbrad and ride north-east to Aerie Peak." }),
      A(2877, "Skulk Rock Clean-up"),
      C(2988, "Witherbark Cages"),
      C(2877, "Skulk Rock Clean-up"),
      T(2988, "Witherbark Cages"),
      T(2877, "Skulk Rock Clean-up"),
      A(2989, "The Altar of Zul"),
      C(2989, "The Altar of Zul"),
      T(2989, "The Altar of Zul"),
      F(8018, "Ironforge, then ride to Thorium Point in the Searing Gorge"),
    ],
  };
}

function searingGorge() {
  return {
    id: "searing", name: "Searing Gorge (48-50)", area: 51, fill: {},
    steps: [
      A(7723, "Curse These Fat Fingers"),
      A(7724, "Fiery Menace!"),
      A(7727, "Incendosaurs? Whateverosaur is More Like It"),
      A(7728, "STOLEN: Smithing Tuyere and Lookout's Spyglass"),
      A(7729, "JOB OPPORTUNITY: Culling the Competition"),
      A(7722, "What the Flux?"),
      A(3441, "Divine Retribution"),
      T(3441, "Divine Retribution"),
      A(3442, "The Flawless Flame"),
      C(7723, "Curse These Fat Fingers"),
      C(7724, "Fiery Menace!"),
      C(7727, "Incendosaurs? Whateverosaur is More Like It"),
      C(7728, "STOLEN: Smithing Tuyere and Lookout's Spyglass"),
      C(7729, "JOB OPPORTUNITY: Culling the Competition"),
      C(7722, "What the Flux?"),
      C(3442, "The Flawless Flame"),
      T(7723, "Curse These Fat Fingers"),
      T(7724, "Fiery Menace!"),
      T(7727, "Incendosaurs? Whateverosaur is More Like It"),
      T(7728, "STOLEN: Smithing Tuyere and Lookout's Spyglass"),
      T(7729, "JOB OPPORTUNITY: Culling the Competition"),
      T(7722, "What the Flux?"),
      T(3442, "The Flawless Flame"),
      A(3443, "Forging the Shaft"),
      C(3443, "Forging the Shaft"),
      T(3443, "Forging the Shaft"),
      F(2941, "Ironforge, then the tram to Stormwind and a boat or flight back to Kalimdor (Un'Goro: fly to Gadgetzan and ride west)"),
    ],
  };
}

function ungoro() {
  return {
    id: "ungoro", name: "Un'Goro Crater (49-52)", area: 490, fill: {},
    steps: [
      A(3881, "Expedition Salvation"),
      A(4141, "Muigin and Larion"),
      A(4492, "Lost!"),
      A(4501, "Beware of Pterrordax"),
      C(4141, "Muigin and Larion"),
      C(4501, "Beware of Pterrordax"),
      C(3881, "Expedition Salvation"),
      A(3844, "It's a Secret to Everybody"),
      T(3844, "It's a Secret to Everybody"),
      A(3845, "It's a Secret to Everybody"),
      C(3845, "It's a Secret to Everybody", { at: [63.1, 69.1], note: "Take everything from the small pack by the wrecked raft." }),
      T(3845, "It's a Secret to Everybody"),
      A(4290, "The Fare of Lar'korwi"),
      A(4289, "The Apes of Un'Goro"),
      C(4290, "The Fare of Lar'korwi"),
      T(4290, "The Fare of Lar'korwi"),
      C(4289, "The Apes of Un'Goro"),
      T(4289, "The Apes of Un'Goro"),
      T(4492, "Lost!"),
      A(4491, "A Little Help From My Friends"),
      T(4491, "A Little Help From My Friends", { note: "Escort Ringo to Marshal's Refuge; use the canteen when he faints." }),
      A(974, "Finding the Source"),
      C(974, "Finding the Source"),
      T(974, "Finding the Source"),
      A(980, "The New Springs"),
      T(3881, "Expedition Salvation"),
      T(4141, "Muigin and Larion"),
      T(4501, "Beware of Pterrordax"),
      A(3908, "It's a Secret to Everybody"),
      F(10583, "Astranaar in Ashenvale, then ride east to Talrendis Point in Azshara"),
    ],
  };
}

// Azshara's quests are filled in from the data (fill: {}).
function azshara() {
  return {
    id: "azshara", name: "Azshara (51-52)", area: 16, fill: {},
    steps: [
      G("Talrendis Point, the Alliance camp in western Azshara", 11.9, 77.6),
      F(12577, "Astranaar, then ride north into Felwood to the Emerald Sanctuary"),
    ],
  };
}

function felwood() {
  return {
    id: "felwood", name: "Felwood (52-54)", area: 361, fill: {},
    steps: [
      A(5155, "Forces of Jaedenar", { note: "The Emerald Sanctuary, in southern Felwood." }),
      A(5156, "Verifying the Corruption"),
      A(4421, "The Corruption of the Jadefire"),
      A(8460, "Timbermaw Ally"),
      C(8460, "Timbermaw Ally"),
      T(8460, "Timbermaw Ally"),
      C(5155, "Forces of Jaedenar"),
      C(4421, "The Corruption of the Jadefire"),
      T(5155, "Forces of Jaedenar"),
      T(4421, "The Corruption of the Jadefire"),
      A(4906, "Further Corruption"),
      C(5156, "Verifying the Corruption"),
      C(4906, "Further Corruption"),
      T(5156, "Verifying the Corruption"),
      T(4906, "Further Corruption"),
      A(8462, "Speak to Nafien"),
      T(8462, "Speak to Nafien", { note: "Ride north through Felwood to Timbermaw Hold." }),
      A(8461, "Deadwood of the North"),
      C(8461, "Deadwood of the North"),
      T(8461, "Deadwood of the North"),
      G("Go through the Timbermaw tunnel north into Winterspring", 65.0, 3.0),
    ],
  };
}

function winterspring() {
  return {
    id: "winterspring", name: "Winterspring (54-56)", area: 618, fill: {},
    steps: [
      T(980, "The New Springs"),
      T(3908, "It's a Secret to Everybody"),
      A(4842, "Strange Sources"),
      A(3783, "Are We There, Yeti?", { note: "Everlook." }),
      A(5244, "The Ruins of Kel'Theril"),
      T(5244, "The Ruins of Kel'Theril"),
      A(5245, "Troubled Spirits of Kel'Theril"),
      C(3783, "Are We There, Yeti?"),
      C(4842, "Strange Sources"),
      T(3783, "Are We There, Yeti?"),
      A(977, "Are We There, Yeti?"),
      C(977, "Are We There, Yeti?"),
      T(977, "Are We There, Yeti?"),
      T(4842, "Strange Sources"),
      C(5245, "Troubled Spirits of Kel'Theril"),
      F(11138, "Gadgetzan in Tanaris, then ride west through Un'Goro Crater and south into Silithus"),
    ],
  };
}

function burningSteppes() {
  return {
    id: "steppes", name: "Burning Steppes (56-57)", area: 46, fill: {},
    steps: [
      A(3823, "Extinguish the Firegut", { note: "Morgan's Vigil, on the east side of the Burning Steppes (fly from Lakeshire or ride north from Redridge)." }),
      A(4283, "FIFTY! YEP!"),
      C(3823, "Extinguish the Firegut"),
      C(4283, "FIFTY! YEP!"),
      T(3823, "Extinguish the Firegut"),
      T(4283, "FIFTY! YEP!"),
      A(3824, "Gor'tesh the Brute Lord"),
      C(3824, "Gor'tesh the Brute Lord"),
      T(3824, "Gor'tesh the Brute Lord"),
      A(3825, "Ogre Head On A Stick = Party"),
      C(3825, "Ogre Head On A Stick = Party"),
      T(3825, "Ogre Head On A Stick = Party"),
      F(2299, "Southshore in Hillsbrad, then ride north to Chillwind Camp in the Western Plaguelands"),
    ],
  };
}

function westernPlaguelands() {
  return {
    id: "wpl", name: "Western Plaguelands (57-58)", area: 28, fill: {},
    steps: [
      A(5903, "A Plague Upon Thee", { note: "Chillwind Camp." }),
      A(5142, "Little Pamela"),
      A(4984, "The Wildlife Suffers Too"),
      A(6004, "Unfinished Business"),
      C(5903, "A Plague Upon Thee"),
      C(4984, "The Wildlife Suffers Too"),
      C(6004, "Unfinished Business"),
      T(6004, "Unfinished Business"),
      A(6023, "Unfinished Business"),
      C(6023, "Unfinished Business"),
      T(6023, "Unfinished Business"),
      A(6025, "Unfinished Business"),
      C(6025, "Unfinished Business"),
      T(6025, "Unfinished Business"),
      T(4984, "The Wildlife Suffers Too"),
      A(4985, "The Wildlife Suffers Too"),
      C(4985, "The Wildlife Suffers Too"),
      T(4985, "The Wildlife Suffers Too"),
      T(5903, "A Plague Upon Thee"),
      A(5904, "A Plague Upon Thee"),
      T(5904, "A Plague Upon Thee"),
      A(6389, "A Plague Upon Thee"),
      T(6389, "A Plague Upon Thee"),
    ],
  };
}

function easternPlaguelands() {
  return {
    id: "epl", name: "Eastern Plaguelands (58-60)", area: 139, fill: {},
    steps: [
      A(5542, "Demon Dogs", { note: "Tirion Fordring's house, just inside the Eastern Plaguelands from the west." }),
      A(5543, "Blood Tinged Skies"),
      A(5544, "Carrion Grubbage"),
      T(5142, "Little Pamela"),
      C(5542, "Demon Dogs"),
      C(5543, "Blood Tinged Skies"),
      C(5544, "Carrion Grubbage"),
      T(5245, "Troubled Spirits of Kel'Theril"),
      A(5246, "Fragments of the Past"),
      C(5246, "Fragments of the Past"),
      T(5246, "Fragments of the Past"),
      A(6021, "Zaeldarr the Outcast"),
      C(6021, "Zaeldarr the Outcast"),
      T(6021, "Zaeldarr the Outcast"),
      T(5542, "Demon Dogs"),
      T(5543, "Blood Tinged Skies"),
      T(5544, "Carrion Grubbage"),
      A(5742, "Redemption"),
      T(5742, "Redemption", { note: "Listen to Tirion's story." }),
      L(60, { note: "Finish level 60 in the Eastern Plaguelands. Congratulations!" }),
    ],
  };
}

module.exports = {
  shared: () => [require("./fillzones").thousandNeedles(), tanaris(), feralas(), hinterlands(), require("./fillzones").ironforge(), searingGorge(), ungoro(), azshara(), felwood(), winterspring(), require("./fillzones").tanarisLate(), require("./fillzones").silithus(), require("./fillzones").ironforgeLate(), require("./fillzones").stormwindLate(),
    burningSteppes(), westernPlaguelands(), easternPlaguelands()],
};
