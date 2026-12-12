import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// IronPulse — a session-driven strength training tracker for the bar.
// This file owns state, persistence and the bar pill; the popup's views live
// in PopupContent.qml and talk to everything here through `host`.
BarWidget {
  id: root
  moduleName: "snax2.ironpulse"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Vertical bars (left/right) are only barSize wide, so the widget drops to
  // its icon there and carries the progress label in the tooltip instead.
  // The cross axis follows barSize so the slot lines up with its neighbours.
  readonly property bool compact: root.vertical
  implicitWidth: root.vertical ? root.barSize : button.implicitWidth
  implicitHeight: root.vertical ? button.implicitHeight : root.barSize

  // ---- time ----
  // One 60s timer so the week key and the date roll over at midnight without
  // a shell restart. Nothing else runs while idle.
  property date now: new Date()
  Timer {
    interval: 60000
    running: true
    repeat: true
    onTriggered: root.now = new Date()
  }

  // ---- persistence ----
  readonly property string dataDir: Commons.Color.home + "/.local/share/omarchy/plugins/snax2.ironpulse"
  readonly property string dataPath: root.dataDir + "/data.json"

  // One-shot: make the state directory and the history file private before
  // the first write. Workout history is personal, so it must not depend on
  // the session umask or on what an older version left behind:
  //   - the directory is forced to 0700 (no other account can even list it),
  //   - data.json is created empty under umask 077, or tightened to 0600 if
  //     it already exists. Atomic writes (QSaveFile) keep the permissions of
  //     the file they replace, so 0600 survives every later save.
  // Paths go in as positional arguments, never spliced into the script.
  // Disk writes need two things, in this order:
  //   1. storageReady — the setup below made the location private;
  //   2. loadedReady  — the existing file was then read successfully.
  // Until both hold, edits are kept as a queue of functions (store -> store),
  // not as a finished store. Once the real history is loaded they are
  // replayed onto it, so an early click can never replace the file with a
  // store built from the empty default.
  property bool storageReady: false
  property bool loadedReady: false
  readonly property bool persistReady: root.storageReady && root.loadedReady
  property var pendingEdits: []

  Process {
    id: ensureDirProc
    command: ["sh", "-c",
      "umask 077 && mkdir -p -- \"$1\" && chmod 700 -- \"$1\" && : >> \"$2\" && chmod 600 -- \"$2\"",
      "ironpulse-setup", root.dataDir, root.dataPath]
    running: true
    onExited: function(exitCode) {
      // Fail closed: if the location cannot be made private, keep the
      // history in memory for this session rather than write it out openly.
      if (exitCode !== 0) {
        console.warn("snax2.ironpulse: could not secure " + root.dataDir
          + " (exit " + exitCode + "); history will not be saved this session")
        return
      }
      root.storageReady = true
      // Read the (now private) file again; readiness comes from onLoaded.
      dataFile.reload()
    }
  }

  property var store: Model.emptyData()

  FileView {
    id: dataFile
    path: root.dataPath
    watchChanges: true
    atomicWrites: true
    printErrors: false
    onLoaded: {
      var loaded = Model.parseData(text())
      if (root.persistReady) {
        root.store = loaded
        return
      }
      if (!root.storageReady) {
        // A read from before setup: show it, but keep any queued edits on
        // top so the UI does not lose them, and wait for the reload.
        root.store = root.applyEdits(loaded, root.pendingEdits)
        return
      }
      // First successful read after setup: replay queued edits and save.
      root.loadedReady = true
      var edits = root.pendingEdits
      root.pendingEdits = []
      root.store = root.applyEdits(loaded, edits)
      if (edits.length > 0) root.writeStore()
    }
    onLoadFailed: {
      // After setup the file exists and is ours, so a failed read is not
      // "no history yet": never treat it as empty and never write over it.
      if (root.storageReady && !root.loadedReady)
        console.warn("snax2.ironpulse: could not read " + root.dataPath
          + "; history will not be saved this session")
    }
    onFileChanged: reload()
  }

  function applyEdits(base, edits) {
    var s = base
    for (var i = 0; i < edits.length; i++) s = edits[i](s)
    return s
  }

  // Every mutation goes through here as a function of the current store.
  // Memory is updated first so the UI is instant; the file is written only
  // once persistReady, otherwise the edit is queued for replay.
  function mutate(edit) {
    root.store = edit(root.store)
    if (!root.persistReady) {
      root.pendingEdits = root.pendingEdits.concat([edit])
      return
    }
    root.writeStore()
  }

  // The watcher runs the parse again after a save, which is idempotent.
  function writeStore() {
    dataFile.setText(Model.serialize(root.store))
    Qt.callLater(function() { dataFile.reload() })
  }

  // ---- mutations ----
  // Inputs are captured at click time; the store is whatever the edit is
  // applied to (the live store now, or the loaded one on replay).
  function logSession(groups, exercises) {
    var session = Model.makeSession(Model.dayKey(root.now), groups, exercises)
    if (!session) return
    root.mutate(function(s) { return Model.withSession(s, session) })
  }

  function setSessionsPerWeek(n) {
    root.mutate(function(s) {
      var cfg = JSON.parse(JSON.stringify(s.config))
      cfg.sessionsPerWeek = n
      return Model.withConfig(s, cfg)
    })
  }

  function setTarget(group, n) {
    root.mutate(function(s) {
      var cfg = JSON.parse(JSON.stringify(s.config))
      cfg.targets[group] = n
      return Model.withConfig(s, cfg)
    })
  }

  function resetTargets() {
    root.mutate(function(s) {
      var cfg = JSON.parse(JSON.stringify(s.config))
      cfg.targets = Model.defaultTargets()
      return Model.withConfig(s, cfg)
    })
  }

  // Sticky per week: dismissing the hint keeps it away until the next week.
  function dismissHint() {
    var week = root.weekKey
    root.mutate(function(s) { return Model.withDismissedWeek(s, week) })
  }

  // ---- derived state ----
  readonly property string weekKey: Model.weekKeyOf(root.now) || ""
  readonly property int goal: root.store.config.sessionsPerWeek
  readonly property int sessionsThisWeek: Model.sessionsInWeek(root.store, root.weekKey)
  readonly property var groupCounts: Model.groupCounts(root.store, root.weekKey)
  readonly property var deficitList: Model.deficits(root.groupCounts, root.store.config.targets)
  readonly property var suggestion: Model.suggestion(root.deficitList, root.groupCounts)
  readonly property bool hintVisible: root.suggestion !== null && root.store.dismissedWeek !== root.weekKey
  readonly property int streak: Model.weekStreak(root.store, root.goal, root.weekKey)

  function allGroupsMet() {
    for (var i = 0; i < root.deficitList.length; i++) {
      if (root.deficitList[i].deficit > 0) return false
    }
    return true
  }
  readonly property bool weekComplete: root.sessionsThisWeek >= root.goal && root.allGroupsMet()

  readonly property var trend: Model.weekSeries(root.store, root.weekKey, Model.LIMITS.trendWeeks)

  // Locale-aware date formatting, the way the shell does it: the locale object
  // formats, not Qt.formatDate (which follows the startup locale only).
  readonly property var fmtLocale: Qt.locale(Commons.I18n.formatLocale)
  readonly property string todayLabel: root.fmtLocale.toString(root.now, "dddd, d MMMM")

  // ---- popup ----
  property bool popupOpen: false
  property string contentView: "main" // "main" | "log" | "settings" | "trend"

  function close() { root.popupOpen = false }
  onPopupOpenChanged: if (!root.popupOpen) root.contentView = "main"

  // ---- bar pill ----
  // Brand name stays as it is in every language; the rest is translated.
  readonly property string suggestionName: root.suggestion
    ? strings.t("group." + root.suggestion.group) : ""
  readonly property string barLabel: {
    var base = "IronPulse  " + Commons.I18n.formatNumber(root.sessionsThisWeek)
      + "/" + Commons.I18n.formatNumber(root.goal)
    if (root.suggestion) base += " · " + strings.t("bar.next").arg(root.suggestionName)
    return base
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // md-flash (U+F0241)
    text: "\u{F0241}"
    labelText: root.compact ? "" : root.barLabel
    slotSize: Style.bar.statusSlot
    tooltipText: root.compact
      ? strings.t("bar.tooltip") + "\n" + root.barLabel
      : strings.t("bar.tooltip")
    // A finished week lights up in the theme accent — a positive signal, not
    // an alarm, so the urgent colour stays for real urgency.
    active: root.weekComplete
    activeColor: Commons.Color.accent

    onPressed: function(mouseButton) {
      if (!root.bar) return
      if (mouseButton === Qt.RightButton) {
        // Right-click jumps straight to logging.
        root.contentView = "log"
        root.popupOpen = true
      } else {
        root.popupOpen = !root.popupOpen
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(330))
    contentHeight: popup.fittedContentHeight(content.implicitHeight)

    PopupContent {
      id: content
      host: root
      view: root.contentView
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
    }
  }
}