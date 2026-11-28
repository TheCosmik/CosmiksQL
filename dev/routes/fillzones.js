// Zones whose quests come entirely from the data (fill: {}). Each section only sets where you
// arrive and how you leave; build-routes.js adds every worthwhile solo quest found there (and
// queues the parts of cross-zone quests into the next few zones).
const { G, F } = require("./dsl");

const zone = (id, name, area, arrive, leave) => ({ id, name, area, fill: {}, steps: [arrive, ...(leave ? [leave] : [])] });

module.exports = {
  // Human 14-16: Thelsamar in Loch Modan, then back west to Redridge.
  lochModanHuman: () => zone("lochmodan_h", "Loch Modan (14-16)", 38,
    G("Thelsamar in Loch Modan", 34.2, 47.8, { note: "Take the Deeprun Tram from Stormwind to Ironforge, then ride east through Dun Morogh to Loch Modan." }),
    F(1572, "Ironforge, take the tram to Stormwind, then ride east to Redridge")),

  // Dwarf/Gnome 16-17: Sentinel Hill in Westfall before Redridge.
  westfallDwarf: () => zone("westfall_d", "Westfall (16-17)", 40,
    G("Sentinel Hill in Westfall", 56.3, 47.5, { note: "Fly to Ironforge, take the Deeprun Tram to Stormwind, then ride west through Elwynn into Westfall." }),
    G("Ride east through Elwynn to Redridge", 62.0, 52.0)),

  // 30-33, next to Hillsbrad.
  arathi: () => zone("arathi", "Arathi Highlands (31-33)", 45,
    G("Refuge Pointe in Arathi", 45.8, 47.6)),
  alterac: () => zone("alterac", "Alterac Mountains (31-33)", 36,
    G("The Alterac foothills north of Southshore", 58.3, 67.9)),

  // 54-56, after Winterspring.
  silithus: () => zone("silithus", "Silithus (54-56)", 1377,
    G("Cenarion Hold in Silithus", 51.1, 38.3, { note: "Ride south out of Un'Goro through the pass into Silithus." }),
    F(15177, "Theramore, take the boat to Menethil Harbor, then fly to Ironforge")),

  // Late stops on the way: Gadgetzan before Silithus, Ironforge and Stormwind before the
  // Burning Steppes. They pick up the 50s quests that start in those towns.
  tanarisLate: () => zone("tanaris_late", "Gadgetzan (stop)", 440,
    G("Gadgetzan: pick up quests while you pass through", 51.0, 29.3, { note: "Fly from Everlook to Gadgetzan." }),
    G("Ride west into Un'Goro Crater, then south into Silithus", 15.0, 30.0)),
  ironforgeLate: () => zone("ironforge_late", "Ironforge (stop)", 1537,
    G("Ironforge: pick up quests while you pass through", 55.5, 47.7)),
  stormwindLate: () => zone("stormwind_late", "Stormwind (stop)", 1519,
    G("Stormwind: pick up quests while you pass through (take the Deeprun Tram from Ironforge)", 66.3, 62.1),
    F(352, "Morgan's Vigil in the Burning Steppes")),

  // City stops on flights the route already takes: pick up city-started quests whose
  // objectives are in the next few zones.
  ironforge: () => zone("ironforge", "Ironforge (stop)", 1537,
    G("Ironforge: pick up quests while you pass through", 55.5, 47.7)),
  stormwind: () => zone("stormwind", "Stormwind (stop)", 1519,
    G("Stormwind: pick up quests while you pass through", 66.3, 62.1)),

  // 40-42, on the way from Ratchet to Gadgetzan.
  thousandNeedles: () => zone("needles", "Thousand Needles (40-42)", 400,
    G("The Shimmering Flats racetrack in Thousand Needles", 77.8, 77.3, { note: "From Booty Bay take the boat to Ratchet, then ride south through the Barrens into Thousand Needles." }),
    G("Ride south-east out of the Shimmering Flats into Tanaris", 80.0, 97.0)),
};
