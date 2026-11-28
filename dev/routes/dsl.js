// Tiny route-writing DSL. Each helper returns one step for build-routes.js.
//   A(id, "Quest name", opts)  accept       C(id, "Quest name", opts)  complete
//   T(id, "Quest name", opts)  turn in      G("text", x, y, opts)       go to a spot
//   L(level, opts)             grind to a level (location = previous step unless at: given)
// opts: { note, at: [x, y], area, reward, npc }
// The quest name is checked against the data so a wrong ID fails the build.
const A = (qid, name, o = {}) => ({ type: "accept", qid, name, ...o });
const C = (qid, name, o = {}) => ({ type: "complete", qid, name, ...o });
const T = (qid, name, o = {}) => ({ type: "turnin", qid, name, ...o });
const G = (text, x, y, o = {}) => ({ type: "goto", text, at: [x, y], ...o });
const L = (level, o = {}) => ({ type: "grind", level, ...o });
// Travel by gryphon/hippogryph: a goto step placed on that flight master (NPC id from the data).
const F = (npcId, dest, o = {}) => ({ type: "goto", text: `Fly to ${dest}`, npcId, ...o });
module.exports = { A, C, T, G, L, F };
