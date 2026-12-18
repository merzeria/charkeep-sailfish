.pragma library

// What a character carries, kept in `equipment` the way the Omasheet app
// keeps it (equipment.cpp): weapons [{name, magic, qty}], armor {name,
// magic}, shield {magic}, items [{name, qty, weight}], magic [{name,
// attuned, attunement, rarity}], coins {cp, sp, ep, gp, pp}, countAmmo.
// Pure functions that return a changed copy; weapons and armor change in
// the app, which works out their attacks and AC. ES5 for Qt 5.6.

var COINS = ["pp", "gp", "ep", "sp", "cp"]
var MAX_ITEMS = 200
var MAX_ATTUNED = 3

function copy(equipment) {
  return JSON.parse(JSON.stringify(equipment && typeof equipment === "object" ? equipment : {}))
}

function list(equipment, key) {
  return equipment && Array.isArray(equipment[key]) ? equipment[key] : []
}

function coinsOf(equipment) {
  var coins = equipment && equipment.coins && typeof equipment.coins === "object" ? equipment.coins : {}
  var out = {}
  for (var i = 0; i < COINS.length; i++) out[COINS[i]] = Math.max(0, Math.floor(Number(coins[COINS[i]]) || 0))
  return out
}

function setCoin(equipment, coin, value) {
  if (COINS.indexOf(coin) < 0) return null
  var e = copy(equipment)
  var coins = e.coins && typeof e.coins === "object" ? e.coins : {}
  coins[coin] = Math.max(0, Math.min(10000000, Math.floor(Number(value) || 0)))
  e.coins = coins
  return e
}

// The same thing again adds to its count, as in the app.
function addItem(equipment, name, qty) {
  name = String(name || "").replace(/[\u0000-\u001f\u007f]/g, " ").replace(/\s+/g, " ").trim().slice(0, 60)
  if (name === "") return null
  var n = Math.max(1, Math.min(9999, Math.floor(Number(qty) || 1)))
  var e = copy(equipment)
  var items = list(e, "items")
  for (var i = 0; i < items.length; i++) {
    if (String(items[i].name).toLowerCase() === name.toLowerCase()) {
      items[i].qty = Math.min(9999, (Number(items[i].qty) || 0) + n)
      e.items = items
      return e
    }
  }
  if (items.length >= MAX_ITEMS) return null
  items.push({ name: name, qty: n, weight: 0 })
  e.items = items
  return e
}

// One more or fewer; at none it's gone.
function changeQty(equipment, index, delta) {
  var e = copy(equipment)
  var items = list(e, "items")
  if (index < 0 || index >= items.length) return null
  var qty = (Number(items[index].qty) || 0) + delta
  if (qty <= 0) items.splice(index, 1)
  else items[index].qty = Math.min(9999, qty)
  e.items = items
  return e
}

function attunedCount(equipment) {
  return list(equipment, "magic").filter(function(m) { return m && m.attuned === true }).length
}

// {equipment} or {error: "full"} with three already attuned.
function toggleAttuned(equipment, index) {
  var e = copy(equipment)
  var magic = list(e, "magic")
  if (index < 0 || index >= magic.length) return { error: "missing" }
  var on = magic[index].attuned !== true
  if (on && attunedCount(e) >= MAX_ATTUNED) return { error: "full" }
  magic[index].attuned = on
  e.magic = magic
  return { equipment: e }
}

function setCountAmmo(equipment, on) {
  var e = copy(equipment)
  if (on) e.countAmmo = true
  else delete e.countAmmo
  return e
}

// What the gear weighs, in pounds (the app adds weapons and armor by rule).
function gearWeight(equipment) {
  var total = 0
  var items = list(equipment, "items")
  for (var i = 0; i < items.length; i++) total += (Number(items[i].weight) || 0) * (Number(items[i].qty) || 1)
  return Math.round(total * 10) / 10
}

function magicSuffix(n) {
  n = Math.floor(Number(n) || 0)
  return n > 0 ? " +" + n : ""
}
