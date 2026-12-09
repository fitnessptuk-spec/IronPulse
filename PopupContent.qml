import QtQuick
import QtQuick.Layouts
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The popup's content: four views (main / log / settings / trend) inside one
// column, switched by `view`. Everything it shows comes from `host` (the
// BarWidget root): derived state, mutations and strings. No free text is ever
// entered — every input is a bounded stepper — and every Text is PlainText.
Item {
  id: root

  property var host: null
  property string view: "main" // "main" | "log" | "settings" | "trend"

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  implicitHeight: column.implicitHeight

  readonly property var groups: Model.GROUPS
  readonly property var store: host ? host.store : Model.emptyData()
  readonly property int goal: host ? host.goal : 0
  readonly property int sessionsThisWeek: host ? host.sessionsThisWeek : 0
  readonly property var deficitList: host ? host.deficitList : []
  readonly property var suggestion: host ? host.suggestion : null
  readonly property bool hintVisible: host ? host.hintVisible : false
  readonly property int streak: host ? host.streak : 0
  readonly property var trend: host ? host.trend : []
  readonly property int trendMax: trend.reduce(function(m, s) { return Math.max(m, s.count) }, 0)
  readonly property int trendTotal: trend.reduce(function(m, s) { return m + s.count }, 0)
  readonly property var fmtLocale: Qt.locale(Commons.I18n.formatLocale)

  function groupName(g) { return strings.t("group." + g) }

  function allGroupsMet() {
    if (!host) return false
    for (var i = 0; i < root.deficitList.length; i++) {
      if (root.deficitList[i].deficit > 0) return false
    }
    return true
  }

  // ---- log view state ----
  property var selectedGroups: []
  property int exerciseCount: 0

  onViewChanged: {
    if (root.view === "log") {
      root.selectedGroups = []
      root.exerciseCount = 0
    }
  }

  function toggleGroup(g) {
    var next = root.selectedGroups.slice()
    var i = next.indexOf(g)
    if (i === -1) next.push(g)
    else next.splice(i, 1)
    root.selectedGroups = next
  }

  function bumpExercises(delta) {
    root.exerciseCount = Math.max(0,
      Math.min(Model.LIMITS.exercisesMax, root.exerciseCount + delta))
  }

  function saveLog() {
    if (!host || root.selectedGroups.length === 0) return
    host.logSession(root.selectedGroups, root.exerciseCount)
    root.selectedGroups = []
    root.exerciseCount = 0
    host.contentView = "main"
  }

  Column {
    id: column
    width: parent.width
    spacing: Style.space(10)

    // ================= MAIN =================
    Column {
      visible: root.view === "main"
      width: parent.width
      spacing: Style.space(10)

      // Header: brand, date, settings gear.
      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Text {
          textFormat: Text.PlainText
          text: "\u{F0241}" // md-flash
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
        }
        Text {
          textFormat: Text.PlainText
          text: "IronPulse"
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }
        Item { Layout.fillWidth: true }
        Text {
          textFormat: Text.PlainText
          text: host ? host.todayLabel : ""
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
        Button {
          iconText: "\u{F0493}" // md-cog
          tooltipText: strings.t("button.settingsTooltip")
          onClicked: if (root.host) root.host.contentView = "settings"
        }
      }

      // Week row: X/goal, session pips, streak, on-track chip.
      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Text {
          textFormat: Text.PlainText
          text: strings.t("week.summary")
            .arg(Commons.I18n.formatNumber(root.sessionsThisWeek))
            .arg(Commons.I18n.formatNumber(root.goal))
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
        }

        Row {
          visible: root.goal > 0 && root.goal <= 8
          spacing: Style.space(4)
          Layout.alignment: Qt.AlignVCenter
          Repeater {
            model: root.goal
            delegate: Rectangle {
              width: Style.space(7)
              height: Style.space(7)
              radius: width / 2
              color: index < root.sessionsThisWeek
                ? Commons.Color.accent
                : Util.alpha(Commons.Color.foreground, 0.15)
              Behavior on color { ColorAnimation { duration: Style.duration(200) } }
            }
          }
        }

        Item { Layout.fillWidth: true }

        Row {
          visible: root.streak >= 1
          spacing: Style.space(4)
          Layout.alignment: Qt.AlignVCenter
          Text {
            textFormat: Text.PlainText
            text: "\u{F012C}" // md-check
            color: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
          Text {
            textFormat: Text.PlainText
            text: strings.tn("streak.weeks", root.streak)
              .arg(Commons.I18n.formatNumber(root.streak))
            color: Commons.Color.muted
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        Row {
          visible: host ? host.weekComplete : false
          spacing: Style.space(4)
          Layout.alignment: Qt.AlignVCenter
          Rectangle {
            height: Style.space(18)
            width: onTrackText.implicitWidth + Style.space(12)
            radius: height / 2
            color: Util.alpha(Commons.Color.accent, 0.15)
            Text {
              id: onTrackText
              anchors.centerIn: parent
              textFormat: Text.PlainText
              text: strings.t("onTrack")
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }
          }
        }
      }

      // Muscle-group bars.
      Column {
        width: parent.width
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          text: strings.t("groups.title")
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Repeater {
          model: root.deficitList
          delegate: RowLayout {
            id: groupRow
            width: parent.width
            spacing: Style.spacing.controlGap

            readonly property bool isSuggested: root.suggestion !== null
              && modelData.group === root.suggestion.group
            readonly property bool isMet: modelData.target > 0 && modelData.actual >= modelData.target
            readonly property real frac: modelData.target > 0
              ? Math.min(1, modelData.actual / modelData.target) : 0

            Text {
              textFormat: Text.PlainText
              text: root.groupName(modelData.group)
              color: groupRow.isSuggested ? Commons.Color.accent : Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.body
              font.bold: groupRow.isSuggested
              Layout.preferredWidth: Style.space(78)
              elide: Text.ElideRight
            }

            Rectangle {
              visible: groupRow.isSuggested
              height: Style.space(16)
              width: nextChipText.implicitWidth + Style.space(10)
              radius: height / 2
              color: Util.alpha(Commons.Color.accent, 0.15)
              Layout.alignment: Qt.AlignVCenter
              Text {
                id: nextChipText
                anchors.centerIn: parent
                textFormat: Text.PlainText
                text: strings.t("group.nextChip")
                color: Commons.Color.accent
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
            }

            Item {
              Layout.fillWidth: true
              Layout.minimumWidth: Style.space(40)
              implicitHeight: Style.space(8)

              Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: Util.alpha(Commons.Color.foreground, 0.08)
              }
              Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height
                radius: height / 2
                width: parent.width * groupRow.frac
                color: groupRow.isSuggested
                  ? Commons.Color.accent
                  : groupRow.isMet
                    ? Util.alpha(Commons.Color.accent, 0.55)
                    : Util.alpha(Commons.Color.accent, 0.28)
                Behavior on width {
                  NumberAnimation {
                    duration: Style.duration(220)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Style.easeOut
                  }
                }
                Behavior on color { ColorAnimation { duration: Style.duration(200) } }
              }
            }

            Text {
              visible: groupRow.isMet
              textFormat: Text.PlainText
              text: "\u{F012C}" // md-check
              color: Commons.Color.accent
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              textFormat: Text.PlainText
              text: modelData.target === 0
                ? Commons.I18n.formatNumber(modelData.actual) + "/–"
                : strings.t("group.behindCount")
                    .arg(Commons.I18n.formatNumber(modelData.actual))
                    .arg(Commons.I18n.formatNumber(modelData.target))
              color: modelData.target === 0
                ? Commons.Color.muted : Commons.Color.popups.text
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
              Layout.minimumWidth: Style.space(30)
              horizontalAlignment: Text.AlignRight
            }
          }
        }
      }

      // Soft, dismissible next-session hint.
      Rectangle {
        visible: root.hintVisible
        width: parent.width
        implicitHeight: hintRow.implicitHeight + Style.space(16)
        radius: Style.cornerRadius
        color: Util.alpha(Commons.Color.accent, 0.10)
        border.width: 1
        border.color: Util.alpha(Commons.Color.accent, 0.30)

        RowLayout {
          id: hintRow
          anchors.left: parent.left
          anchors.leftMargin: Style.space(10)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(6)
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.spacing.controlGap

          Text {
            textFormat: Text.PlainText
            text: "\u{F0241}" // md-flash
            color: Commons.Color.accent
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }
          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: root.suggestion
              ? strings.tn("hint", root.suggestion.deficit)
                  .arg(root.groupName(root.suggestion.group))
                  .arg(Commons.I18n.formatNumber(root.suggestion.deficit))
              : ""
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }
          Button {
            iconText: "\u{F0156}" // md-close
            tooltipText: strings.t("hint.dismissTooltip")
            onClicked: if (root.host) root.host.dismissHint()
          }
        }
      }

      // Quiet lines when there is no hint to show.
      Row {
        visible: !root.hintVisible && root.sessionsThisWeek === 0
        spacing: Style.space(6)
        Text {
          textFormat: Text.PlainText
          text: strings.t("noSessions")
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
      }
      Row {
        visible: !root.hintVisible && root.sessionsThisWeek > 0 && root.allGroupsMet()
        spacing: Style.space(6)
        Text {
          textFormat: Text.PlainText
          text: "\u{F012C}" // md-check
          color: Commons.Color.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
        Text {
          textFormat: Text.PlainText
          text: strings.t("allOnTrack")
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
      }

      // Actions.
      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Button {
          text: strings.t("button.log")
          active: true
          foreground: Commons.Color.accent
          onClicked: if (root.host) root.host.contentView = "log"
        }
        Button {
          text: strings.t("button.trend")
          bordered: true
          onClicked: if (root.host) root.host.contentView = "trend"
        }
        Item { Layout.fillWidth: true }
      }
    }

    // ================= LOG =================
    Column {
      visible: root.view === "log"
      width: parent.width
      spacing: Style.space(10)

      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Button {
          // Back-pointing glyphs swap in right-to-left languages.
          iconText: Commons.I18n.rightToLeft ? "\u{F0054}" : "\u{F004D}"
          tooltipText: strings.t("nav.backTooltip")
          onClicked: if (root.host) root.host.contentView = "main"
        }
        Text {
          textFormat: Text.PlainText
          text: strings.t("log.title")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }
      }

      Text {
        textFormat: Text.PlainText
        text: strings.t("log.question")
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.body
      }

      Flow {
        width: parent.width
        spacing: Style.spacing.controlGap

        Repeater {
          model: root.groups
          delegate: Button {
            text: root.groupName(modelData)
            selected: root.selectedGroups.indexOf(modelData) !== -1
            onClicked: root.toggleGroup(modelData)
          }
        }
      }

      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: strings.t("log.exercises")
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
        Button {
          iconText: "\u{F0374}" // md-minus
          tooltipText: strings.t("settings.decrease")
          onClicked: root.bumpExercises(-1)
        }
        Text {
          textFormat: Text.PlainText
          text: Commons.I18n.formatNumber(root.exerciseCount)
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          Layout.minimumWidth: Style.space(28)
          horizontalAlignment: Text.AlignHCenter
        }
        Button {
          iconText: "\u{F0415}" // md-plus
          tooltipText: strings.t("settings.increase")
          onClicked: root.bumpExercises(1)
        }
      }

      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Button {
          text: strings.t("log.save")
          active: true
          foreground: Commons.Color.accent
          // The kit button has no disabled state; guard and dim instead.
          opacity: root.selectedGroups.length > 0 ? 1 : 0.45
          onClicked: root.saveLog()
        }
        Button {
          text: strings.t("log.cancel")
          bordered: true
          onClicked: if (root.host) root.host.contentView = "main"
        }
        Item { Layout.fillWidth: true }
      }
    }

    // ================= SETTINGS =================
    Column {
      visible: root.view === "settings"
      width: parent.width
      spacing: Style.space(10)

      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Button {
          iconText: Commons.I18n.rightToLeft ? "\u{F0054}" : "\u{F004D}"
          tooltipText: strings.t("nav.backTooltip")
          onClicked: if (root.host) root.host.contentView = "main"
        }
        Text {
          textFormat: Text.PlainText
          text: strings.t("settings.title")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }
      }

      // Sessions per week.
      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Text {
          Layout.fillWidth: true
          textFormat: Text.PlainText
          text: strings.t("settings.sessionsPerWeek")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }
        Button {
          iconText: "\u{F0374}" // md-minus
          tooltipText: strings.t("settings.decrease")
          onClicked: if (root.host) root.host.setSessionsPerWeek(root.goal - 1)
        }
        Text {
          textFormat: Text.PlainText
          text: Commons.I18n.formatNumber(root.goal)
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
          Layout.minimumWidth: Style.space(28)
          horizontalAlignment: Text.AlignHCenter
        }
        Button {
          iconText: "\u{F0415}" // md-plus
          tooltipText: strings.t("settings.increase")
          onClicked: if (root.host) root.host.setSessionsPerWeek(root.goal + 1)
        }
      }

      PanelSeparator { foreground: Commons.Color.popups.text; strength: 0.2 }

      Text {
        textFormat: Text.PlainText
        text: strings.t("settings.targets")
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }

      // Weekly targets per group.
      Repeater {
        model: root.groups
        delegate: RowLayout {
          width: parent.width
          spacing: Style.spacing.controlGap

          readonly property int value: root.store.config.targets[modelData] || 0

          Text {
            Layout.fillWidth: true
            textFormat: Text.PlainText
            text: root.groupName(modelData)
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }
          Button {
            iconText: "\u{F0374}" // md-minus
            tooltipText: strings.t("settings.decrease")
            onClicked: if (root.host) root.host.setTarget(modelData, value - 1)
          }
          Text {
            textFormat: Text.PlainText
            text: Commons.I18n.formatNumber(value)
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            font.bold: true
            Layout.minimumWidth: Style.space(28)
            horizontalAlignment: Text.AlignHCenter
          }
          Button {
            iconText: "\u{F0415}" // md-plus
            tooltipText: strings.t("settings.increase")
            onClicked: if (root.host) root.host.setTarget(modelData, value + 1)
          }
        }
      }

      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Button {
          text: strings.t("settings.reset")
          bordered: true
          onClicked: if (root.host) root.host.resetTargets()
        }
        Item { Layout.fillWidth: true }
        Button {
          text: strings.t("settings.done")
          active: true
          foreground: Commons.Color.accent
          onClicked: if (root.host) root.host.contentView = "main"
        }
      }
    }

    // ================= TREND =================
    Column {
      visible: root.view === "trend"
      width: parent.width
      spacing: Style.space(10)

      RowLayout {
        width: parent.width
        spacing: Style.spacing.controlGap

        Button {
          iconText: Commons.I18n.rightToLeft ? "\u{F0054}" : "\u{F004D}"
          tooltipText: strings.t("nav.backTooltip")
          onClicked: if (root.host) root.host.contentView = "main"
        }
        Text {
          textFormat: Text.PlainText
          text: strings.t("trend.title")
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.subtitle
          font.bold: true
        }
        Item { Layout.fillWidth: true }
        Text {
          textFormat: Text.PlainText
          text: strings.t("trend.subtitle")
          color: Commons.Color.muted
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }
      }

      Text {
        visible: root.trendTotal === 0
        width: parent.width
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        text: strings.t("trend.empty")
        color: Commons.Color.muted
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        topPadding: Style.space(20)
        bottomPadding: Style.space(20)
      }

      Column {
        visible: root.trendTotal > 0
        width: parent.width
        spacing: Style.space(4)

        Row {
          id: barsRow
          width: parent.width
          height: Style.space(88)

          Repeater {
            model: root.trend
            delegate: Item {
              width: barsRow.width / root.trend.length
              height: barsRow.height

              readonly property bool isCurrent: index === root.trend.length - 1
              readonly property real frac: root.trendMax > 0
                ? Math.min(1, modelData.count / root.trendMax) : 0

              Text {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                textFormat: Text.PlainText
                text: Commons.I18n.formatNumber(modelData.count)
                color: isCurrent ? Commons.Color.accent : Commons.Color.muted
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }
              Rectangle {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(Style.space(20), parent.width * 0.5)
                height: Math.max(Style.space(4),
                  (barsRow.height - Style.space(20)) * frac)
                radius: Style.space(3)
                color: isCurrent
                  ? Commons.Color.accent
                  : Util.alpha(Commons.Color.accent, 0.35)
                Behavior on height {
                  NumberAnimation {
                    duration: Style.duration(220)
                    easing.type: Easing.Bezier
                    easing.bezierCurve: Style.easeOut
                  }
                }
              }
            }
          }
        }

        Row {
          width: parent.width
          Repeater {
            model: root.trend
            delegate: Text {
              width: barsRow.width / root.trend.length
              textFormat: Text.PlainText
              horizontalAlignment: Text.AlignHCenter
              text: root.fmtLocale.toString(
                Model.parseDayKey(modelData.key) || new Date(), "d MMM")
              color: Commons.Color.muted
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }
        }
      }
    }
  }
}