import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Polski: a Polish phrase in the bar, and a short spoken (or silent)
// challenge every N minutes of *active* use. All the logic lives in the
// `polski` CLI; this widget only reads its state file and calls it.
BarWidget {
  id: root
  moduleName: "zezenta.polski"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  readonly property string home: Quickshell.env("HOME")
  readonly property string cli: home + "/.local/bin/polski"
  readonly property string statePath: home + "/.local/state/polski/state.json"

  property var st: ({})
  readonly property var pending: st.pending || null
  readonly property var featured: st.featured || null
  readonly property var result: st.last_result || null
  readonly property var stats: st.stats || ({})
  readonly property bool activeMode: st.mode === "active"
  readonly property bool recording: st.recording === true
  readonly property bool grading: st.grading === true
  readonly property int intervalMinutes: st.interval_minutes || 45

  // Minutes of real use (keyboard/mouse in the last 2 minutes) since the last challenge.
  property int activeMinutes: 0
  property int activeStreak: 0
  property bool popupOpen: false

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function close() { popupOpen = false }
  function run(args) { Quickshell.execDetached([root.cli].concat(args)) }

  function shortText(s, n) {
    s = String(s || "")
    return s.length > n ? s.slice(0, n - 1) + "…" : s
  }

  readonly property string barLabel: {
    if (recording) return "󰍬 " + strings.t("bar.listening")
    if (grading) return "󰔟"
    if (pending) return "󰗊 " + (pending.kind === "new" ? strings.t("bar.new") : "?")
    return "󰗊 " + (featured ? shortText(featured.pl, 22) : "")
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      try { root.st = JSON.parse(text()) } catch (e) { }
    }
  }

  // First run (no state file yet) and pick up config edits on load.
  Component.onCompleted: statusProc.running = true

  Process {
    id: statusProc
    command: [root.cli, "status"]
    stdout: StdioCollector { }
  }

  Process {
    id: challengeProc
    command: [root.cli, "challenge"]
    stdout: StdioCollector {
      onStreamFinished: {
        var out = {}
        try { out = JSON.parse(text) } catch (e) { }
        // Busy (fullscreen, a call): try again in 5 minutes instead of 45.
        if (out.result === "skipped") root.activeMinutes = Math.max(0, root.intervalMinutes - 5)
        else root.activeMinutes = 0
      }
    }
  }

  IdleMonitor {
    id: idle
    timeout: 120
    respectInhibitors: false
  }

  Timer {
    interval: 60000
    running: true
    repeat: true
    onTriggered: {
      if (idle.isIdle) { root.activeStreak = 0; return }
      root.activeStreak++
      root.activeMinutes++
      // Only after a couple of minutes back at the keyboard, so a challenge
      // never lands on an empty desk or the moment you sit down.
      if (root.activeMinutes >= root.intervalMinutes && root.activeStreak >= 2
          && !root.pending && !challengeProc.running)
        challengeProc.running = true
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.barLabel
    active: !!root.pending || root.recording
    tooltipText: root.st.days_left !== undefined && root.st.days_left !== null
      ? strings.tn("bar.daysLeft", root.st.days_left).arg(Commons.I18n.formatNumber(root.st.days_left))
        + (root.featured && !root.pending ? "\n" + root.featured.en : "")
      : ""
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        if (root.activeMode) root.run(["say"]); else root.run(["next"])
      } else if (mouseButton === Qt.MiddleButton) {
        root.run(["mode", "toggle"])
      } else {
        root.popupOpen = !root.popupOpen
      }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    wrapMode: Text.Wrap
    width: parent ? parent.width : implicitWidth
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(340))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(8)

      // Header: countdown and mode
      Item {
        width: parent.width
        height: modeButton.implicitHeight
        Label {
          anchors.verticalCenter: parent.verticalCenter
          width: parent.width - modeButton.width
          font.pixelSize: Style.font.subtitle
          font.bold: true
          text: root.st.days_left !== undefined && root.st.days_left !== null
            ? strings.tn("popup.title", root.st.days_left).arg(Commons.I18n.formatNumber(root.st.days_left))
            : "Polski"
        }
        Button {
          id: modeButton
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          iconText: root.activeMode ? "󰍬" : "󰍭"
          text: root.activeMode ? strings.t("mode.active") : strings.t("mode.quiet")
          tooltipText: strings.t("mode.tooltip")
          bordered: true
          onClicked: root.run(["mode", "toggle"])
        }
      }

      PanelSeparator { width: parent.width }

      // The card: pending challenge, or the phrase of the moment
      Label {
        font.pixelSize: Style.font.caption
        opacity: 0.7
        text: root.pending
          ? (root.pending.kind === "new" ? strings.t("card.new") : strings.t("card.challenge"))
          : strings.t("card.featured")
      }

      Label {
        visible: !!root.pending && root.pending.kind !== "new"
        font.pixelSize: Style.font.subtitle
        text: root.pending ? strings.t("card.howToSay").arg(root.pending.en) : ""
      }

      readonly property var shown: root.pending || root.featured
      readonly property bool answerVisible: !root.pending || root.pending.revealed === true

      Column {
        width: parent.width
        spacing: Style.space(3)
        visible: !!column.shown && column.answerVisible
        Label {
          font.pixelSize: Style.font.display
          font.bold: true
          text: column.shown ? column.shown.pl : ""
        }
        Label {
          visible: column.shown && column.shown.alts && column.shown.alts.length > 0
          font.pixelSize: Style.font.caption
          opacity: 0.7
          text: column.shown && column.shown.alts ? strings.t("card.female").arg(column.shown.alts.join(" / ")) : ""
        }
        Label {
          font.family: "monospace"
          text: column.shown ? "[ " + column.shown.pron + " ]" : ""
          visible: column.shown && column.shown.pron !== ""
        }
        Label {
          visible: !root.pending || root.pending.kind === "new"
          opacity: 0.85
          text: column.shown ? column.shown.en : ""
        }
        Label {
          visible: column.shown && column.shown.note !== ""
          font.pixelSize: Style.font.caption
          font.italic: true
          opacity: 0.7
          text: column.shown ? column.shown.note : ""
        }
      }

      // Actions
      Flow {
        width: parent.width
        spacing: Style.space(6)

        Button {
          visible: root.activeMode && root.st.has_key === true
          iconText: root.recording ? "󰓛" : "󰍬"
          text: root.recording ? strings.t("action.stop") : root.grading ? strings.t("action.grading") : strings.t("action.speak")
          tooltipText: strings.t("action.speakTooltip")
          active: root.recording
          bordered: true
          onClicked: root.run(["rec", "toggle"])
        }
        Button {
          visible: root.activeMode && root.st.has_key === true && column.answerVisible
          iconText: "󰕾"
          text: strings.t("action.listen")
          onClicked: root.run(["say"])
        }
        Button {
          visible: !!root.pending && !column.answerVisible
          iconText: "󰈈"
          text: strings.t("action.reveal")
          bordered: true
          onClicked: root.run(["reveal"])
        }
        Button {
          visible: !!root.pending && column.answerVisible
          text: root.pending && root.pending.kind === "new" ? strings.t("rate.gotIt") : strings.t("rate.good")
          onClicked: root.run(["rate", "good"])
        }
        Button {
          visible: !!root.pending && root.pending.kind !== "new" && column.answerVisible
          text: strings.t("rate.hard")
          onClicked: root.run(["rate", "hard"])
        }
        Button {
          visible: !!root.pending && root.pending.kind !== "new" && column.answerVisible
          text: strings.t("rate.again")
          onClicked: root.run(["rate", "again"])
        }
        Button {
          visible: !!root.pending
          text: strings.t("action.skip")
          onClicked: root.run(["skip"])
        }
        Button {
          visible: !root.pending
          iconText: "󰐊"
          text: strings.t("action.challengeNow")
          onClicked: { root.activeMinutes = 0; root.run(["challenge", "--force"]) }
        }
        Button {
          visible: !root.pending
          iconText: "󰑐"
          text: strings.t("action.next")
          onClicked: root.run(["next"])
        }
      }

      // Last spoken result
      Label {
        visible: !!root.result && (root.result.score !== null && root.result.score !== undefined || !!root.result.error)
        font.pixelSize: Style.font.caption
        text: !root.result ? ""
          : root.result.error ? root.result.error
          : strings.t("result.line").arg(root.result.score).arg(root.result.pl).arg(root.result.heard || "—").arg(root.result.feedback || "")
      }

      Label {
        visible: root.activeMode && root.st.has_key === false
        font.pixelSize: Style.font.caption
        opacity: 0.7
        text: strings.t("hint.noKey")
      }

      PanelSeparator { width: parent.width }

      Label {
        font.pixelSize: Style.font.caption
        opacity: 0.7
        text: strings.t("stats.line")
          .arg(Commons.I18n.formatNumber(root.stats.learned || 0))
          .arg(Commons.I18n.formatNumber(root.stats.total || 0))
          .arg(Commons.I18n.formatNumber(root.stats.solid || 0))
          .arg(Commons.I18n.formatNumber(root.stats.streak || 0))
          + "\n" + (root.pending ? strings.t("stats.waiting")
            : strings.t("stats.next").arg(Commons.I18n.formatNumber(Math.max(0, root.intervalMinutes - root.activeMinutes))))
          + (root.st.busy ? "  ·  " + strings.t("stats.busy").arg(root.st.busy) : "")
      }
    }
  }
}
