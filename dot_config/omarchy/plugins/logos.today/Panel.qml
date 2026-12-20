import QtQuick
import QtQuick.Controls.Basic as Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// One place for what needs attention today. The panel only reads a cache file
// that a collector outside this public repo writes on a timer; it never talks
// to the network itself. Strings from that file are untrusted: they are shown
// only through PlainText (see tests/).
Panel {
  id: root
  moduleName: "logos.today"
  ipcTarget: "logos.today"

  readonly property string cachePath: Quickshell.env("HOME") + "/.cache/logos-today.json"
  readonly property string collector: "$HOME/.local/bin/today-collect"
  readonly property string asker: "$HOME/.local/bin/today-ask"

  property var model: null
  property var unfolded: ({})  // the folded lists that are open, by name; all closed again at the next opening
  property real now: Date.now() / 1000
  readonly property bool stale: Model.stale(model, now)
  property var looked: Model.parseLooked(lookedFile.text())
  readonly property var mark: Model.mark(model, looked, stale)
  readonly property var groups: Model.groups(model)
  readonly property var next: model ? model.calendar.next : null
  readonly property bool nextIsClose: !!next && next.start.slice(0, 10) <= Model.dayAfter(Model.isoDay(new Date(now * 1000)))
  readonly property var off: model ? model.calendar.off : []

  implicitWidth: button.implicitWidth + (lamps.visible ? lamps.width : 0)
  implicitHeight: button.implicitHeight

  function clock(seconds) {
    return new Date(seconds * 1000).toLocaleTimeString(Qt.locale(Commons.I18n.formatLocale), "HH:mm")
  }

  function dayText(day) {
    var date = Model.localDate(day + "T00:00")
    return date ? date.toLocaleString(Qt.locale(Commons.I18n.formatLocale), "ddd d MMM") : ""
  }

  // " · Mon 16 Nov" after a kit's age, nothing when the collector found no kit.
  function kitMade(day) {
    var made = Model.localDate(day + "T00:00")
    return made ? " · " + made.toLocaleString(Qt.locale(Commons.I18n.formatLocale), "ddd d MMM") : ""
  }

  // Fixed command, the address as one quoted argument, and only the two link shapes.
  function openUrl(url) {
    if (!(Model.isAdoUrl(url) || Model.isTicketUrl(url)) || !root.bar) return
    root.bar.run("xdg-open " + Util.shellQuote(url))
    root.close()
  }

  // Opens a terminal where the assistant walks through one item or all of
  // them, or where one backup kit is remade. The prompt is built by the
  // command; from here only fixed words or "reminder" with a checked file
  // stem go out.
  function ask(what, stem) {
    var args = ["all", "kit work", "kit personal"].indexOf(what) >= 0 ? what
      : what === "reminder" && Model.isStem(stem) ? "reminder " + Util.shellQuote(stem) : ""
    if (!root.bar || args === "") return
    root.bar.run(root.asker + " " + args)
    root.close()
  }

  // The row loses its frame when the collector has rewritten the file.
  function markSeen(id) {
    if (root.bar && Model.isTicketId(id)) root.bar.run(root.collector + " seen " + Util.shellQuote(id))
  }

  function fold(name) {
    var open = Object.assign({}, unfolded)
    open[name] = !open[name]
    unfolded = open
  }

  // Looked at on opening, and again on closing for what arrived meanwhile.
  onOpenedChanged: {
    if (opened) { unfolded = {}; file.reload() }
    if (!model) return
    looked = Model.lookNow(model)
    lookedFile.setText(JSON.stringify(looked) + "\n")
  }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  // These live outside the panel content, which is only built on first open:
  // the badge needs the data while the panel is closed.
  FileView {
    id: file
    path: root.cachePath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.model = Model.parse(text())
    onLoadFailed: root.model = null
  }

  // Ticket ids only. A file, so that a restart of the shell does not light everything up again.
  FileView {
    id: lookedFile
    path: Quickshell.env("HOME") + "/.cache/logos-today-looked.json"
    blockLoading: true
    printErrors: false
  }

  // The collector replaces the file by rename, which can lose the watch, so
  // also reload every minute; the same tick ages the data into "stale".
  Timer {
    interval: 60000
    running: true
    repeat: true
    onTriggered: { root.now = Date.now() / 1000; file.reload() }
  }

  // The calendar is about dates, the lamps beside it about new tickets. Colour only for what came after the last look.
  BarIconButton {
    id: button
    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
    bar: root.bar
    text: ({ ok: "\u{f00ef}", late: "\u{f0a31}", unknown: "\u{f0692}" })[root.mark.icon]  // calendar with a check, "!" or "?"
    foreground: root.mark.icon === "unknown" ? "#f0dca0" : root.barForeground  // literal: the shell has no warning colour
    tooltipText: root.stale ? (root.model ? strings.t("stale").arg(root.clock(root.model.generated)) : strings.t("noData"))
      : [root.mark.failed ? strings.t("tip.failed") : "",
         root.mark.late > 0 ? strings.t("tip.late").arg(root.mark.late) : "",
         root.mark.soon > 0 ? strings.t("tip.soon").arg(root.mark.soon) : "",
         root.mark.lamps > 0 ? strings.t("tip.new").arg(root.mark.lamps) : ""].filter(function(part) { return part !== "" }).join(" · ") || strings.t("tip.none")
    active: root.mark.loud
    onPressed: function(b) { root.toggle() }
  }

  // One lamp per new ticket, at most three and a "+". Lit until the panel is opened, then an outline until "seen".
  MouseArea {
    id: lamps
    readonly property var colors: Border.surfaceSpec("popups", "border", Color.accent, 2).gradient.colors
    readonly property real pad: (Style.bar.iconSlot - button.canvasSize) / 2  // the button's empty edge, kept on the far side too
    visible: root.mark.lamps > 0 && !button.vertical
    anchors { left: button.right; leftMargin: -pad; top: parent.top; bottom: parent.bottom }
    width: row.width + Style.space(4)
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onEntered: if (root.bar) root.bar.showTooltip(button, button.tooltipText)
    onExited: if (root.bar) root.bar.hideTooltip(button)
    onClicked: root.toggle()

    Row {
      id: row
      x: Style.space(4)
      anchors.verticalCenter: parent.verticalCenter
      anchors.verticalCenterOffset: Style.space(1)  // the calendar's body, its rings left out
      spacing: Style.space(2)

      Repeater {
        model: 3
        Rectangle {
          id: lamp
          required property int index
          readonly property bool lit: index < root.mark.lit
          visible: index < root.mark.lamps
          anchors.verticalCenter: parent.verticalCenter
          width: Style.space(9)
          height: Style.space(5)
          radius: height / 2
          color: "transparent"
          border.width: lit ? 0 : 1
          border.color: Qt.rgba(root.barForeground.r, root.barForeground.g, root.barForeground.b, 0.6)

          Rectangle {
            anchors.fill: parent
            radius: parent.radius
            opacity: lamp.lit ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Style.duration(700); easing.type: Easing.OutCubic } }  // the only motion: coming on, going out
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0; color: lamps.colors.length ? lamps.colors[0] : Color.accent }
              GradientStop { position: 1; color: lamps.colors.length ? lamps.colors[lamps.colors.length - 1] : Color.accent }
            }
          }
        }
      }

      PlainText {
        visible: root.mark.lamps > 3
        anchors.verticalCenter: parent.verticalCenter
        text: "+"
        color: root.barForeground
        font.family: button.fontFamily
        font.pixelSize: button.fontSize
        renderType: Text.NativeRendering
      }
    }
  }
  // The bar's line under an open panel, centred by the bar: as wide as what is painted.
  readonly property real openPanelIndicatorWidth: lamps.visible ? implicitWidth - 2 * lamps.pad : 0

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      // shortcut: mouse only inside the panel (Esc and Tab work), add a row cursor if the keyboard is wanted
      Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.implicitHeight
        // Always drawn when there is more below: the only sign of it when the edge falls between two rows.
        Controls.ScrollBar.vertical: Controls.ScrollBar {
          visible: size < 1
          policy: Controls.ScrollBar.AlwaysOn
          padding: 0
          contentItem: Rectangle { implicitWidth: Style.space(4); radius: width / 2; color: root.bar.foreground; opacity: 0.5 }
        }
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
          id: column
          width: parent.width - (flick.contentHeight > flick.height ? Style.space(12) : 0)
          spacing: Style.space(10)

          Item {
            width: parent.width
            implicitHeight: Math.max(heading.implicitHeight, walk.height)

            Label {
              id: heading
              anchors.verticalCenter: parent.verticalCenter
              text: strings.t("title")
              font.pixelSize: Style.font.title
              font.bold: true
            }

            Label {
              anchors.left: heading.right
              anchors.leftMargin: Style.space(10)
              anchors.baseline: heading.baseline
              width: Math.min(implicitWidth, parent.width - heading.width - walk.width - Style.space(20))
              dim: !root.stale
              color: root.stale ? root.bar.urgent : root.bar.foreground
              font.pixelSize: Style.font.caption
              text: !root.model ? strings.t("noData")
                : strings.t(root.stale ? "stale" : "updated").arg(root.clock(root.model.generated))
            }

            Pill {
              id: walk
              visible: !!root.model
              anchors { right: parent.right; verticalCenter: parent.verticalCenter }
              text: strings.t("askAll")
              onClicked: root.ask("all", "")
            }
          }

          Problem { text: root.model ? root.model.plane.error : "" }

          Label {
            visible: !!root.model && root.model.plane.skipped
            dim: true
            font.pixelSize: Style.font.caption
            text: strings.t("plane.skipped")
          }

          // ---------- 1. Now: overdue, today, tomorrow ----------
          Header { text: strings.t("now") }
          Repeater { model: root.groups.now; Ticket {} }
          Meeting { visible: root.nextIsClose }

          Repeater {
            model: root.model ? root.model.reminders.timers : []
            Entry {
              required property var modelData
              title: modelData.title
              side: modelData.due
            }
          }

          Label {
            visible: !!root.model && root.model.plane.error === "" && root.groups.now.length + root.model.reminders.timers.length === 0 && !root.nextIsClose
            dim: true
            text: strings.t("now.none")
          }

          // ---------- 2. New, then the rest with a near date ----------
          Header { visible: root.groups.fresh.length > 0; text: strings.t("new") }
          Repeater { model: root.groups.fresh; Ticket {} }

          Header { visible: root.groups.soon.length > 0; text: strings.t("soon") }
          Repeater { model: root.groups.soon; Ticket {} }

          // ---------- 3. Reviews and approvals ----------
          PanelSeparator { foreground: root.bar.foreground }

          Item {
            width: parent.width
            implicitHeight: Math.max(waitingHeader.implicitHeight, adoSwitch.implicitHeight)

            Header {
              id: waitingHeader
              anchors.verticalCenter: parent.verticalCenter
              text: strings.t("waiting")
            }

            ToggleSwitch {
              id: adoSwitch
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              trackHeight: Style.space(16)
              foreground: root.bar.foreground
              checked: !!root.model && root.model.ado.enabled
              // The switch moves when the collector has rewritten the file (after any run in progress).
              onToggled: if (root.bar) root.bar.run(root.collector + (checked ? " ado off" : " ado on"))
            }
          }

          Problem { text: root.model ? root.model.ado.error : "" }

          Repeater {
            model: root.model ? root.model.ado.items : []
            Entry {
              required property var modelData
              title: modelData.title
              side: modelData.approval ? strings.t("waiting.approval") : ""
              detail: modelData.where
              url: modelData.url
            }
          }

          Label {
            visible: !!root.model && root.model.ado.error === "" && root.model.ado.items.length === 0
            dim: true
            text: strings.t(root.model && !root.model.ado.enabled ? "waiting.off" : "waiting.none")
          }

          // ---------- 4. Folded: one line each, opened by a click ----------
          PanelSeparator { foreground: root.bar.foreground }

          Entry {
            visible: root.groups.waiting.length > 0
            title: strings.t("waitingOps").arg(Commons.I18n.formatNumber(root.groups.waiting.length))
            foldName: "waiting"
          }
          Repeater { model: root.unfolded.waiting ? root.groups.waiting : []; Ticket {} }

          Problem { text: root.model ? root.model.reminders.error : "" }
          Entry {
            visible: !!root.model && root.model.reminders.error === ""
            title: strings.t("reminders").arg(Commons.I18n.formatNumber(root.model ? root.model.reminders.total : 0))
            foldName: "reminders"
          }
          Repeater {
            model: root.model && root.unfolded.reminders ? root.model.reminders.items : []
            Entry {
              required property var modelData
              title: modelData.title
              side: modelData.due
              detail: modelData.description
              ask: modelData.stem !== "" ? "reminder" : ""
              stem: modelData.stem
            }
          }
          Label {
            visible: !!root.model && !!root.unfolded.reminders && root.model.reminders.later + root.model.reminders.undated > 0
            dim: true
            font.pixelSize: Style.font.caption
            text: root.model ? strings.t("reminders.rest")
              .arg(Commons.I18n.formatNumber(root.model.reminders.later))
              .arg(Commons.I18n.formatNumber(root.model.reminders.undated)) : ""
          }

          Entry {
            visible: !!root.model && root.model.plane.error === ""
            title: strings.t("plane").arg(Commons.I18n.formatNumber(root.groups.rest.length + (root.model ? root.model.plane.more : 0)))
            foldName: "tickets"
          }
          Repeater { model: root.unfolded.tickets ? root.groups.rest : []; Ticket {} }
          Label {
            visible: !!root.model && !!root.unfolded.tickets && root.model.plane.more > 0
            dim: true
            font.pixelSize: Style.font.caption
            text: root.model ? strings.t("plane.more").arg(Commons.I18n.formatNumber(root.model.plane.more)) : ""
          }

          // Tickets set aside from the list above, those in progress first.
          Entry {
            visible: !!root.model && !!root.unfolded.tickets && root.model.plane.hidden > 0
            title: root.model ? strings.t("plane.hidden").arg(Commons.I18n.formatNumber(root.model.plane.hidden)) : ""
            foldName: "hidden"
          }
          Repeater {
            model: root.model && root.unfolded.tickets && root.unfolded.hidden ? root.model.plane.hiddenItems : []
            Ticket { opacity: modelData.started ? 1 : 0.6 }
          }

          // ---------- 5. Next meeting, when it is not in Now ----------
          PanelSeparator { visible: !root.nextIsClose; foreground: root.bar.foreground }
          Header { visible: !root.nextIsClose; text: strings.t("meeting") }
          Problem { text: root.model ? root.model.calendar.error : "" }
          Meeting { visible: !!root.next && !root.nextIsClose }

          Label {
            visible: !!root.model && root.model.calendar.error === "" && !root.next
            dim: true
            text: strings.t("meeting.none")
          }

          // ---------- 5b. Days off (Outlook "out of office", next 30 days) ----------
          PanelSeparator { visible: root.off.length > 0; foreground: root.bar.foreground }
          Header { visible: root.off.length > 0; text: strings.t("off") }
          Repeater {
            model: root.off
            Label {
              required property var modelData
              text: Model.offText(modelData, function(date, pattern) {
                return date.toLocaleString(Qt.locale(Commons.I18n.formatLocale), pattern) })
            }
          }

          // ---------- 6. Backup age ----------
          PanelSeparator { foreground: root.bar.foreground }
          Header { text: strings.t("kit") }
          Problem { text: root.model ? root.model.kit.error : "" }

          // Each row remakes its kit in a floating terminal, at any time; it
          // turns red once that kit is due (the collector's weekly rule). The
          // second line is how the last remake ended.
          Repeater {
            model: root.model && root.model.kit.error === "" ? ["recovery", "personal"] : []
            Entry {
              required property string modelData
              titleColor: root.model && root.model.kit.staleKits.indexOf(modelData) >= 0 ? root.bar.urgent : root.bar.foreground
              title: strings.t("kit." + modelData).arg(Commons.I18n.formatNumber(root.model ? root.model.kit[modelData] : 0))
                + (root.model ? root.kitMade(root.model.kit.made[modelData]) : "")
              detail: root.model ? Model.kitRunText(root.model.kit.last[modelData], function(key) { return strings.t(key) }) : ""
              side: strings.t("kit.remake")
              button: true
              ask: modelData === "recovery" ? "kit work" : "kit personal"
            }
          }
        }
      }
    }
  }

  component Label: PlainText {
    property bool dim: false
    color: root.bar.foreground
    opacity: dim ? 0.6 : 1
    font.family: root.bar.fontFamily
    font.pixelSize: Style.font.bodySmall
    width: Math.min(implicitWidth, parent ? parent.width : implicitWidth)
  }

  component Header: PanelSectionHeader {
    foreground: root.bar.foreground
    fontFamily: root.bar.fontFamily
  }

  // A section's error, as the collector wrote it.
  component Problem: Label {
    visible: text !== ""
    color: root.bar.urgent
    width: parent ? parent.width : implicitWidth
  }

  component Ticket: Entry {
    required property var modelData
    title: Model.shortTitle(modelData.title, modelData.due)
    titleColor: modelData.late ? root.bar.urgent : root.bar.foreground
    titleLines: 2  // the hotel's name comes late in these titles
    side: root.dayText(modelData.due)
    detail: modelData.id + " · " + modelData.state + (modelData.priority !== "" && modelData.priority !== "none" ? " · " + modelData.priority : "")
      + (modelData.unassigned ? " · " + strings.t("ops.nobody") : "")
    url: modelData.url
    freshId: modelData.fresh ? modelData.id : ""
  }

  component Meeting: Entry {
    title: root.next ? root.next.title : ""
    side: root.next ? root.dayText(root.next.start.slice(0, 10)) : ""
    detail: root.next ? root.next.start.slice(11, 16) + " - " + root.next.end.slice(11, 16) : ""
  }

  // Title with an optional right-hand note and a second, dimmer line; a row
  // with a url opens it on click, one with an ask word asks for a walk-through.
  // With button set, the note is drawn as a pill that fills while the row is hovered.
  // With foldName set, the row shows and hides the list below it.
  // With freshId set, the theme's window border stands around the row until its "seen" pill is clicked.
  component Entry: Item {
    id: entry
    property string title: ""
    property string foldName: ""
    property string side: foldName === "" ? "" : strings.t(root.unfolded[foldName] ? "fold.hide" : "fold.show")
    property string detail: ""
    property string url: ""
    property string ask: ""
    property string stem: ""
    property bool button: false
    readonly property real pad: button ? Style.space(8) : 0
    property color titleColor: root.bar.foreground
    property int titleLines: 1
    property string freshId: ""
    readonly property real inset: freshId !== "" ? Style.space(8) : 0

    width: parent ? parent.width : 0
    implicitHeight: lines.implicitHeight + 2 * inset

    BorderOverlay {
      id: frame
      visible: entry.freshId !== ""
      radius: Style.cornerRadius
      readonly property var spec: Border.surfaceSpec("popups", "border", Color.accent, 2)
      property real turn: 0
      borderSpec: ({ color: spec.color, widths: spec.widths,
                     gradient: { colors: spec.gradient.colors, angle: spec.gradient.angle + turn, enabled: spec.gradient.enabled } })
      NumberAnimation on turn {  // one turn when the panel opens, then still
        running: frame.visible && frame.spec.gradient.enabled && root.opened
        from: 0; to: 360; duration: 5000; easing.type: Easing.OutCubic
      }
    }

    Rectangle {
      anchors.fill: parent
      anchors.margins: entry.inset > 0 ? 0 : -Style.space(4)
      radius: Style.cornerRadius
      color: root.bar.foreground
      opacity: hover.containsMouse ? 0.08 : 0
    }

    Column {
      id: lines
      x: entry.inset
      y: entry.inset
      width: parent.width - 2 * entry.inset
      spacing: Style.space(2)

      Item {
        width: parent.width
        implicitHeight: titleText.implicitHeight

        Label {
          id: titleText
          width: parent.width - (sideText.text !== "" ? sideText.width + 2 * entry.pad + Style.space(10) : 0)
          text: entry.title
          color: entry.titleColor
          wrapMode: Text.Wrap
          maximumLineCount: entry.titleLines
        }

        Rectangle {
          visible: entry.button && sideText.text !== ""
          anchors.fill: sideText
          anchors.leftMargin: -entry.pad
          anchors.rightMargin: -entry.pad
          anchors.topMargin: -Style.space(1)
          anchors.bottomMargin: -Style.space(1)
          radius: height / 2
          color: Qt.rgba(border.color.r, border.color.g, border.color.b, hover.containsMouse ? 0.2 : 0)
          border.width: 1
          border.color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.6)
        }

        Label {
          id: sideText
          anchors.right: parent.right
          anchors.rightMargin: entry.pad
          dim: !(entry.button && hover.containsMouse)
          text: entry.side
        }
      }

      Label {
        visible: text !== ""
        width: parent.width - (seen.visible ? seen.width + Style.space(10) : 0)
        dim: true
        font.pixelSize: Style.font.caption
        text: entry.detail
      }
    }

    MouseArea {
      id: hover
      anchors.fill: parent
      enabled: entry.url !== "" || entry.ask !== "" || entry.foldName !== ""
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: entry.foldName !== "" ? root.fold(entry.foldName) : entry.url !== "" ? root.openUrl(entry.url) : root.ask(entry.ask, entry.stem)
    }

    Pill {  // after the row's own mouse area, so it takes the click
      id: seen
      visible: entry.freshId !== ""
      anchors { right: parent.right; bottom: parent.bottom; margins: entry.inset }
      text: strings.t("ops.seen")
      reach: entry.inset
      onClicked: root.markSeen(entry.freshId)
    }
  }

  component Pill: Rectangle {
    id: pill
    property alias text: pillText.text
    property real reach: 0  // how far the click target goes past the edge
    signal clicked()
    width: pillText.implicitWidth + 2 * Style.space(8)
    height: pillText.implicitHeight + 2 * Style.space(1)
    radius: height / 2
    color: Qt.rgba(border.color.r, border.color.g, border.color.b, pillMouse.pressed ? 0.4 : pillMouse.containsMouse ? 0.2 : 0)
    border.width: 1
    border.color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, 0.6)

    Label {
      id: pillText
      anchors.centerIn: parent
      font.pixelSize: Style.font.caption
    }

    MouseArea {
      id: pillMouse
      anchors.fill: parent
      anchors.margins: -pill.reach
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: pill.clicked()
    }
  }
}
