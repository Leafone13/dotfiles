.pragma library

// The cache file is written by a script outside this repo. Everything read
// from it is bounded and typed here before the panel shows it.

var MAX_ITEMS = 20
var MAX_HIDDEN = 50
var MAX_REMINDERS = 60  // oldest first, so a short list would drop today's
var MAX_OPS = 200
var MAX_TEXT = 200
var STALE_SECONDS = 20 * 60

function str(value) { return typeof value === "string" ? value.slice(0, MAX_TEXT) : "" }
function num(value) { value = Number(value); return isFinite(value) ? Math.floor(value) : 0 }
function obj(value) { return value && typeof value === "object" ? value : {} }
function day(value) { return typeof value === "string" && /^\d{4}-\d\d-\d\d$/.test(value) ? value : "" }
function list(value, each, max) {
  return Array.isArray(value) ? value.slice(0, max || MAX_ITEMS).map(function(item) { return each(obj(item)) }) : []
}

// The only links the panel opens: the review host, and ticket pages.
function isAdoUrl(url) {
  return typeof url === "string" && url.length <= 500 && /^https:\/\/dev\.azure\.com\/[\x21-\x7e]*$/.test(url)
}

// A ticket page on whatever host the collector names (a self-hosted tracker, so
// the host is not fixed here and plain http is accepted): only this exact shape,
// only for the tickets section, and only while that section's data is current.
function isTicketUrl(url) {
  return typeof url === "string" && url.length <= 200
    && /^https?:\/\/[a-z0-9.-]+(:\d{1,5})?\/[a-z0-9-]+\/browse\/[A-Z][A-Z0-9]*-\d+\/$/.test(url)
}

// A ticket's id, passed as an argument to the collector.
function isTicketId(id) { return typeof id === "string" && /^[A-Z][A-Z0-9]{0,9}-\d{1,9}$/.test(id) }

// A reminder's file stem, passed as an argument to the ask command.
function isStem(stem) { return typeof stem === "string" && /^[a-z0-9-]{1,100}$/.test(stem) }

function parse(text) {
  var data
  try { data = JSON.parse(text) } catch (e) { return null }
  if (!data || typeof data !== "object" || Array.isArray(data)) return null
  var reminders = obj(data.reminders), ado = obj(data.ado), calendar = obj(data.calendar), kit = obj(data.kit)
  var plane = obj(data.plane)
  function dated(item) {
    return { title: str(item.title), due: str(item.due), description: str(item.description),
             stem: isStem(item.stem) ? item.stem : "" }
  }
  // A list kept from an earlier run (the source was skipped or failed) is shown, but its links are not opened.
  var current = plane.skipped !== true && str(plane.error) === ""
  // The collector names the tickets whose date is near or past and that wait for me; late = already on the day itself.
  // fresh = created by others and not marked as seen yet.
  var soon = Array.isArray(plane.soon) ? plane.soon : [], today = day(plane.today)
  var fresh = Array.isArray(plane.new) ? plane.new : []
  function ticket(item, ops) {
    var due = day(item.due), near = soon.indexOf(item.id) >= 0
    return { id: str(item.id), title: str(item.title), state: str(item.state), priority: str(item.priority),
             url: current && isTicketUrl(item.url) ? item.url : "", started: item.started === true,
             due: due, mine: item.mine === true, soon: near, late: near && due !== "" && due <= today,
             unassigned: ops && item.mine !== true, close: near && due !== "" && due <= dayAfter(today),
             fresh: isTicketId(item.id) && fresh.indexOf(item.id) >= 0 }
  }
  var tickets = list(plane.items, ticket), ops = list(plane.ops, function(item) { return ticket(item, true) }, MAX_OPS)
  return {
    generated: num(data.generated),
    reminders: {
      error: str(reminders.error),
      items: list(reminders.items, dated, MAX_REMINDERS),
      timers: list(reminders.timers, dated),
      later: num(reminders.later),
      undated: num(reminders.undated),
      total: Math.max(num(reminders.total), list(reminders.items, dated, MAX_REMINDERS).length)
    },
    ado: {
      enabled: ado.enabled !== false,
      error: str(ado.error),
      items: list(ado.items, function(item) {
        return { approval: item.kind === "approval", title: str(item.title), where: str(item.where),
                 url: isAdoUrl(item.url) ? item.url : "" }
      })
    },
    plane: { error: str(plane.error), skipped: plane.skipped === true, today: today, items: tickets,
             // new ones and mine always, the ones nobody has only when their date is near
             ops: ops.filter(function(t) { return t.fresh || t.mine || t.soon }),
             more: Math.max(0, num(plane.total) - tickets.length), hidden: Math.max(0, num(plane.hidden)),
             hiddenItems: list(plane.hidden_items, ticket, MAX_HIDDEN) },
    calendar: {
      error: str(calendar.error),
      next: calendar.next && typeof calendar.next === "object"
        ? { start: str(calendar.next.start), end: str(calendar.next.end), title: str(calendar.next.title) } : null,
      off: list(calendar.off, function(item) { return { from: day(item.from), to: day(item.to) } })
        .filter(function(range) { return range.from && range.to })
    },
    kit: { error: str(kit.error), stale: kit.stale === true, recovery: num(kit.recovery), personal: num(kit.personal),
      made: { recovery: day(obj(kit.made).recovery), personal: day(obj(kit.made).personal) },
      last: { recovery: kitRun(obj(kit.last).recovery), personal: kitRun(obj(kit.last).personal) },
      staleKits: Array.isArray(kit.staleKits) ? kit.staleKits.filter(function(k) { return k === "recovery" || k === "personal" }) : [] }
  }
}

// The last remake of one kit as the collector read it, null when there is none or it isn't one:
// ok, the step that failed (it picks a string, so only the known words), copied to how many of how many places.
function kitRun(item) {
  if (!item || typeof item !== "object") return null
  var copied = num(item.copied), of = num(item.of)
  if (of < 1 || of > 9 || copied < 0 || copied > of) return null
  return { ok: item.ok === true, step: ["make", "verify", "push"].indexOf(item.step) >= 0 ? item.step : "", copied: copied, of: of }
}

// That run as the row's second line; t(key) is the caller's translation.
function kitRunText(run, t) {
  if (!run) return ""
  if (!run.ok && run.step !== "push") return t("kit.run.early")
  return t(run.ok ? "kit.run" : "kit.run.failed").arg(run.copied).arg(run.of)
}

// The panel's groups, by what to do now: overdue to tomorrow, new and not seen, the rest with a near date, my part
// done and others are to answer (mine in progress on the Ops board), everything else.
function groups(model) {
  var out = { now: [], fresh: [], soon: [], waiting: [], rest: [] }
  function put(tickets, ops) {
    tickets.forEach(function(t) {  // by date already, the collector sorts them
      out[t.close ? "now" : t.fresh ? "fresh" : t.soon ? "soon" : ops && t.mine && t.started ? "waiting" : "rest"].push(t)
    })
  }
  if (model) { put(model.plane.ops, true); put(model.plane.items, false) }
  return out
}

// A ticket's title without its own due date, which stands beside it: "Logo ready before 5 January for Example" keeps
// room for the name at the end. Any other date stays.
var MONTHS = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
function shortTitle(title, due) {
  if (!day(due)) return title
  var month = MONTHS[Number(due.slice(5, 7)) - 1]
  if (!month) return title
  var date = new RegExp("\\s*\\b(?:(?:before|by|on|for|from)\\s+)?0?" + Number(due.slice(8)) + "\\s+" + month.slice(0, 3)
    + "(?:" + month.slice(3) + ")?\\b(?:\\s+" + due.slice(0, 4) + "\\b)?", "gi")
  return title.replace(date, "").replace(/^[\s-]+|[\s-]+$/g, "") || title
}

function soonTickets(model) {
  return model ? model.plane.ops.concat(model.plane.items).filter(function(t) { return t.soon }) : []
}

// What he had in front of him when the panel was last open: {day, ids}, written by the panel itself.
function parseLooked(text) {
  var data
  try { data = obj(JSON.parse(text)) } catch (e) { data = {} }
  return { day: day(data.day), ids: Array.isArray(data.ids) ? data.ids.filter(isTicketId).slice(0, MAX_OPS) : [] }
}
function lookNow(model) {
  var ids = model ? soonTickets(model).filter(function(t) { return t.late }).concat(model.plane.ops.filter(function(t) { return t.fresh }))
    .map(function(t) { return t.id }) : []
  return { day: model ? model.plane.today : "", ids: ids }
}

// The bar's mark. icon: "ok", "late" (due today or past) or "unknown" (no fresh data, a section failed). loud: something is
// late that he has not looked at today, so it turns red again each morning until it is dealt with. lamps: new tickets, lit: those
// that came after the last look. A number of near dates is left out on purpose: always there, it taught the eye to skip the spot.
function mark(model, looked, isStale) {
  if (isStale || !model) return { icon: "unknown", loud: false, lamps: 0, lit: 0, late: 0, soon: 0, failed: false }
  function unseen(t) { return looked.ids.indexOf(t.id) < 0 }
  var near = soonTickets(model), late = near.filter(function(t) { return t.late })
  var fresh = model.plane.ops.filter(function(t) { return t.fresh })
  var loud = late.length > 0 && (looked.day !== model.plane.today || late.some(unseen))
  var failed = [model.reminders, model.ado, model.plane, model.calendar, model.kit].some(function(s) { return s.error !== "" })
  return { icon: loud ? "late" : failed ? "unknown" : late.length > 0 ? "late" : "ok", loud: loud, failed: failed,
           lamps: fresh.length, lit: fresh.filter(unseen).length, late: late.length, soon: near.length - late.length }
}

function stale(model, nowSeconds) { return !model || nowSeconds - model.generated > STALE_SECONDS }

// One day-off range as text: "Wed 18 – Thu 19 Nov", "Mon 30 Nov – Mon 7 Dec"; format(date, pattern) is the caller's locale.
function offText(range, format) {
  var a = localDate(range.from + "T00:00"), b = localDate(range.to + "T00:00")
  if (range.from === range.to) return format(a, "ddd d MMM")
  return format(a, a.getMonth() === b.getMonth() ? "ddd d" : "ddd d MMM") + " – " + format(b, "ddd d MMM")
}

// "2026-01-31" -> "2026-02-01", "" for anything that is not a day.
function dayAfter(value) {
  var d = localDate(day(value) + "T00:00")
  return d ? isoDay(new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1)) : ""
}
function isoDay(d) { return d.getFullYear() + "-" + String(d.getMonth() + 101).slice(1) + "-" + String(d.getDate() + 100).slice(1) }

// "2026-11-13T14:00" as local time, built by parts: Date's own parsing of a
// zoneless string differs between engines. null when it isn't one.
function localDate(iso) {
  var m = /^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)/.exec(String(iso))
  return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5])) : null
}
