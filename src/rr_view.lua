-- rr_view.lua — sends the page to HC3 in an order that works.
-- The HC3 web page only listens to elements it is showing: an update to a hidden element is lost, and the old text appears when the element is shown again.
-- So rows are opened first, then the elements in them, and the contents last. Hidden elements are never updated.
-- Each row has a frame, "row_<first element>" (named by build.sh), which is hidden too, because an empty frame takes up space.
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
-- The chosen tab or level. HC3 draws a switch filled when it is on and white when it is off, at the same size
function QuickApp:mark(id, on) self:put(id, "value", tostring(on == true)) end
function QuickApp:remark(...) for _, el in ipairs({ ... }) do if self.view then self.view[el .. ".value"] = nil end end end -- a client may have flipped it when it was pressed

-- rows: lists of elements that share a row. active: element -> the control it is now
function QuickApp:showPage(rows, active)
  local draft, before, fresh, open = self.draft or {}, self.shown or {}, {}, {}
  self.view, self.draft, self.shown = self.view or {}, nil, active
  for _, row in ipairs(rows) do
    for _, el in ipairs(row) do if active[el] then open[row] = true end end
    if not open[row] then
      for _, el in ipairs(row) do self:send(el, "visible", false) end
      self:send("row_" .. row[1], "visible", false)
    end
  end
  for _, row in ipairs(rows) do
    if open[row] then
      local opened = self.view["row_" .. row[1] .. ".visible"] ~= true
      self:send("row_" .. row[1], "visible", true)
      for _, el in ipairs(row) do
        local on = active[el] ~= nil
        fresh[el] = on and (opened or self.view[el .. ".visible"] ~= true or before[el] ~= active[el])
        self:send(el, "visible", on, opened)
      end
    end
  end
  for _, d in ipairs(draft) do
    local el = self:slot(d[1])
    if el == "hero" or active[el] == d[1] then self:send(el, d[2], d[3], fresh[el]) end
  end
end
function QuickApp:message(text)
  if text == "" then
    self:send("msg", "visible", false)
    self:send("row_msg", "visible", false)
    self.view["msg.text"] = ""
  else
    local opened = (self.view or {})["row_msg.visible"] ~= true
    self:send("row_msg", "visible", true)
    self:send("msg", "visible", true, opened)
    self:send("msg", "text", text, opened)
  end
end
