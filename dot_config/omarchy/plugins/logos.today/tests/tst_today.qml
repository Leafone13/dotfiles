import QtQuick
import QtTest
import "../Model.js" as Model
import ".."

// Run with tests/run.sh. Proves that markup-shaped values from the cache file
// stay plain text, that only the review host's links and ticket-page links
// survive (each in its own section), and that sizes are bounded.
TestCase {
  id: test
  name: "today"

  property var model: null
  Component { id: plain; PlainText {} }
  Component { id: rich; Text {} }

  function readFixture() {
    var request = new XMLHttpRequest()
    request.open("GET", Qt.resolvedUrl("fixture.json"), false)
    request.send()
    return request.responseText
  }

  function initTestCase() {
    model = Model.parse(readFixture())
    verify(model !== null)
  }

  function dynamicStrings() {
    var out = []
    function take(item) { for (var key in item) if (typeof item[key] === "string") out.push(item[key]) }
    model.reminders.items.forEach(take)
    model.reminders.timers.forEach(take)
    model.ado.items.forEach(take)
    model.plane.items.forEach(take)
    model.plane.ops.forEach(take)
    model.plane.hiddenItems.forEach(take)
    take(model.calendar.next)
    out.push(model.ado.error)
    return out
  }

  function test_markup_stays_plain() {
    var strings = dynamicStrings()
    verify(strings.some(function(s) { return s.indexOf("<img") >= 0 }))
    verify(model.plane.items[0].title.indexOf("<img") >= 0 && model.plane.items[0].state.indexOf("<b>") === 0)
    strings.forEach(function(s) {
      var item = plain.createObject(test, { text: s })
      compare(item.textFormat, Text.PlainText)
      compare(item.text, s)
      item.destroy()
    })
  }

  // The same string in a default Text is interpreted (the tags vanish from the
  // layout), in PlainText it is laid out as written.
  function test_plain_differs_from_default_text() {
    var s = model.reminders.items[0].description
    verify(s.indexOf("<b>") === 0)
    var a = plain.createObject(test, { text: s }), b = rich.createObject(test, { text: s })
    verify(a.implicitWidth > b.implicitWidth)
    a.destroy(); b.destroy()
  }

  function test_only_ado_links() {
    var urls = model.ado.items.map(function(i) { return i.url })
    compare(urls, ["https://dev.azure.com/example-org/example-project/_git/example-repo/pullrequest/1", "", "", "", ""])
    verify(!Model.isAdoUrl("http://dev.azure.com/x"))
    verify(!Model.isAdoUrl("https://dev.azure.com"))
    verify(!Model.isAdoUrl("https://dev.azure.com/a b"))
    verify(!Model.isAdoUrl("https://dev.azure.com/" + "x".repeat(600)))
    verify(!Model.isAdoUrl(null))
  }

  function test_only_ticket_links() {
    compare(model.plane.items.map(function(i) { return i.url }),
            ["http://tracker.example.invalid:8090/example-space/browse/EX-1/", "", "", "", ""])
    compare(model.plane.more, 4)
    compare(model.plane.hidden, 3)
    compare(model.plane.hiddenItems.map(function(i) { return [i.id, i.started, i.url !== ""] }),
            [["EX-7", true, true], ["EX-8", false, false]])  // only a real true counts, and only a ticket link opens
    verify(Model.isTicketUrl("https://tracker.example.invalid/example-space/browse/EX-12/"))
    verify(!Model.isTicketUrl("file:///example-space/browse/EX-1/"))
    verify(!Model.isTicketUrl("http://tracker.example.invalid/example-space/browse/EX-1/\n"))
    verify(!Model.isTicketUrl("http://tracker.example.invalid/example-space/browse/EX-1/?x=1"))
    verify(!Model.isTicketUrl("http:///example-space/browse/EX-1/"))
    verify(!Model.isTicketUrl(null))
  }

  // A list kept from an earlier run: shown and counted, never opened; skipped is not a failure.
  function test_stale_tickets() {
    var data = JSON.parse(readFixture())
    data.plane.skipped = true
    var skipped = Model.parse(JSON.stringify(data))
    compare(skipped.plane.items.map(function(i) { return i.url }), ["", "", "", "", ""])
    compare(skipped.plane.items[0].title, model.plane.items[0].title)
    compare(Model.mark(skipped, none, false), Model.mark(model, none, false))
    data.plane.skipped = false
    data.plane.error = "<img src=https://example.invalid/p>"
    var failed = Model.parse(JSON.stringify(data))
    compare(failed.plane.items[0].url, "")
    verify(Model.mark(failed, none, false).failed)
    var item = plain.createObject(test, { text: failed.plane.error })
    compare(item.text, failed.plane.error)
    item.destroy()
  }

  readonly property var none: Model.parseLooked("")

  // The bar: which calendar, red or not, how many lamps and how many lit.
  function test_mark() {
    var data = JSON.parse(readFixture())
    function mark(looked, isStale) { var m = Model.mark(Model.parse(JSON.stringify(data)), looked, isStale === true); return [m.icon, m.loud, m.lamps, m.lit] }
    compare(mark(none), ["late", true, 2, 2])  // late and not looked at wins over the fixture's failed section
    var looked = Model.lookNow(model)
    compare(looked, { day: "2026-01-05", ids: ["OPS-1", "OPS-2", "OPS-6"] })
    compare(Model.parseLooked(JSON.stringify(looked)), looked)
    compare(mark(looked), ["unknown", false, 2, 0])  // looked at: the failed section shows, the lamps are out
    data.ado.error = ""
    compare(mark(looked), ["late", false, 2, 0])  // still late, no longer red
    compare(mark({ day: "2026-01-04", ids: looked.ids }), ["late", true, 2, 0])  // red again the next day; the lamps stay out
    compare(mark({ day: "2026-01-05", ids: ["OPS-1", "OPS-2"] }), ["late", false, 2, 1])  // one more new ticket came
    compare(mark({ day: "2026-01-05", ids: ["OPS-2", "OPS-6"] }), ["late", true, 2, 0])  // one more became late
    compare(mark(looked, true), ["unknown", false, 0, 0])
    data.plane.soon = ["OPS-2"]; data.plane.new = []
    compare(mark(none), ["ok", false, 0, 0])  // a near date alone is no signal; OPS-1 is due today, but the collector did not name it
    compare(Model.mark(null, none, false).icon, "unknown")
    compare(Model.lookNow(null), { day: "", ids: [] })
    compare(Model.parseLooked('{"day":"<b>","ids":["OPS-1","x; rm",7]}'), { day: "", ids: ["OPS-1"] })
    compare([Model.mark(model, none, false).late, Model.mark(model, none, false).soon], [1, 3])
  }

  function test_ops() {
    compare(model.plane.ops.filter(function(t) { return t.fresh }).map(function(t) { return t.id }), ["OPS-2", "OPS-6"])  // a bad id is never new
    verify(Model.isTicketId("OPS-82") && !Model.isTicketId("OPS-82\n") && !Model.isTicketId("ops-1") && !Model.isTicketId("OPS-1 x") && !Model.isTicketId(7))
    compare(model.plane.ops.map(function(t) { return [t.id, t.due, t.mine, t.soon, t.late, t.url !== ""] }), [
      ["OPS-1", "2026-01-05", true, true, true, true],  // due today is late already
      ["OPS-2", "2026-01-06", false, true, false, false],
      ["OPS-3", "", true, true, false, false],
      ["OPS-5", "", true, false, false, false],
      ["OPS-6", "", false, false, false, false]])  // OPS-4: nobody has it and its date is far off
  }

  // Every ticket is in exactly one group.
  function test_groups() {
    function ids(tickets) { return tickets.map(function(t) { return t.id }) }
    var g = Model.groups(model)
    compare(ids(g.now), ["OPS-1", "OPS-2"])  // due today and tomorrow; OPS-2 is new too, the date wins
    compare(ids(g.fresh), ["OPS-6"])
    compare(ids(g.soon), ["OPS-3", "EX-1"])
    compare(ids(g.waiting), [])
    compare(ids(g.rest), ["OPS-5", "EX-2", "EX-3", "EX-4", "EX-5"])
    var data = JSON.parse(readFixture())
    data.plane.ops[4].started = true; data.plane.items[1].started = true; data.plane.items[1].mine = true
    data.plane.soon = ["OPS-1"]; data.plane.ops[0].due = "2026-01-07"
    g = Model.groups(Model.parse(JSON.stringify(data)))
    compare(ids(g.waiting), ["OPS-5"])  // in progress on another board means I work on it
    compare(ids(g.now), []); compare(ids(g.soon), ["OPS-1"])  // the day after tomorrow
    compare(Model.groups(null).now, [])
    verify(model.plane.ops[1].unassigned && !model.plane.ops[0].unassigned && !model.plane.items[0].unassigned)
  }

  function test_day_after() {
    compare([Model.dayAfter("2026-12-31"), Model.dayAfter("2026-02-28"), Model.dayAfter(""), Model.dayAfter("<b>")], ["2027-01-01", "2026-03-01", "", ""])
  }

  function test_short_title() {
    function t(title, due) { return Model.shortTitle(title, due) }
    compare(t("Logo ready before 5 January for Example", "2026-01-05"), "Logo ready for Example")
    compare(t("Logo ready before 4 February 2027 for 4 Feb - Example", "2027-02-04"), "Logo ready - Example")
    compare(t("Install on 22 December - go live 27 December", "2026-12-22"), "Install - go live 27 December")
    compare(t("22 December - Example", "2026-12-22"), "Example")
    compare(t("Room 122 December party", "2026-12-22"), "Room 122 December party")
    compare(t("12 May 2026", "2026-05-12"), "12 May 2026")  // nothing else in it: kept
    compare(t("Example 5 January", ""), "Example 5 January")
    compare(t("Example 5 January", "2026-99-05"), "Example 5 January")
  }

  function test_kit_strings() {  // the panel builds these keys as "kit." + "recovery" / "personal"
    var request = new XMLHttpRequest()
    request.open("GET", Qt.resolvedUrl("../i18n/en.json"), false)
    request.send()
    var strings = JSON.parse(request.responseText)
    verify(strings["kit.recovery"].indexOf("%1") >= 0 && strings["kit.personal"].indexOf("%1") >= 0 && !!strings["kit.remake"])
    function t(key) { verify(!!strings[key]); return strings[key] }
    compare(Model.kitRunText(model.kit.last.recovery, t), "Last run: copied to 2 of 3")
    compare(Model.kitRunText({ ok: false, step: "push", copied: 0, of: 3 }, t), "Last run failed (copied to 0 of 3)")
    compare(Model.kitRunText({ ok: false, step: "verify", copied: 0, of: 3 }, t), strings["kit.run.early"])
    compare(Model.kitRunText(null, t), "")
  }

  function test_kit_made_and_last_run() {
    compare(model.kit.made, { recovery: "2026-01-02", personal: "" })  // not a day = no date
    compare(model.kit.last, { recovery: { ok: true, step: "", copied: 2, of: 3 }, personal: null })  // unknown step dropped
    compare(Model.kitRun({ ok: "yes", step: "make", copied: 0, of: 3 }), { ok: false, step: "make", copied: 0, of: 3 })
    verify(Model.kitRun({ ok: true, copied: 4, of: 3 }) === null && Model.kitRun({ ok: true, copied: 1 }) === null && Model.kitRun([]) === null)
    var old = JSON.parse(readFixture())  // a cache file from before these fields
    delete old.kit.made; delete old.kit.last
    old = Model.parse(JSON.stringify(old)).kit
    compare(old.made, { recovery: "", personal: "" })
    compare(old.last, { recovery: null, personal: null })
  }

  function test_stems() {
    compare(model.reminders.items.map(function(i) { return i.stem }), ["", "remind-water-plants", ""])
    compare(model.reminders.timers[0].stem, "")
    verify(!Model.isStem("../x") && !Model.isStem("a b") && !Model.isStem("A") && !Model.isStem("a\n") && !Model.isStem("") && !Model.isStem(null))
    verify(!Model.isStem("a".repeat(101)))
  }

  function test_counts() {
    verify(model.ado.items[3].approval)
    verify(!Model.stale(model, model.generated + 60))
    verify(Model.stale(model, model.generated + 21 * 60))
    verify(Model.stale(null, 0))
  }

  function test_bounds_and_garbage() {
    var many = []
    for (var i = 0; i < 80; i++) many.push({ title: "x".repeat(999), due: 7, description: null })
    var big = Model.parse(JSON.stringify({ generated: "soon", reminders: { items: many, later: "<b>" }, ado: { items: "nope" }, calendar: { next: "now" }, kit: [] }))
    compare(big.reminders.items.length, Model.MAX_REMINDERS)
    compare(big.reminders.items[0].title.length, Model.MAX_TEXT)
    compare(big.reminders.items[0].due, "")
    compare(big.reminders.later, 0)
    compare(big.reminders.total, Model.MAX_REMINDERS)  // a cache file from before the total
    compare(Model.parse('{"reminders":{"items":[],"total":31}}').reminders.total, 31)
    compare(big.generated, 0)
    compare(big.ado.items, [])
    compare(big.plane, { error: "", skipped: false, today: "", items: [], ops: [], more: 0, hidden: 0, hiddenItems: [] })  // a cache file from before the tickets section
    compare(big.calendar.next, null)
    compare(big.kit.stale, false)
    compare(big.kit.staleKits, [])
    compare(big.kit.last.recovery, null)
    compare(model.kit.staleKits, ["recovery"])  // unknown names from the cache file are dropped
    compare(Model.parse("<html>"), null)
    compare(Model.parse("[1]"), null)
    compare(Model.parse(""), null)
    compare(Model.parse('{"reminders":{"items":[null,"x",3]}}').reminders.items.length, 3)
  }

  function test_days_off() {
    compare(model.calendar.off.length, 3)  // the "<b>" range is dropped
    function f(date, pattern) { return Qt.formatDate(date, pattern) }
    var texts = model.calendar.off.map(function(range) { return Model.offText(range, f) })
    compare(texts[0], Qt.formatDate(new Date(2026, 0, 7), "ddd d") + " – " + Qt.formatDate(new Date(2026, 0, 8), "ddd d MMM"))
    verify(texts[1].indexOf("MMM") < 0 && texts[1].split(" – ").length === 2)  // across months: both sides name the month
    compare(texts[2], Qt.formatDate(new Date(2026, 1, 10), "ddd d MMM"))
  }

  function test_local_date() {
    var d = Model.localDate("2026-01-02T14:05")
    compare([d.getFullYear(), d.getMonth(), d.getDate(), d.getHours(), d.getMinutes()], [2026, 0, 2, 14, 5])
    compare(Model.localDate("tomorrow"), null)
  }
}
