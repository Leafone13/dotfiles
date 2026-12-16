import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons

// A wallpaper comes alive when ~/.local/share/elune-breath/<its file name>.mask.png exists (made by
// mask.sh, with .life.png for a creature, .petals.png for falling petals and .sway.png for a bough beside it). This layer then
// redraws the whole picture over the stock wallpaper, moving. No mask, no layer.
Item {
  id: root
  property var shell: null
  property real period: 6.5    // seconds per breath
  property real strength: 0.6  // peak opacity of the breath
  property real haloLag: 0.25  // the halo follows the lines this share of a breath later (1.6 s), 0 = all at once
  property real waveEvery: 4       // breaths between two lights climbing the tree
  property real waveStrength: 2.1
  property real rippleStrength: 0.9 // how much brighter the scene's own lights get as that light passes on to the moon
  property real mistStrength: 60   // mask pixels the sky travels in 36 s
  property real rippleLarge: 0.2    // the share of it a large bright thing takes (the moon): in full it outshone the emblem
  property real creatureRipple: 0.25 // the share of that the creature takes: in full the owl flares
  property real moteStrength: 1.8  // any strength at 0 switches that effect off
  property real owlPeriod: period  // the creature, if the wallpaper has one: it breathes with the tree
  property real owlStrength: 0.018 // how far its body swells, as a share of its distance from its feet
  property real petalStrength: 1 // peak opacity of the falling petals, if the wallpaper has any
  property real swayStrength: 0.054 // radians the bough turns in a gust, if the wallpaper has one: 18 px at a twig's tip (the wind is meant to be seen, unlike the rest)
  property real parallax: 5        // mask pixels between the far sky and the nearest ground as the viewer shifts their weight, 0 = off
  property real dolly: 4           // the same as the viewer leans in and back, at the screen's side edge (none in the middle), 0 = off
  property real blinkEvery: 7      // seconds between chances to blink; it takes about half of them
  property int fps: 20
  // to see where each effect lives: echo "2 6" > ~/.local/state/logos-breath-demo makes everything
  // twice as strong and 6 times faster, at once; echo "1 1" goes back. The strengths above
  // already hold six times the first calm set (the demo "6 1", kept)
  readonly property var demoWords: demoFile.text().trim().split(/\s+/)
  readonly property real demo: parseFloat(demoWords[0]) || 1
  // speed 0 pauses it where it stands: echo "1 0"; echo "1 1" lets it go on
  readonly property bool stopped: parseFloat(demoWords[1]) === 0
  readonly property real demoSpeed: parseFloat(demoWords[1]) || 1
  // a third word makes what moves the painting travel farther (depth, lean, the bough's sway), light untouched:
  // echo "1 3 3" = three times faster and farther. No more than 3: past that the picture bends at the trunk's edge
  readonly property real demoMotion: Math.min(3, parseFloat(demoWords[2]) || 1)

  property real breathPhase: 0
  property real wave: 2
  property real t: 0
  property int ticks: 0
  property real owl: 0
  property real blink: 0
  property string wallpaper: ""
  readonly property string maskUrl: wallpaper ? "file://" + home + "/.local/share/elune-breath/" + wallpaper.split("/").pop() + ".mask.png" : ""
  // asked once here, not per screen: a screen that goes away must not stop the clock
  readonly property bool masked: probe.status === Image.Ready
  readonly property string home: Quickshell.env("HOME")
  readonly property bool fullscreen: Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.hasFullscreen : false

  // for ~/.local/bin/breath-check, which tells a quiet wallpaper from a dead one
  ShellIpc {
    target: "logos.breath"
    function state(): string {
      var drawn = 0  // screens whose picture is loaded and on show
      for (var panel of screens.instances) if (panel.drawing) drawn += 1
      return JSON.stringify({ wallpaper: root.wallpaper, masked: root.masked, drawn: drawn, ticks: root.ticks,
                              paused: root.fullscreen ? "fullscreen" : root.unseen ? "unseen" : root.stopped ? "by hand" : "" })
    }
  }

  Image { id: probe; source: root.maskUrl; visible: false }

  FileView {
    id: demoFile
    path: root.home + "/.local/state/logos-breath-demo"
    watchChanges: true; printErrors: false
    onFileChanged: reload()
  }

  // shortcut: the shell tells plugins nothing about a wallpaper change, so Omarchy's wallpaper daemon is
  // asked every second which picture is up and whether anyone can see it; replace when the shell does.
  // The lock is asked of this shell, not the daemon: the daemon serves one session only, and with a
  // second Hyprland session it reports the other one's lock (the wallpaper stood still for three days)
  property bool unseen: false
  Process {
    id: status
    command: ["sh", "-c", "owe status; echo; omarchy-shell lock isLocked"]
    stdout: StdioCollector {
      onStreamFinished: {
        var now = ({})
        var lines = text.trim().split("\n")
        try { now = JSON.parse(lines[0]) } catch (e) {}
        root.wallpaper = now.source_path || ""
        // no answer from the lock counts as not locked
        root.unseen = lines[lines.length - 1].trim() === "true" || !!now.monitors_off
      }
    }
  }
  Timer { interval: 1000; running: true; repeat: true; triggeredOnStart: true; onTriggered: status.running = true }

  // Hyprland's workspace list does not follow fullscreen on its own
  Connections {
    target: Hyprland
    function onRawEvent(event) { if (event && event.name === "fullscreen") Hyprland.refreshWorkspaces() }
  }

  Timer {
    interval: 1000 / root.fps; repeat: true
    running: root.masked && !root.fullscreen && !root.unseen && !root.stopped
    // from the clock, so a late tick never shifts the rhythm
    onTriggered: {
      var now = Date.now() / 1000 * root.demoSpeed
      root.breathPhase = (now % root.period) / root.period
      // leaves the foot as an inhale begins and takes a breath and a half to reach the crown
      root.wave = (now % (root.period * root.waveEvery)) / (root.period * 1.5)
      root.t = now % 3600
      root.ticks += 1
      root.owl = 0.5 - 0.5 * Math.cos(2 * Math.PI * (now % root.owlPeriod) / root.owlPeriod)
      // a third of a second, in the slots a fixed scramble of the slot's number picks
      var slot = Date.now() / 1000 / root.blinkEvery, into = (slot % 1) * root.blinkEvery / 0.33
      var picked = Math.abs(Math.sin(Math.floor(slot) * 12.9898) * 43758.5453) % 1 > 0.5
      root.blink = picked && into < 1 ? Math.sin(Math.PI * into) : 0
    }
  }

  Variants {
    id: screens
    model: Quickshell.screens
    PanelWindow {
      required property var modelData
      screen: modelData
      visible: root.masked
      readonly property bool drawing: visible && artImage.status === Image.Ready && light.status !== ShaderEffect.Error
      anchors { top: true; bottom: true; left: true; right: true }
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      mask: Region {}   // clicks fall through to the desktop
      // redraws the picture above the stock wallpaper: two surfaces on the background layer have no fixed order
      WlrLayershell.namespace: "logos-breath"
      WlrLayershell.layer: WlrLayer.Bottom
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

      Image {
        id: maskImage
        visible: false
        source: root.maskUrl
      }
      Image { id: lifeImage; visible: false; source: root.maskUrl.replace(".mask.png", ".life.png") }
      Image { id: petalImage; visible: false; source: root.maskUrl.replace(".mask.png", ".petals.png") }
      Image { id: depthImage; visible: false; source: root.maskUrl.replace(".mask.png", ".depth.png") }
      Image { id: swayImage; visible: false; source: root.maskUrl.replace(".mask.png", ".sway.png") }
      Image {
        id: artImage
        visible: false
        source: root.masked ? "file://" + root.wallpaper : ""
        // in full size, not the screen's: drifting by part of a pixel then blurs fine detail far less
      }
      ShaderEffect {
        id: light
        // covers the screen the way the wallpaper does (aspect crop, centred)
        readonly property real fit: Math.max(parent.width / Math.max(1, maskImage.implicitWidth), parent.height / Math.max(1, maskImage.implicitHeight))
        width: maskImage.implicitWidth * fit; height: maskImage.implicitHeight * fit
        anchors.centerIn: parent
        property var mask: maskImage
        property var art: artImage
        property var life: lifeImage
        readonly property bool alive: lifeImage.status === Image.Ready
        property real owl: alive ? root.owl * root.owlStrength * root.demo : 0
        property real blink: alive ? root.blink : 0
        property real creatureRipple: alive ? root.creatureRipple : 1
        property var petals: petalImage
        property var sway: swayImage
        property var depth: depthImage
        // not scaled by the demo strength, only by its third word
        property real parallax: depthImage.status === Image.Ready ? root.parallax * root.demoMotion : 0
        property real dolly: depthImage.status === Image.Ready ? root.dolly * root.demoMotion : 0
        property real swayStrength: swayImage.status === Image.Ready ? root.swayStrength * root.demo * root.demoMotion : 0
        property real petalStrength: petalImage.status === Image.Ready ? Math.min(1, root.petalStrength * root.demo) : 0
        visible: artImage.status === Image.Ready
        property real breathPhase: root.breathPhase
        property real haloLag: root.haloLag
        property real rippleLarge: root.rippleLarge
        property real strength: root.strength * root.demo
        property real wave: root.wave
        property real waveStrength: root.waveStrength * root.demo
        property real rippleStrength: root.rippleStrength * root.demo
        property real t: root.t
        property real mistStrength: root.mistStrength * root.demo
        property real moteStrength: root.moteStrength * root.demo
        fragmentShader: Qt.resolvedUrl("light.frag.qsb")
      }
    }
  }
}
