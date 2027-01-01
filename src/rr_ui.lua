-- rr_ui.lua — draws the pages and handles buttons. Only changed values are sent to HC3.
RR = RR or {}
local PAGES = {
  welcome = { "language", "email", "region", "btnSend", "btnDemo" },
  code = { "key1", "key2", "key3", "key4", "key5", "key6", "key7", "key8", "key9", "keyDel", "key0", "keyOk", "btnResend", "btnBack" },
  tabs = { "tabHome", "tabRooms", "tabCare", "tabSetup" },
  home = { "btnStart", "btnPause", "btnDock", "routine", "btnRoutine", "btnFind", "btnRefresh" },
  rooms = { "rooms", "mode", "fan", "water", "route", "passes", "btnClean" },
  care = { "care", "btnEmpty", "btnWash", "btnDry" },
  setup = { "language", "devices", "btnEvents", "btnLogout", "info" }
}
local ALL = {}
for _, p in pairs(PAGES) do for _, id in ipairs(p) do ALL[id] = true end end
ALL.robot = true
-- Hiding an element on HC3 leaves the empty frame around its row. build.sh names the frames "row_<first element>", and render() hides those too.
local FRAME = {} -- element -> first element in its row, for rows with more than one
for _, row in ipairs({ { "tabHome", "tabRooms", "tabCare", "tabSetup" }, { "btnSend", "btnDemo" }, { "key1", "key2", "key3" }, { "key4", "key5", "key6" }, { "key7", "key8", "key9" },
  { "keyDel", "key0", "keyOk" }, { "btnBack", "btnResend" }, { "btnStart", "btnPause", "btnDock" }, { "btnFind", "btnRefresh" }, { "btnWash", "btnDry" }, { "btnEvents", "btnLogout" } }) do
  for _, id in ipairs(row) do FRAME[id] = row[1] end
end

local function same(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  return json.encode(a) == json.encode(b)
end
function QuickApp:put(id, prop, v)
  self.view = self.view or {}
  local k = id .. "." .. prop
  if self.view[k] ~= nil and same(self.view[k], v) then return end
  self.view[k] = v
  self:updateView(id, prop, v)
end
-- The chosen button gets another colour; its text and size stay the same. HC3 shows "color" as the button's background.
-- This tone is readable with the dark text of the light theme and the light text of the dark theme.
local CHOSEN = "#0f8a7e"
function QuickApp:mark(id, on) self:put(id, "color", on and CHOSEN or "") end
function QuickApp:say(text, bad)
  self:put("msg", "text", text == "" and " " or (bad and "⚠️ " or "") .. text)
  self:put("msg", "visible", text ~= "")
  self:put("row_msg", "visible", text ~= "")
end
local function opts(list) local o = {} for i, v in ipairs(list) do o[i] = { type = "option", text = v[2], value = v[1] } end return json.util.InitArray(o) end
local function choices(prefix, keys, label) local o = {} for i, k in ipairs(keys) do o[i] = { k, (label and RR.t(label) .. ": " or "") .. RR.t(prefix .. k) } end return opts(o) end
function QuickApp:select(id, label, options, value)
  self:put(id, "text", label)
  self:put(id, "options", options)
  self:put(id, "selectedItem", tostring(value or ""))
end

function QuickApp:render()
  local t, r = RR.t, self.robots[self.selected]
  local show = {}
  local function add(p) for _, id in ipairs(PAGES[p]) do show[id] = true end end
  if self.page == "main" and r then
    add("tabs") add(self.tab)
    show.robot = #self.order > 1
    if #r.routineList == 0 then show.routine, show.btnRoutine = nil, nil end
  elseif self.page == "welcome" then add("welcome") if #self.emails == 0 then show.email, show.btnSend, show.region = nil, nil, nil end
  elseif self.page == "code" then add("code") end

  if show.language then self:select("language", "🌐 " .. t("language"), opts(RR.LANGS), RR.lang) end
  if self.page == "welcome" then
    self:put("hero", "text", RR.art.steps(1, t("welcome"), t("welcome_sub")))
    if show.email then self:select("email", "✉️ " .. t("pick_email"), json.util.InitArray(self.emails), self.email) end
    self:select("region", "🌍 " .. t("region"), choices("region_", { "auto", "eu", "us", "cn", "ru" }, "region"), self.region)
    self:put("btnSend", "text", "✉️ " .. t("send_code"))
    self:put("btnDemo", "text", "▶️ " .. t("demo"))
  elseif self.page == "code" then
    self:put("hero", "text", RR.art.steps(2, t("enter_code"), t("code_sent") .. " " .. (self.pending and self.pending.email or ""), self.code))
    self:put("btnResend", "text", "✉️ " .. t("resend"))
    self:put("btnBack", "text", "◀ " .. t("back"))
  elseif r then self:renderMain(r, t)
  else self:put("hero", "text", RR.art.steps(3, t("a_connecting"), t("sending"))) end
  local frames = {}
  for id in pairs(ALL) do
    local on, first = show[id] == true, FRAME[id] or id
    self:put(id, "visible", on)
    frames[first] = frames[first] or on
  end
  for first, on in pairs(frames) do self:put("row_" .. first, "visible", on) end
end

function QuickApp:renderMain(r, t)
  local s = r.st
  self:put("hero", "text", RR.art.hero(r, self.demo))
  for _, p in ipairs({ { "tabHome", "home" }, { "tabRooms", "rooms" }, { "tabCare", "care" }, { "tabSetup", "setup" } }) do
    self:put(p[1], "text", t("tab_" .. p[2]))
    self:mark(p[1], self.tab == p[2])
  end
  if #self.order > 1 then
    local o = {}
    for i, d in ipairs(self.order) do o[i] = { d, self.robots[d].name } end
    self:select("robot", "🤖 " .. t("robot"), opts(o), self.selected)
  end
  if self.tab == "home" then
    local paused = s.state == 10
    self:put("btnStart", "text", "▶️ " .. t(paused and "resume" or "start"))
    self:put("btnPause", "text", "⏸️ " .. t("pause"))
    self:put("btnDock", "text", "🏠 " .. t("dock"))
    if #r.routineList > 0 then
      local o, known = {}, false
      for i, x in ipairs(r.routineList) do o[i] = { x.id, x.name } known = known or x.id == r.routine end
      if not known then r.routine = r.routineList[1].id end
      self:select("routine", "⭐ " .. t("routine"), opts(o), r.routine)
      self:put("btnRoutine", "text", "⭐ " .. t("run_routine"))
    end
    self:put("btnFind", "text", "🔔 " .. t("find"))
    self:put("btnRefresh", "text", "🔄 " .. t("refresh"))
  elseif self.tab == "rooms" then
    local o = {}
    for i, x in ipairs(r.roomList) do o[i] = { tostring(x.id), x.name } end
    self:put("rooms", "text", "🚪 " .. t("rooms"))
    self:put("rooms", "options", opts(o))
    self:put("rooms", "selectedItems", json.util.InitArray(r.picked or {}))
    self:select("mode", "🧹 " .. t("mode"), choices("m_", { "both", "vacuum", "mop" }, "mode"), r.set.mode)
    self:select("fan", "💨 " .. t("fan"), choices("f_", { "quiet", "balanced", "turbo", "max", "maxplus" }, "fan"), r.set.fan)
    local w = choices("w_", { "low", "medium", "high" }, "water")
    if type(r.set.water) == "number" then w[#w + 1] = { type = "option", text = t("water") .. ": " .. r.set.water, value = tostring(r.set.water) } end
    self:select("water", "💧 " .. t("water"), w, r.set.water)
    self:select("route", "〰️ " .. t("route"), choices("r_", { "fast", "standard", "deep", "deepplus" }, "route"), r.set.route)
    self:select("passes", "🔁 " .. t("passes"), opts({ { "1", t("passes") .. ": 1" }, { "2", t("passes") .. ": 2" }, { "3", t("passes") .. ": 3" } }), r.set.passes)
    self:put("btnClean", "text", "🧹 " .. t("clean_rooms"))
  elseif self.tab == "care" then
    self:put("care", "text", RR.art.care(r))
    self:put("btnEmpty", "text", "🗑️ " .. t("empty"))
    self:put("btnWash", "text", "🧽 " .. t("wash"))
    self:put("btnDry", "text", "♨️ " .. t(s.drying and "dry_stop" or "dry"))
  else
    local o, sel = {}, {}
    for i, c in ipairs(RR.CHILDREN) do o[i] = { c.key, t(c.text) } if self.wanted[c.key] then sel[#sel + 1] = c.key end end
    self:put("devices", "text", "📱 " .. t("devices"))
    self:put("devices", "options", opts(o))
    self:put("devices", "selectedItems", json.util.InitArray(sel))
    self:put("btnEvents", "text", "⚡ " .. t(self.events and "ev_on" or "ev_off"))
    self:put("btnLogout", "text", "🚪 " .. t(self.confirm and "confirm" or self.demo and "demo_exit" or "logout"))
    self:put("info", "text", t("api_info") .. " " .. self.id .. " · v" .. RR.VERSION)
  end
end

-- Callbacks ------------------------------------------------------------------
local function one(e) local v = e.values and e.values[1] if type(v) == "table" then v = v[1] end return v end
local function many(e) -- HC3 sends a list or a comma separated string, depending on client
  local v, out = e.values or {}, {}
  if type(v[1]) == "table" then v = v[1] end
  for _, x in ipairs(v) do for p in tostring(x):gmatch("[^,]+") do out[#out + 1] = p end end
  return out
end
function QuickApp:uiLanguage(e)
  RR.lang = RR.langFrom(one(e))
  self:internalStorageSet("lang", RR.lang)
  self:say(self.page == "welcome" and RR.t("email_hint") or "")
  self:render()
end
function QuickApp:uiTab(e) self.tab = ({ tabHome = "home", tabRooms = "rooms", tabCare = "care", tabSetup = "setup" })[e.elementName] self.confirm = nil self:render() end
function QuickApp:uiRobot(e) self.selected = one(e) self:internalStorageSet("selected", self.selected) self:render() end
function QuickApp:uiStart() self:start() end
function QuickApp:uiPause() self:pause() end
function QuickApp:uiDock() self:dock() end
function QuickApp:uiRoutine(e) local r = self:robotFor() if r then r.routine = one(e) self:render() end end
function QuickApp:uiRunRoutine() local r = self:robotFor() if r and r.routine then self:runRoutine(r.routine) end end
function QuickApp:uiFind() self:findRobot() end
function QuickApp:uiRefresh() self:say("") self:refreshStatus() end
function QuickApp:uiRooms(e) local r = self:robotFor() if r then r.picked = many(e) self:render() end end
function QuickApp:uiClean() local r = self:robotFor() if r then self:cleanRooms(r.picked or {}) end end
function QuickApp:uiSetting(e) self[({ mode = "setMode", fan = "setFanSpeed", water = "setWaterLevel", route = "setRoute", passes = "setPasses" })[e.elementName]](self, one(e)) end
function QuickApp:uiEmpty() self:emptyDustbin() end
function QuickApp:uiWash() self:washMop() end
function QuickApp:uiDry() local r = self:robotFor() if r and r.st.drying then self:stopDrying() else self:startDrying() end end
function QuickApp:uiDevices(e)
  self.wanted = {}
  for _, k in ipairs(many(e)) do self.wanted[k] = true end
  self:internalStorageSet("wanted", self.wanted)
  self:syncChildren()
  self:render()
end
function QuickApp:uiEvents()
  self.events = not self.events
  self:internalStorageSet("events", self.events)
  if self.events then self:ensureEvents() end
  self:render()
end
function QuickApp:uiLogout()
  if self.demo then return self:leaveDemo() end
  if not self.confirm then
    self.confirm = true
    setTimeout(function() if self.confirm then self.confirm = nil self:render() end end, 6000)
    return self:render()
  end
  self.confirm = nil
  self:signOut()
end
