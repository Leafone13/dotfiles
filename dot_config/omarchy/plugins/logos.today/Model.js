.pragma library

// The cache file is written by a script outside this repo. Everything read
// from it is bounded and typed here before the panel shows it.

var MAX_ITEMS = 20
var MAX_HIDDEN = 50
var MAX_OPS = 50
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
  var soon = Array.isArray(plane.soon) ? plane.soon : [], today = day(plane.today)
  function ticket(item) {
    var due = day(item.due), near = soon.indexOf(item.id) >= 0
    return { id: str(item.id), title: str(item.title), state: str(item.state), priority: str(item.priority),
             url: current && isTicketUrl(item.url) ? item.url : "", started: item.started === true,
             due: due, mine: item.mine === true, soon: near, late: near && due !== "" && due <= today }
  }
  var tickets = list(plane.items, ticket)
  return {
    generated: num(data.generated),
    reminders: {
      error: str(reminders.error),
      items: list(reminders.items, dated),
      timers: list(reminders.timers, dated),
      later: num(reminders.later),
      undated: num(reminders.undated)
    },
    ado: {
      enabled: ado.enabled !== false,
      error: str(ado.error),
      items: list(ado.items, function(item) {
        return { approval: item.kind === "approval", title: str(item.title), where: str(item.where),
                 url: isAdoUrl(item.url) ? item.url : "" }
      })
    },
    plane: { error: str(plane.error), skipped: plane.skipped === true, items: tickets,
             // mine always, the ones nobody has only when their date is near
             ops: list(plane.ops, ticket, MAX_OPS).filter(function(t) { return t.mine || t.soon }),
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

function soonTickets(model) {
  return model ? model.plane.ops.concat(model.plane.items).filter(function(t) { return t.soon }) : []
}

// What the badge counts: tickets whose date is near or past, and one per section that failed, so a broken
// source never reads as all clear. Everything else waits in the panel: counted too, it kept the badge at
// about 40 and a new date changed nothing. A skipped section is not a failure.
function attention(model) {
  if (!model) return 0
  var failed = [model.reminders, model.ado, model.plane, model.calendar, model.kit].filter(function (s) { return s.error }).length
  return soonTickets(model).length + failed
}

// The badge turns red when one of them is due today or overdue.
function late(model) { return soonTickets(model).some(function(t) { return t.late }) }

function stale(model, nowSeconds) { return !model || nowSeconds - model.generated > STALE_SECONDS }

// One day-off range as text: "Wed 18 – Thu 19 Nov", "Mon 30 Nov – Mon 7 Dec"; format(date, pattern) is the caller's locale.
function offText(range, format) {
  var a = localDate(range.from + "T00:00"), b = localDate(range.to + "T00:00")
  if (range.from === range.to) return format(a, "ddd d MMM")
  return format(a, a.getMonth() === b.getMonth() ? "ddd d" : "ddd d MMM") + " – " + format(b, "ddd d MMM")
}

// "2026-11-13T14:00" as local time, built by parts: Date's own parsing of a
// zoneless string differs between engines. null when it isn't one.
function localDate(iso) {
  var m = /^(\d{4})-(\d\d)-(\d\d)T(\d\d):(\d\d)/.exec(String(iso))
  return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), Number(m[4]), Number(m[5])) : null
}
