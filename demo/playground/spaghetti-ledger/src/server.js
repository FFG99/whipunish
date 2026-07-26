const express = require("express");
const kitchen = require("./kitchenSink");

const app = express();
app.use(express.json());

// global mutable state — yes, we know
global.__LEDGER__ = global.__LEDGER__ || {
  users: {},
  seq: 1,
  dirty: false,
};

app.get("/health", (_req, res) => {
  res.json({ ok: true, dirty: global.__LEDGER__.dirty, at: Date.now() });
});

app.post("/charge", (req, res) => {
  try {
    const out = kitchen.chargeUser(req.body.userId, req.body.amount, req.body.meta);
    res.json(out);
  } catch (e) {
    res.status(400).json({ error: String(e && e.message ? e.message : e) });
  }
});

app.get("/balance/:userId", (req, res) => {
  res.json(kitchen.getBalance(req.params.userId));
});

// "cron"
setInterval(() => {
  kitchen.maybeFlush();
}, 15000);

const port = process.env.PORT || 8787;
app.listen(port, () => {
  console.log("spaghetti-ledger on", port);
});
