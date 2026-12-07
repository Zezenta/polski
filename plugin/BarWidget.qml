import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Polski: a Polish phrase in the bar, and a short exercise every N minutes of
// *active* use. Every state tells you exactly what to do next.
// All the logic lives in the `polski` CLI; this widget reads its state file
// and calls it.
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
  readonly property bool voiceMode: st.mode === "active"
  readonly property bool hasKey: st.has_key === true
  readonly property bool canSpeak: voiceMode && hasKey
  readonly property bool recording: st.recording === true
  readonly property bool grading: st.grading === true
  readonly property int intervalMinutes: st.interval_minutes || 45

  // "learn": a new phrase to repeat. "quiz": English shown, say it in Polish.
  readonly property bool isLearn: !!pending && pending.kind === "new"
  readonly property bool isQuiz: !!pending && pending.kind !== "new"
  readonly property bool answerShown: !pending || isLearn || pending.revealed === true
  readonly property var shown: pending || featured
  // A spoken result from the last 15 minutes is worth showing.
  readonly property bool freshResult: !!result && (result.score !== null && result.score !== undefined || !!result.error)
    && (Date.now() / 1000 - (result.at || 0)) < 900

  // Minutes of real use (keyboard/mouse in the last 2 minutes) since the last exercise.
  property int activeMinutes: 0
  property int activeStreak: 0
  property bool popupOpen: false

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function close() { popupOpen = false }
  function run(args) { Quickshell.execDetached([root.cli].concat(args)) }

  function shortText(s, n) {
    s = String(s || "").replace(/[.!?]+$/, "")
    return s.length > n ? s.slice(0, n - 1) + "…" : s
  }

  readonly property string barLabel: {
    if (recording) return "󰍬 " + strings.t("bar.recording")
    if (grading) return "󰔟 " + strings.t("bar.checking")
    if (isLearn) return "󰗊 " + strings.t("bar.repeat").arg(shortText(pending.pl, 18))
    if (isQuiz) return "󰗊 " + strings.t("bar.quiz").arg(shortText(pending.en, 18))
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
      // Only after a couple of minutes back at the keyboard, so an exercise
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
    tooltipText: {
      var lines = []
      if (root.pending) lines.push(strings.t("tooltip.pending"))
      else if (root.featured) lines.push(root.featured.en)
      if (root.st.days_left !== undefined && root.st.days_left !== null)
        lines.push(strings.tn("bar.daysLeft", root.st.days_left).arg(Commons.I18n.formatNumber(root.st.days_left)))
      lines.push(root.voiceMode ? strings.t("tooltip.clicksVoice") : strings.t("tooltip.clicksSilent"))
      return lines.join("\n")
    }
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        if (root.canSpeak) root.run(["say"]); else root.run(["next"])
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

  component Step: Label {
    font.pixelSize: Style.font.body
    leftPadding: Style.space(4)
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(360))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      width: parent.width
      spacing: Style.space(8)

      // ---- Header: countdown and mode switch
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
          iconText: root.voiceMode ? "󰕾" : "󰖁"
          text: root.voiceMode ? strings.t("mode.voice") : strings.t("mode.silent")
          tooltipText: strings.t("mode.switch")
          bordered: true
          onClicked: root.run(["mode", "toggle"])
        }
      }
      Label {
        font.pixelSize: Style.font.caption
        opacity: 0.7
        text: root.voiceMode ? strings.t("mode.voiceExplain") : strings.t("mode.silentExplain")
      }

      PanelSeparator { width: parent.width }

      // ---- What kind of card this is
      Label {
        font.pixelSize: Style.font.caption
        font.bold: true
        color: root.pending ? (root.bar ? root.bar.urgent : Commons.Color.urgent) : Commons.Color.popups.text
        text: root.isLearn ? strings.t("card.learn")
          : root.isQuiz ? strings.t("card.quiz")
          : strings.t("card.featured")
      }

      // Quiz prompt: the English you have to say in Polish
      Label {
        visible: root.isQuiz
        font.pixelSize: Style.font.heading
        font.bold: true
        text: root.isQuiz ? "«" + root.pending.en + "»" : ""
      }

      // The Polish phrase (hidden during a quiz until you show the answer)
      Column {
        width: parent.width
        spacing: Style.space(3)
        visible: !!root.shown && root.answerShown
        Label {
          font.pixelSize: Style.font.display
          font.bold: true
          text: root.shown ? root.shown.pl : ""
        }
        Label {
          visible: !!root.shown && !!root.shown.alts && root.shown.alts.length > 0
          font.pixelSize: Style.font.caption
          opacity: 0.7
          text: root.shown && root.shown.alts ? strings.t("card.female").arg(root.shown.alts.join(" / ")) : ""
        }
        Label {
          visible: !!root.shown && !!root.shown.pron
          text: root.shown ? strings.t("card.sounds").arg(root.shown.pron) : ""
        }
        Label {
          visible: !root.isQuiz
          opacity: 0.85
          text: root.shown ? strings.t("card.means").arg(root.shown.en) : ""
        }
        Label {
          visible: !!root.shown && !!root.shown.note
          font.pixelSize: Style.font.caption
          font.italic: true
          opacity: 0.7
          text: root.shown ? root.shown.note : ""
        }
      }

      // ---- Exactly what to do now
      Rectangle {
        width: parent.width
        height: steps.implicitHeight + Style.space(16)
        radius: Style.space(6)
        color: Qt.rgba(Commons.Color.popups.text.r, Commons.Color.popups.text.g, Commons.Color.popups.text.b, 0.06)

        Column {
          id: steps
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          anchors.margins: Style.space(8)
          spacing: Style.space(3)

          Label {
            font.pixelSize: Style.font.caption
            font.bold: true
            opacity: 0.7
            text: strings.t("steps.title")
          }

          // Recording right now
          Step { visible: root.recording; text: strings.t("steps.recording") }
          Step { visible: root.grading; text: strings.t("steps.grading") }

          // New phrase, voice mode
          Step { visible: !root.recording && !root.grading && root.isLearn && root.canSpeak; text: strings.t("steps.learnVoice1") }
          Step { visible: !root.recording && !root.grading && root.isLearn && root.canSpeak; text: strings.t("steps.learnVoice2").arg(root.shown ? root.shown.pl : "") }
          Step { visible: !root.recording && !root.grading && root.isLearn && root.canSpeak; text: strings.t("steps.learnVoice3") }

          // New phrase, silent mode
          Step { visible: root.isLearn && !root.canSpeak; text: strings.t("steps.learnSilent1") }
          Step { visible: root.isLearn && !root.canSpeak; text: strings.t("steps.learnSilent2") }

          // Quiz, voice mode
          Step { visible: !root.recording && !root.grading && root.isQuiz && root.canSpeak && !root.answerShown; text: strings.t("steps.quizVoice1") }
          Step { visible: !root.recording && !root.grading && root.isQuiz && root.canSpeak && !root.answerShown; text: strings.t("steps.quizVoice2") }
          Step { visible: !root.recording && !root.grading && root.isQuiz && root.canSpeak && !root.answerShown; text: strings.t("steps.quizVoice3") }

          // Quiz, silent mode (or answer already shown)
          Step { visible: root.isQuiz && !root.canSpeak && !root.answerShown; text: strings.t("steps.quizSilent1") }
          Step { visible: root.isQuiz && !root.canSpeak && !root.answerShown; text: strings.t("steps.quizSilent2") }
          Step { visible: root.isQuiz && root.answerShown && !root.recording && !root.grading; text: strings.t("steps.rate") }

          // Nothing pending
          Step { visible: !root.pending && !root.recording && !root.grading; text: strings.t("steps.idle1").arg(Commons.I18n.formatNumber(Math.max(0, root.intervalMinutes - root.activeMinutes))) }
          Step { visible: !root.pending && !root.recording && !root.grading; text: root.canSpeak ? strings.t("steps.idleVoice") : strings.t("steps.idleSilent") }
        }
      }

      // ---- Buttons
      Flow {
        width: parent.width
        spacing: Style.space(6)

        Button {
          visible: root.canSpeak && root.answerShown
          iconText: "󰕾"
          text: strings.t("action.hear")
          bordered: true
          onClicked: root.run(["say"])
        }
        Button {
          visible: root.canSpeak && !root.grading
          iconText: root.recording ? "󰓛" : "󰍬"
          text: root.recording ? strings.t("action.stop") : strings.t("action.record")
          tooltipText: strings.t("action.recordTooltip")
          active: root.recording
          bordered: true
          onClicked: root.run(["rec", "toggle"])
        }
        Button {
          visible: root.isQuiz && !root.answerShown
          iconText: "󰈈"
          text: strings.t("action.reveal")
          bordered: true
          onClicked: root.run(["reveal"])
        }
        Button {
          visible: root.isLearn && !root.canSpeak
          iconText: "󰄬"
          text: strings.t("action.gotIt")
          bordered: true
          onClicked: root.run(["rate", "good"])
        }
        Button {
          visible: root.isQuiz && root.answerShown
          text: "󰄬 " + strings.t("rate.good")
          onClicked: root.run(["rate", "good"])
        }
        Button {
          visible: root.isQuiz && root.answerShown
          text: "≈ " + strings.t("rate.hard")
          onClicked: root.run(["rate", "hard"])
        }
        Button {
          visible: root.isQuiz && root.answerShown
          text: "󰅖 " + strings.t("rate.again")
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
          text: strings.t("action.practiceNow")
          bordered: true
          onClicked: { root.activeMinutes = 0; root.run(["challenge", "--force"]) }
        }
        Button {
          visible: !root.pending
          iconText: "󰑐"
          text: strings.t("action.next")
          onClicked: root.run(["next"])
        }
      }

      // ---- How the last spoken answer went
      Column {
        width: parent.width
        spacing: Style.space(2)
        visible: root.freshResult
        PanelSeparator { width: parent.width }
        Label {
          font.bold: true
          text: !root.result ? "" : root.result.error ? strings.t("result.error")
            : strings.t("result.score").arg(root.result.score).arg(root.result.pl)
        }
        Label {
          visible: !!root.result && !root.result.error
          text: root.result ? strings.t("result.heard").arg(root.result.heard || "—") : ""
        }
        Label {
          font.italic: true
          text: !root.result ? "" : root.result.error ? root.result.error : (root.result.feedback || "")
        }
      }

      Label {
        visible: root.voiceMode && !root.hasKey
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
          + (root.st.busy ? "\n" + strings.t("stats.busy").arg(root.st.busy) : "")
      }
    }
  }
}
