# IronPulse

A session-driven strength training tracker for the Omarchy bar: weekly muscle
targets, a soft "next session" hint, and an 8-week trend — no timers, no daily
streaks, because training days are unpredictable.

## What it does

- **Bar pill**: `⚡ IronPulse  3/5 · Next: Back` — sessions this week against
  your goal, plus the muscle group with the biggest weekly deficit. Right-click
  jumps straight to logging.
- **Popup** (left-click): week progress with session pips, a "weeks on target"
  run (never a daily streak), per-muscle bars with the group behind highlighted,
  a dismissible hint, and buttons for logging and the trend.
- **Logging** takes ~5 seconds: tap the groups you trained (a session can cover
  several), optionally count exercises, save. No free text anywhere.
- **Settings** (gear): sessions per week (1–14) and weekly targets per group
  (0–7, `0` = not tracked). Defaults: 4 sessions/week, Chest 2 · Back 2 · Legs 2
  · Shoulders 1 · Arms 2 — lighter trainers lower their numbers and stop being
  nagged about them.
- **Hint**: the group with the largest deficit, e.g. "Next session: Back — 1
  session behind its target". Dismissing it keeps it away for the rest of the
  week. Weeks run Monday–Sunday; nothing ever promises a specific day.
- The bar pill lights up in the theme accent when the week is complete
  (goal sessions logged and every group at target).

## Data

Everything lives in one local JSON file, persisted across restarts:

```
~/.local/share/omarchy/plugins/snax2.ironpulse/data.json
```

Shape (version 1):

```json
{
  "version": 1,
  "config": { "sessionsPerWeek": 4, "targets": { "chest": 2, "back": 2, "legs": 2, "shoulders": 1, "arms": 2 } },
  "sessions": [ { "date": "2026-12-09", "groups": ["chest", "arms"], "exercises": 5 } ],
  "dismissedWeek": ""
}
```

The file is written atomically and watched, so hand edits are picked up live.
It is private to your account: on startup the directory is forced to `0700`
and `data.json` to `0600` (created under `umask 077` if missing), and nothing
is written until that has succeeded and the existing file has been read back.
Edits made before then are queued and replayed onto the loaded history, so an
early click never overwrites it. Atomic saves keep the file's `0600` mode.
Parsing is defensive: a broken or hostile file yields sane defaults, never a
crash, and every stored value is clamped. Up to 2000 sessions are kept.

## Files

| File | Role |
|---|---|
| `manifest.json` | Plugin manifest (id `snax2.ironpulse`) |
| `BarWidget.qml` | Bar pill, persistence (FileView), derived state, popup host |
| `PopupContent.qml` | The popup's four views: main / log / settings / trend |
| `Model.js` | Pure data logic: week keys, deficits, suggestion, streak, trend |
| `i18n/en.json` | English strings (the UI is English by design) |
| `tests/model.test.js` | Unit tests: `node tests/model.test.js` (57 tests) |

## Notes

- UI strings are English only on purpose (shared with friends on Omarchy);
  other shell languages fall back to `en.json`. Adding a language means one
  more file in `i18n/`.
- Motion follows the shell kit: `Style.duration`/`Style.easeOut`, entrances
  under 300ms, popup growth from `PopupCard`.
- Right-to-left languages: the popup mirrors for free and the back arrows swap.