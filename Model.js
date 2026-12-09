// Data model for snax2.ironpulse. Pure functions over one plain JSON object;
// BarWidget.qml owns the file and the UI, everything here is side-effect free.
//
// data.json shape (version 1):
// {
//   "version": 1,
//   "config": {
//     "sessionsPerWeek": 4,
//     "targets": { "chest": 2, "back": 2, "legs": 2, "shoulders": 1, "arms": 2 }
//   },
//   "sessions": [
//     { "date": "2026-12-09", "groups": ["chest", "arms"], "exercises": 5 }
//   ],
//   "dismissedWeek": ""          // week key the "next session" hint was dismissed for
// }
//
// Training is SESSION-driven, never day-driven: a week runs Monday..Sunday and
// every read window is a whole week, so an unpredictable schedule is fine and
// no string ever promises a specific day.
//
// Every read path is defensive: a hand-edited, truncated or hostile file yields
// the empty shape (or the sane parts of it), never an exception and never
// unbounded values. The UI accepts no free text at all — every input is a
// bounded stepper — so nothing markup-shaped can reach a sink.

var SCHEMA_VERSION = 1

// Fixed display order; also the deterministic tie-break for equal deficits.
var GROUPS = ["chest", "back", "legs", "shoulders", "arms"]

var DEFAULT_TARGETS = { chest: 2, back: 2, legs: 2, shoulders: 1, arms: 2 }
var DEFAULT_SESSIONS_PER_WEEK = 4

var LIMITS = {
  goalMin: 1,
  goalMax: 14,
  targetMin: 0,
  targetMax: 7,
  exercisesMax: 99,
  sessionsMax: 2000,   // keep the newest this many; older fall off
  trendWeeks: 8,
  streakCap: 200       // sanity cap on the weeks-in-a-row scan
}

function pad2(n) { return n < 10 ? "0" + n : "" + n }

// Local-time date key; toISOString() would shift the day for evening logs east
// of UTC and morning logs west of it.
function dayKey(date) {
  return date.getFullYear() + "-" + pad2(date.getMonth() + 1) + "-" + pad2(date.getDate())
}

function parseDayKey(key) {
  if (typeof key !== "string") return null
  var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(key)
  if (!m) return null
  var y = Number(m[1]), mo = Number(m[2]), d = Number(m[3])
  if (mo < 1 || mo > 12 || d < 1 || d > 31) return null
  var dt = new Date(y, mo - 1, d)
  // Round-trip rejects e.g. Feb 31.
  if (dt.getFullYear() !== y || dt.getMonth() !== mo - 1 || dt.getDate() !== d) return null
  return dt
}

function isDayKey(key) { return parseDayKey(key) !== null }

// Monday of the week containing `date`.
function weekStartKey(date) {
  var d = new Date(date.getFullYear(), date.getMonth(), date.getDate())
  var dow = (d.getDay() + 6) % 7 // Monday = 0
  d.setDate(d.getDate() - dow)
  return dayKey(d)
}

// Week key of an arbitrary date (or of a day-key string).
function weekKeyOf(value) {
  var date = typeof value === "string" ? parseDayKey(value) : value
  if (!date) return null
  return weekStartKey(date)
}

// Week key n weeks away (negative = back). Returns null on a bad key.
function shiftWeekKey(key, n) {
  var date = parseDayKey(key)
  if (!date) return null
  date.setDate(date.getDate() + n * 7)
  return dayKey(date)
}

function clampInt(value, min, max, fallback) {
  var n = Math.round(Number(value))
  if (!isFinite(n)) return fallback
  return Math.max(min, Math.min(max, n))
}

function defaultTargets() {
  var t = {}
  for (var i = 0; i < GROUPS.length; i++) t[GROUPS[i]] = DEFAULT_TARGETS[GROUPS[i]]
  return t
}

function emptyData() {
  return {
    version: SCHEMA_VERSION,
    config: {
      sessionsPerWeek: DEFAULT_SESSIONS_PER_WEEK,
      targets: defaultTargets()
    },
    sessions: [],
    dismissedWeek: ""
  }
}

// ---- parsing (defensive) ----

function parseConfig(raw) {
  var cfg = (raw && typeof raw === "object") ? raw : {}
  var targetsRaw = (cfg.targets && typeof cfg.targets === "object") ? cfg.targets : {}
  var targets = {}
  for (var i = 0; i < GROUPS.length; i++) {
    var g = GROUPS[i]
    var v = targetsRaw[g]
    // null/missing fall back to the default; 0 is a real, legal target, so it
    // must not be confused with "unset".
    targets[g] = (v === null || v === undefined || v === "")
      ? DEFAULT_TARGETS[g]
      : clampInt(v, LIMITS.targetMin, LIMITS.targetMax, DEFAULT_TARGETS[g])
  }
  var spw = cfg.sessionsPerWeek
  return {
    sessionsPerWeek: (spw === null || spw === undefined || spw === "")
      ? DEFAULT_SESSIONS_PER_WEEK
      : clampInt(spw, LIMITS.goalMin, LIMITS.goalMax, DEFAULT_SESSIONS_PER_WEEK),
    targets: targets
  }
}

function parseSession(raw) {
  if (!raw || typeof raw !== "object") return null
  if (!isDayKey(raw.date)) return null
  var rawGroups = Array.isArray(raw.groups) ? raw.groups : []
  var seen = {}
  var groups = []
  for (var i = 0; i < rawGroups.length; i++) {
    var g = rawGroups[i]
    if (typeof g === "string" && GROUPS.indexOf(g) !== -1 && !seen[g]) {
      seen[g] = true
      groups.push(g)
    }
  }
  if (groups.length === 0) return null
  var exercises = 0
  if (raw.exercises !== null && raw.exercises !== undefined && raw.exercises !== "") {
    exercises = clampInt(raw.exercises, 0, LIMITS.exercisesMax, 0)
  }
  return { date: raw.date, groups: groups, exercises: exercises }
}

function parseData(text) {
  if (typeof text !== "string" || text === "") return emptyData()
  var raw
  try {
    raw = JSON.parse(text)
  } catch (e) {
    return emptyData()
  }
  if (!raw || typeof raw !== "object") return emptyData()

  var data = emptyData()
  data.config = parseConfig(raw.config)

  var sessions = Array.isArray(raw.sessions) ? raw.sessions : []
  var kept = []
  for (var i = 0; i < sessions.length; i++) {
    var s = parseSession(sessions[i])
    if (s) kept.push(s)
  }
  kept.sort(function(a, b) { return a.date < b.date ? -1 : (a.date > b.date ? 1 : 0) })
  if (kept.length > LIMITS.sessionsMax) kept = kept.slice(kept.length - LIMITS.sessionsMax)
  data.sessions = kept

  data.dismissedWeek = isDayKey(raw.dismissedWeek) ? raw.dismissedWeek : ""
  return data
}

function serialize(data) {
  return JSON.stringify(data, null, 2)
}

// ---- reads ----

function sessionsInWeek(data, weekKey) {
  if (!isDayKey(weekKey)) return 0
  var endKey = shiftWeekKey(weekKey, 1)
  if (!endKey) return 0
  var count = 0
  var sessions = (data && Array.isArray(data.sessions)) ? data.sessions : []
  for (var i = 0; i < sessions.length; i++) {
    var d = sessions[i].date
    if (d >= weekKey && d < endKey) count++
  }
  return count
}

// Sessions per muscle group this week. A session counts for every group it
// logged, so a chest+arms day lifts both.
function groupCounts(data, weekKey) {
  var counts = {}
  for (var i = 0; i < GROUPS.length; i++) counts[GROUPS[i]] = 0
  if (!isDayKey(weekKey)) return counts
  var endKey = shiftWeekKey(weekKey, 1)
  if (!endKey) return counts
  var sessions = (data && Array.isArray(data.sessions)) ? data.sessions : []
  for (var j = 0; j < sessions.length; j++) {
    var s = sessions[j]
    if (s.date < weekKey || s.date >= endKey) continue
    for (var k = 0; k < s.groups.length; k++) {
      if (counts[s.groups[k]] !== undefined) counts[s.groups[k]]++
    }
  }
  return counts
}

// Deficit per group: weekly target minus sessions logged this week. Kept in
// GROUPS order so callers can compare deterministically.
function deficits(groupCounts, targets) {
  var out = []
  for (var i = 0; i < GROUPS.length; i++) {
    var g = GROUPS[i]
    var target = (targets && typeof targets[g] === "number") ? targets[g] : 0
    var actual = (groupCounts && typeof groupCounts[g] === "number") ? groupCounts[g] : 0
    out.push({ group: g, target: target, actual: actual, deficit: target - actual })
  }
  return out
}

// The group with the largest deficit. Ties: fewest sessions logged this week,
// then fixed group order. Null when nothing is behind (or every target is 0).
function suggestion(deficitList, groupCounts) {
  var best = null
  for (var i = 0; i < deficitList.length; i++) {
    var d = deficitList[i]
    if (d.deficit <= 0) continue
    if (!best || d.deficit > best.deficit) { best = d }
    else if (d.deficit === best.deficit) {
      var a = groupCounts ? (groupCounts[d.group] || 0) : 0
      var b = groupCounts ? (groupCounts[best.group] || 0) : 0
      if (a < b) best = d
    }
  }
  return best
}

// Weeks in a row with at least `goal` sessions. The in-progress week counts
// only once it already meets the goal; if it does not yet, the run is measured
// from the last completed week backwards — so an unfinished week never breaks
// a streak that is still alive.
function weekStreak(data, goal, weekKey) {
  if (!isDayKey(weekKey) || !(goal > 0)) return 0
  var k = weekKey
  var streak = 0
  var inProgress = true
  var guard = 0
  while (guard++ < LIMITS.streakCap) {
    var n = sessionsInWeek(data, k)
    if (n >= goal) {
      streak++
    } else if (inProgress) {
      // current week not met yet: keep looking backwards without counting it
    } else {
      break
    }
    inProgress = false
    var prev = shiftWeekKey(k, -1)
    if (!prev) break
    k = prev
  }
  return streak
}

// Sessions per week for the trend chart: `weeks` entries, oldest first, the
// current week last. Entries: { key, count }.
function weekSeries(data, weekKey, weeks) {
  var n = clampInt(weeks, 1, 52, LIMITS.trendWeeks)
  var out = []
  var start = shiftWeekKey(weekKey, -(n - 1))
  if (!start || !isDayKey(weekKey)) return out
  for (var i = 0; i < n; i++) {
    out.push({ key: start, count: sessionsInWeek(data, start) })
    start = shiftWeekKey(start, 1)
  }
  return out
}

// ---- mutations (immutable: each returns a new data object) ----

function makeSession(dateKey, groups, exercises) {
  if (!isDayKey(dateKey)) return null
  var parsed = parseSession({ date: dateKey, groups: groups, exercises: exercises })
  return parsed
}

function withSession(data, session) {
  var base = (data && typeof data === "object") ? data : emptyData()
  var sessions = Array.isArray(base.sessions) ? base.sessions.slice() : []
  if (session) sessions.push(session)
  sessions.sort(function(a, b) { return a.date < b.date ? -1 : (a.date > b.date ? 1 : 0) })
  if (sessions.length > LIMITS.sessionsMax) sessions = sessions.slice(sessions.length - LIMITS.sessionsMax)
  var next = JSON.parse(JSON.stringify(base))
  next.sessions = sessions
  return next
}

function withConfig(data, config) {
  var base = (data && typeof data === "object") ? data : emptyData()
  var next = JSON.parse(JSON.stringify(base))
  next.config = parseConfig(config)
  return next
}

// Record the week the hint was dismissed for. Passing "" re-arms it.
function withDismissedWeek(data, weekKey) {
  var base = (data && typeof data === "object") ? data : emptyData()
  var next = JSON.parse(JSON.stringify(base))
  next.dismissedWeek = isDayKey(weekKey) ? weekKey : ""
  return next
}