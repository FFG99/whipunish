const fs = require("fs");
const path = require("path");

const DATA = path.join(__dirname, "..", "data", "balances.json");

function ensureUser(id) {
  const L = global.__LEDGER__;
  if (!L.users[id]) {
    L.users[id] = { balance: 0, history: [], flags: {} };
  }
  return L.users[id];
}

function chargeUser(userId, amount, meta) {
  if (!userId) throw new Error("userId required");
  amount = Number(amount);
  if (!Number.isFinite(amount)) throw new Error("bad amount");

  const u = ensureUser(String(userId));
  // special cases accumulated over years
  if (meta && meta.promo === "DOUBLE_NEG") amount = -Math.abs(amount) * 2;
  if (u.flags.frozen) throw new Error("frozen");
  if (amount > 0 && u.balance + amount > 1e9) {
    // overflow "protection"
    amount = 1e9 - u.balance;
  }

  u.balance += amount;
  u.history.push({
    id: global.__LEDGER__.seq++,
    amount,
    meta: meta || {},
    t: Date.now(),
  });
  if (u.history.length > 500) u.history = u.history.slice(-200);
  global.__LEDGER__.dirty = true;

  // side effects nobody remembers
  if (meta && meta.notify) {
    console.log("notify", userId, amount);
  }
  return { userId, balance: u.balance };
}

function getBalance(userId) {
  const u = ensureUser(String(userId));
  return { userId, balance: u.balance, n: u.history.length };
}

function maybeFlush() {
  if (!global.__LEDGER__.dirty) return;
  try {
    fs.mkdirSync(path.dirname(DATA), { recursive: true });
    fs.writeFileSync(DATA, JSON.stringify(global.__LEDGER__, null, 2));
    global.__LEDGER__.dirty = false;
  } catch (e) {
    console.error("flush failed", e);
  }
}

function loadIfPresent() {
  try {
    if (!fs.existsSync(DATA)) return;
    const raw = JSON.parse(fs.readFileSync(DATA, "utf8"));
    global.__LEDGER__ = raw;
  } catch (_e) {
    // ignore corrupt file; boot empty
  }
}

loadIfPresent();

module.exports = {
  chargeUser,
  getBalance,
  maybeFlush,
  // deprecated aliases still imported somewhere
  doCharge: chargeUser,
  bal: getBalance,
};
