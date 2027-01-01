
-- A model of the HC3 web page (firmware 5.222): an update only reaches an element while the element is showing.
-- After every drawing, a page that has been open all the time must look the same as one opened now.
local page = { rows = {}, els = {}, checks = 0, bad = {} }
local function leaves(x, out) if x.components then for _, c in ipairs(x.components) do leaves(c, out) end elseif x.name then out[#out + 1] = x end return out end
function page.load(qa)
  local layout = qa:getView()
  for _, item in ipairs((layout["$jason"] or layout).body.sections.items) do
    local row = { on = false, els = {} }
    for i, c in ipairs(leaves(item, {})) do
      if i == 1 then page.rows["row_" .. c.name] = row end
      local on = c.visible ~= false
      row.on = row.on or on
      local el = { name = c.name, row = row, start = on, live = on, seen = { text = c.text }, real = { text = c.text, visible = on } }
      row.els[#row.els + 1], page.els[c.name] = el, el
    end
    row.real = row.on
  end
end
function page.update(name, prop, v)
  local row, el = page.rows[name], page.els[name]
  if row then
    row.real = v
    if v and not row.on then for _, e in ipairs(row.els) do e.live = e.start end elseif not v then for _, e in ipairs(row.els) do e.live = false end end
    row.on = v
  elseif el then
    el.real[prop] = v
    if not el.row.on then return end
    if prop == "visible" then el.live = v if v then el.start = true end
    elseif el.live then el.seen[prop] = v end
  end
end
function page.check(qa)
  page.checks = page.checks + 1
  for name, el in pairs(page.els) do
    local should = el.row.real and el.real.visible
    local wrong = el.live ~= should and "shown: " .. tostring(el.live) or nil
    if should and not wrong then for prop, v in pairs(el.real) do if prop ~= "visible" and json.encode({ v }) ~= json.encode({ el.seen[prop] }) then wrong = "old " .. prop end end end
    if wrong then page.bad[#page.bad + 1] = name .. " " .. wrong .. " on " .. tostring(qa.page) .. "/" .. tostring(qa.tab) end
  end
end
function page.result(t) t:expect(page.checks > 20 and #page.bad == 0, "HC3 page always up to date (" .. page.checks .. " drawings)" .. (page.bad[1] and ": " .. page.bad[1] .. " and " .. #page.bad - 1 .. " more" or "")) end
do
  local update, render = QuickApp.updateView, QuickApp.render
  function QuickApp:updateView(name, prop, v, ...) if not next(page.els) then page.load(self) end page.update(name, prop, v) return update(self, name, prop, v, ...) end
  function QuickApp:render() render(self) page.check(self) end
end
