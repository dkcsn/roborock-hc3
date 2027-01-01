
-- A model of the HC3 web page (firmware 5.222), checked against the real page:
-- an element only receives updates while it is showing, and a row frame never changes after the page is opened.
-- After every drawing, a page that has been open all the time must look the same as one opened now, without empty rows in the middle.
local page = { els = {}, rows = {}, checks = 0, bad = {}, gap = 0 }
local function leaves(x, out) if x.components then for _, c in ipairs(x.components) do leaves(c, out) end elseif x.type ~= "space" then out[#out + 1] = x end return out end
function page.load(qa)
  local layout = qa:getView()
  for _, item in ipairs((layout["$jason"] or layout).body.sections.items) do
    local row = {}
    for _, c in ipairs(leaves(item, {})) do
      local on = c.visible ~= false
      local el = { name = c.name, live = on, seen = { text = c.text }, real = { text = c.text, visible = on }, h = (c.type == "button" or c.type == "switch") and 35 or 14 }
      row[#row + 1], page.els[c.name] = el, el
    end
    page.rows[#page.rows + 1] = row
  end
end
function page.update(name, prop, v)
  local el = page.els[name]
  if not el then page.bad[#page.bad + 1] = "update of something that is not an element: " .. name return end
  el.real[prop] = v
  if prop == "visible" then el.live = v elseif el.live then el.seen[prop] = v end
end
function page.check(qa)
  page.checks = page.checks + 1
  local where = " on " .. tostring(qa.page) .. "/" .. tostring(qa.tab)
  for name, el in pairs(page.els) do
    if el.real.visible then for prop, v in pairs(el.real) do if prop ~= "visible" and json.encode({ v }) ~= json.encode({ el.seen[prop] }) then page.bad[#page.bad + 1] = name .. " old " .. prop .. where end end end
  end
  local gap, hidden = 0, 0 -- empty space between two visible rows; the message lines at the bottom do not count
  for _, row in ipairs(page.rows) do
    local on, h = false, 0
    for _, el in ipairs(row) do on = on or el.live h = math.max(h, el.h) end
    if row[1].name == "msg" then break end
    if on then gap, hidden = math.max(gap, hidden), 0 else hidden = hidden + h end
  end
  if gap > page.gap then page.gap, page.gapAt = gap, where end
end
function page.result(t, most)
  t:expect(page.checks > 20 and #page.bad == 0, "HC3 page always up to date (" .. page.checks .. " drawings)" .. (page.bad[1] and ": " .. page.bad[1] .. " and " .. #page.bad - 1 .. " more" or ""))
  t:expect(page.gap <= most, "largest empty space is " .. page.gap .. " px" .. (page.gapAt or "") .. ", at most " .. most)
end
do
  local update, render = QuickApp.updateView, QuickApp.render
  function QuickApp:updateView(name, prop, v, ...) if not next(page.els) then page.load(self) end page.update(name, prop, v) return update(self, name, prop, v, ...) end
  function QuickApp:render() render(self) page.check(self) end
end
