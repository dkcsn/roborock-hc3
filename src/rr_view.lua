-- rr_view.lua — sends the page to HC3 in an order that works. Three facts about the HC3 web page (firmware 5.222):
-- 1. It only listens to elements it is showing. An update to a hidden element is lost, so an element is shown first and filled afterwards.
-- 2. Row frames never change after the page is opened. Frames are therefore always visible (see build.sh); only elements are hidden.
-- 3. A hidden element still takes space: 35 px for a button or switch, 14 px for a label or list. So all pages share the same few rows, filled from the top.
local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  return json.encode(a) == json.encode(b)
end
function QuickApp:send(el, prop, v, force)
  self.view = self.view or {}
  local k = el .. "." .. prop
  if not force and self.view[k] ~= nil and same(self.view[k], v) then return end
  self.view[k] = v
  self:updateView(el, prop, v)
end
-- Collects one value for the page being drawn; showPage sends it
function QuickApp:put(id, prop, v) self.draft = self.draft or {} self.draft[#self.draft + 1] = { id, prop, v } end
-- The chosen tab, level and so on. HC3 draws a switch filled when it is on and white when it is off, at the same size
function QuickApp:mark(id, on) self:put(id, "value", tostring(on == true)) end
function QuickApp:remark(...) for _, el in ipairs({ ... }) do if self.view then self.view[el .. ".value"] = nil end end end -- a client may have flipped it when it was pressed

-- elements: all elements that can be hidden, from the top. active: element -> the control it is now
function QuickApp:showPage(elements, active)
  local draft, before, fresh = self.draft or {}, self.shown or {}, {}
  self.view, self.draft, self.shown = self.view or {}, nil, active
  for _, el in ipairs(elements) do if not active[el] then self:send(el, "visible", false) end end
  for _, el in ipairs(elements) do
    if active[el] then
      fresh[el] = self.view[el .. ".visible"] ~= true or before[el] ~= active[el]
      self:send(el, "visible", true)
    end
  end
  for _, d in ipairs(draft) do
    local el = self:slot(d[1])
    if el == "hero" or active[el] == d[1] then self:send(el, d[2], d[3], fresh[el]) end
  end
end
function QuickApp:message(text)
  local was = (self.view or {})["msg.visible"]
  self:send("msg", "visible", text ~= "")
  if text ~= "" then self:send("msg", "text", text, was ~= true) else self.view["msg.text"] = "" end
end
