// Zone segments more than one path uses.
const { A, C, T, G, L } = require("./dsl");

// Redridge Mountains, ~15-20. defias: the Human Defias Brotherhood hand-off through Wiley.
function redridge({ defias = false, entry } = {}) {
  const steps = [
    A(244, "Encroaching Gnolls", { note: entry || "Follow the road east through Elwynn - Guard Parker is at the Redridge border." }),
    A(129, "A Free Lunch"),
    T(129, "A Free Lunch", { note: "Guard Parker at the Redridge border." }),
    A(130, "Visit the Herbalist"),
    T(130, "Visit the Herbalist"),
    A(131, "Delivering Daffodils"),
    T(131, "Delivering Daffodils"),
    T(244, "Encroaching Gnolls"),
    A(246, "Assessing the Threat"),
  ];
  if (defias) steps.push(T(65, "The Defias Brotherhood"), A(132, "The Defias Brotherhood"), A(118, "The Price of Shoes"));
  steps.push(
    A(3741, "Hilary's Necklace"),
    C(3741, "Hilary's Necklace"),
    C(246, "Assessing the Threat"),
    T(3741, "Hilary's Necklace"),
    A(125, "The Lost Tools"),
    A(92, "Redridge Goulash"),
    C(125, "The Lost Tools"),
    C(92, "Redridge Goulash"),
    T(125, "The Lost Tools"),
    A(89, "The Everstill Bridge"),
    T(246, "Assessing the Threat"),
    T(92, "Redridge Goulash"),
    C(89, "The Everstill Bridge"),
    T(89, "The Everstill Bridge"),
  );
  if (defias) steps.push(T(118, "The Price of Shoes", { note: "Smith Argus in Goldshire, on your way back west." }));
  return { id: "redridge", name: "Redridge Mountains", area: 44, fill: {}, steps };
}

module.exports = { redridge };
