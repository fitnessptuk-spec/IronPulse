// Unit tests for Model.js, run outside QML: node tests/model.test.js
//
// Model.js is a plain QML-import script — its top-level names live in the
// script scope — so the source is evaluated in a function body and the names we
// want are handed back. Nothing here touches the shell or the user's data.json.

const fs = require("fs");
const path = require("path");
const src = fs.readFileSync(path.join(__dirname, "..", "Model.js"), "utf8");

const names = [
  "emptyData", "parseData", "serialize", "makeSession", "withSession",
  "withConfig", "withDismissedWeek", "dayKey", "parseDayKey", "isDayKey",
  "weekStartKey", "weekKeyOf", "shiftWeekKey", "sessionsInWeek", "groupCounts",
  "deficits", "suggestion", "weekStreak", "weekSeries", "GROUPS",
  "DEFAULT_TARGETS", "LIMITS", "SCHEMA_VERSION", "clampInt",
];
const mod = new Function(src + "\n;return {" + names.join(",") + "};")();
for (const n of names) {
  if (mod[n] === undefined) { console.error("Model.js does not export " + n); process.exit(2); }
}
const M = mod;

let pass = 0, fail = 0;
function ok(label, cond, extra) {
  if (cond) { pass++; }
  else { fail++; console.error("FAIL: " + label + (extra !== undefined ? " — " + extra : "")); }
}
function eq(label, a, b) { ok(label, JSON.stringify(a) === JSON.stringify(b), JSON.stringify(a) + " != " + JSON.stringify(b)); }

// ---- date / week keys ----

// 2026-12-09 is a Wednesday. Its week starts Monday 2026-12-07.
ok("weekStartKey Wed", M.weekStartKey(new Date(2026, 11, 9)) === "2026-12-07");
ok("weekStartKey Mon itself", M.weekStartKey(new Date(2026, 11, 7)) === "2026-12-07");
ok("weekStartKey Sun belongs to same week", M.weekStartKey(new Date(2026, 11, 13)) === "2026-12-07");
ok("weekKeyOf string", M.weekKeyOf("2026-12-09") === "2026-12-07");
ok("shiftWeekKey +1", M.shiftWeekKey("2026-12-07", 1) === "2026-12-14");
ok("shiftWeekKey -1", M.shiftWeekKey("2026-12-07", -1) === "2026-11-30");
ok("shiftWeekKey year boundary", M.shiftWeekKey("2026-01-05", -1) === "2025-12-29");
ok("shiftWeekKey bad", M.shiftWeekKey("nonsense", 1) === null);
ok("parseDayKey rejects Feb 31", M.parseDayKey("2026-02-31") === null);
ok("parseDayKey rejects bad format", M.parseDayKey("2026-12-9") === null);
ok("dayKey local", M.dayKey(new Date(2026, 11, 9, 23, 59)) === "2026-12-09");
ok("clampInt", M.clampInt(99, 1, 14, 4) === 14 && M.clampInt("x", 1, 14, 4) === 4);

// ---- empty / parse ----

const empty = M.emptyData();
eq("empty config goal", empty.config.sessionsPerWeek, 4);
eq("empty targets", empty.config.targets, M.DEFAULT_TARGETS);
eq("empty sessions", empty.sessions, []);

ok("parse garbage", M.parseData("not json{").sessions.length === 0);
ok("parse empty string", M.parseData("").config.sessionsPerWeek === 4);
ok("parse null", M.parseData(null).config.sessionsPerWeek === 4);

const hostile = JSON.stringify({
  version: 1,
  config: { sessionsPerWeek: 9999, targets: { chest: -5, back: "lots", legs: 2.7, shoulders: null } },
  sessions: [
    { date: "2026-12-09", groups: ["chest", "chest", "nope", 42], exercises: 5 },
    { date: "2026-13-45", groups: ["back"] },          // impossible date
    { date: "2026-12-08", groups: [] },                 // no groups
    "junk",
    { date: "2026-12-07", groups: ["legs"], exercises: "12" },
  ],
  dismissedWeek: "2026-12-07",
});
const parsed = M.parseData(hostile);
ok("hostile goal clamped", parsed.config.sessionsPerWeek === M.LIMITS.goalMax, parsed.config.sessionsPerWeek);
ok("hostile target clamped low", parsed.config.targets.chest === 0);
ok("hostile target string -> default", parsed.config.targets.back === M.DEFAULT_TARGETS.back);
ok("hostile target rounded", parsed.config.targets.legs === 3);
ok("hostile target null -> default", parsed.config.targets.shoulders === M.DEFAULT_TARGETS.shoulders);
eq("hostile sessions kept (valid, deduped, sorted)", parsed.sessions, [
  { date: "2026-12-07", groups: ["legs"], exercises: 12 },
  { date: "2026-12-09", groups: ["chest"], exercises: 5 },
]);
ok("hostile dismissed kept", parsed.dismissedWeek === "2026-12-07");

// simpler explicit check of the session filter
const mixed = M.parseData(JSON.stringify({
  sessions: [
    { date: "2026-12-09", groups: ["chest", "chest", "nope"], exercises: 5 },
    { date: "2026-13-45", groups: ["back"] },
    { date: "2026-12-08", groups: [] },
    { date: "2026-12-07", groups: ["legs"], exercises: null },
  ],
}));
eq("mixed sessions", mixed.sessions, [
  { date: "2026-12-07", groups: ["legs"], exercises: 0 },
  { date: "2026-12-09", groups: ["chest"], exercises: 5 },
]);

// session cap
const many = { sessions: [] };
for (let i = 0; i < M.LIMITS.sessionsMax + 50; i++) {
  many.sessions.push({ date: "2020-01-01", groups: ["chest"], exercises: 0 });
}
// all same date — cap still applies
const capped = M.parseData(JSON.stringify(many));
ok("session cap", capped.sessions.length === M.LIMITS.sessionsMax, capped.sessions.length);

// ---- reads ----

const wk = "2026-12-07"; // Mon..Sun: 07..13
function dataWith(dates) {
  return M.parseData(JSON.stringify({ sessions: dates.map(d => ({ date: d, groups: ["chest"] })) }));
}
const d1 = dataWith(["2026-12-07", "2026-12-09", "2026-12-13", "2026-12-14", "2026-11-30"]);
ok("sessionsInWeek counts Mon..Sun", M.sessionsInWeek(d1, wk) === 3, M.sessionsInWeek(d1, wk));
ok("sessionsInWeek bad key", M.sessionsInWeek(d1, "x") === 0);

const gd = M.parseData(JSON.stringify({
  sessions: [
    { date: "2026-12-08", groups: ["chest", "arms"] },
    { date: "2026-12-09", groups: ["back"] },
    { date: "2026-12-08", groups: ["chest"] },
    { date: "2026-12-14", groups: ["legs"] }, // next week
  ],
}));
eq("groupCounts", M.groupCounts(gd, wk), { chest: 2, back: 1, legs: 0, shoulders: 0, arms: 1 });

const defs = M.deficits(M.groupCounts(gd, wk), M.DEFAULT_TARGETS);
eq("deficits", defs.map(d => d.group + ":" + d.deficit), ["chest:0", "back:1", "legs:2", "shoulders:1", "arms:1"]);

const sugg = M.suggestion(defs, M.groupCounts(gd, wk));
ok("suggestion picks legs (deficit 2)", sugg && sugg.group === "legs", JSON.stringify(sugg));

// tie-break: fewest sessions logged
const tieCounts = { chest: 0, back: 0, legs: 0, shoulders: 0, arms: 0 };
const tieDefs = M.deficits(tieCounts, { chest: 1, back: 1, legs: 0, shoulders: 0, arms: 0 });
const tie = M.suggestion(tieDefs, tieCounts);
ok("suggestion tie -> fixed order", tie && tie.group === "chest", JSON.stringify(tie));
const tieCounts2 = { chest: 2, back: 0, legs: 0, shoulders: 0, arms: 0 };
const tie2 = M.suggestion(M.deficits(tieCounts2, { chest: 1, back: 1, legs: 0, shoulders: 0, arms: 0 }), tieCounts2);
ok("suggestion tie -> fewest sessions", tie2 && tie2.group === "back", JSON.stringify(tie2));

const noDeficit = M.deficits({ chest: 2, back: 2, legs: 2, shoulders: 1, arms: 2 }, M.DEFAULT_TARGETS);
ok("no suggestion when all met", M.suggestion(noDeficit, noDeficit) === null);

// ---- streak ----

function streakData(weeks) {
  // weeks: array of session counts per week, index 0 = current week
  const data = { sessions: [] };
  for (let w = 0; w < weeks.length; w++) {
    const start = M.shiftWeekKey(wk, -w);
    for (let i = 0; i < weeks[w]; i++) {
      // spread sessions across the week
      const d = new Date(Number(start.slice(0, 4)), Number(start.slice(5, 7)) - 1, Number(start.slice(8, 10)) + i);
      data.sessions.push({ date: M.dayKey(d), groups: ["chest"] });
    }
  }
  return data;
}
ok("streak current week meets goal", M.weekStreak(streakData([5, 4, 4]), 4, wk) === 3);
ok("streak current week unmet -> counts past run", M.weekStreak(streakData([1, 4, 4]), 4, wk) === 2);
ok("streak broken two weeks ago", M.weekStreak(streakData([1, 1, 4, 4]), 4, wk) === 0);
ok("streak all zero", M.weekStreak(streakData([0, 0, 0]), 4, wk) === 0);
ok("streak bad key", M.weekStreak(streakData([5]), 4, "bad") === 0);
ok("streak goal 0", M.weekStreak(streakData([5]), 0, wk) === 0);

// ---- trend series ----

const series = M.weekSeries(gd, wk, 3);
eq("series length", series.length, 3);
eq("series oldest first, current last", series.map(s => s.key), ["2026-11-23", "2026-11-30", "2026-12-07"]);
eq("series counts", series.map(s => s.count), [0, 0, 3]);
ok("series bad key", M.weekSeries(gd, "bad", 3).length === 0);

// ---- mutations ----

const s = M.makeSession("2026-12-09", ["chest", "chest", "bad"], 5);
eq("makeSession dedupes + filters", s, { date: "2026-12-09", groups: ["chest"], exercises: 5 });
ok("makeSession rejects no groups", M.makeSession("2026-12-09", [], 0) === null);
ok("makeSession rejects bad date", M.makeSession("2026-99-99", ["chest"], 0) === null);

const base = M.emptyData();
const withS = M.withSession(base, s);
ok("withSession appends", withS.sessions.length === 1);
ok("withSession immutable", base.sessions.length === 0);
ok("withSession caps", M.withSession(
  { ...M.emptyData(), sessions: Array.from({ length: M.LIMITS.sessionsMax }, (_, i) => ({ date: "2020-01-01", groups: ["chest"], exercises: 0 })) },
  s
).sessions.length === M.LIMITS.sessionsMax);

const cfg = M.withConfig(base, { sessionsPerWeek: 99, targets: { chest: -3 } });
ok("withConfig clamps", cfg.config.sessionsPerWeek === M.LIMITS.goalMax && cfg.config.targets.chest === 0);
ok("withConfig immutable", base.config.sessionsPerWeek === 4);

const dis = M.withDismissedWeek(base, "2026-12-07");
ok("withDismissedWeek", dis.dismissedWeek === "2026-12-07");
ok("withDismissedWeek clears", M.withDismissedWeek(dis, "").dismissedWeek === "");
ok("withDismissedWeek rejects junk", M.withDismissedWeek(dis, "junk").dismissedWeek === "");

// serialize round-trip
const rt = M.parseData(M.serialize(withS));
eq("round-trip", rt.sessions, withS.sessions);

console.log(pass + " passed, " + fail + " failed");
process.exit(fail > 0 ? 1 : 0);