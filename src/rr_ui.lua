-- rr_ui.lua — draws the pages and handles buttons. Only changed values are sent to HC3.
RR = RR or {}
local PAGES = {
  welcome = { "lang_en", "lang_da", "lang_sv", "lang_no", "lang_de", "lang_pl", "email", "region", "btnSend", "btnDemo" },
  code = { "key1", "key2", "key3", "keyDel", "key4", "key5", "key6", "key7", "key8", "key9", "key0", "btnBack", "btnResend" },
  tabs = { "tabHome", "tabRooms", "tabCare", "tabSetup" },
  home = { "btnStart", "btnPause", "btnDock", "routine", "btnFind", "btnRefresh", "btnRoutine" },
  rooms = { "rooms", "mode_both", "mode_vacuum", "mode_mop", "fan", "route", "water_low", "water_medium", "water_high", "passes_1", "passes_2", "passes_3", "btnClean" },
  care = { "card", "btnEmpty", "btnWash", "btnDry" },
  setup = { "card", "devices", "btnEvents", "btnLogout", "language" }
}
-- Pages share the same rows ("slots"), so there are no large empty areas. Control -> slot. Order from the top: t1-t4, card, multi, a1-a3, sel1, sel2, b1-b3, c1-c3, big
local SLOT = { tabHome = "t1", tabRooms = "t2", tabCare = "t3", tabSetup = "t4", lang_en = "t1", lang_da = "t2", lang_sv = "t3", lang_no = "t4", lang_de = "a1", lang_pl = "a2",
  key1 = "t1", key2 = "t2", key3 = "t3", keyDel = "t4", key4 = "a1", key5 = "a2", key6 = "a3", key7 = "b1", key8 = "b2", key9 = "b3", key0 = "c1", btnBack = "c2", btnResend = "c3",
  email = "sel1", region = "sel2", btnSend = "b1", btnDemo = "b2", btnStart = "a1", btnPause = "a2", btnDock = "a3", routine = "sel1", btnFind = "b1", btnRefresh = "b2", btnRoutine = "b3",
  rooms = "multi", mode_both = "a1", mode_vacuum = "a2", mode_mop = "a3", fan = "sel1", route = "sel2", water_low = "b1", water_medium = "b2", water_high = "b3", passes_1 = "c1", passes_2 = "c2", passes_3 = "c3", btnClean = "big",
  btnEmpty = "a1", btnWash = "a2", btnDry = "a3", devices = "multi", btnEvents = "a1", btnLogout = "a2", language = "sel1", robot = "sel2" }
local ELEMENTS = { "t1", "t2", "t3", "t4", "card", "multi", "a1", "a2", "a3", "sel1", "sel2", "b1", "b2", "b3", "c1", "c2", "c3", "big" }
function QuickApp:slot(id) return SLOT[id] or id end
function QuickApp:say(text, bad)
  self:message((bad and text ~= "" and "⚠️ " or "") .. text)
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
    show.robot = #self.order > 1 and self.tab ~= "rooms" -- the rooms page needs the row; the card shows which robot it is
    if #r.routineList == 0 then show.routine, show.btnRoutine = nil, nil end
  elseif self.page == "welcome" then add("welcome") if #self.emails == 0 then show.email, show.btnSend, show.region = nil, nil, nil end
    for _, l in ipairs(RR.LANGS) do self:put("lang_" .. l[1], "text", l[2]) self:mark("lang_" .. l[1], RR.lang == l[1]) end
  elseif self.page == "code" then add("code") end

  if self.page == "welcome" then
    self:put("hero", "text", RR.art.steps(1, t("welcome"), t("welcome_sub")))
    if show.email then self:select("email", "✉️ " .. t("pick_email"), json.util.InitArray(self.emails), self.email) end
    self:select("region", "🌍 " .. t("region"), choices("region_", { "auto", "eu", "us", "cn", "ru" }, "region"), self.region)
    self:put("btnSend", "text", "✉️ " .. t("s_send"))
    self:put("btnDemo", "text", "▶️ Demo")
  elseif self.page == "code" then
    self:put("hero", "text", RR.art.steps(2, t("enter_code"), t("code_sent") .. " " .. (self.pending and self.pending.email or ""), self.code))
    for i = 0, 9 do self:put("key" .. i, "text", tostring(i)) end
    self:put("keyDel", "text", "⌫")
    self:put("btnResend", "text", "✉️ " .. t("resend"))
    self:put("btnBack", "text", "◀ " .. t("back"))
  elseif r then self:renderMain(r, t)
  else self:put("hero", "text", RR.art.steps(3, t("a_connecting"), t("sending"))) end
  self.active = {} -- slot -> the control it is right now
  local marked = {}
  for _, d in ipairs(self.draft or {}) do if d[2] == "value" then marked[d[1]] = true end end
  for id, on in pairs(show) do
    if on then
      self.active[self:slot(id)] = id
      if self:slot(id):match("^[abct]%d$") and not marked[id] then self:mark(id, false) end -- an ordinary button is never filled
    end
  end
  self:showPage(ELEMENTS, self.active)
end

function QuickApp:renderMain(r, t)
  local s = r.st
  self:put("hero", "text", RR.art.hero(r, self.demo))
  for _, p in ipairs({ { "tabHome", "home" }, { "tabRooms", "rooms" }, { "tabCare", "care" }, { "tabSetup", "setup" } }) do
    self:put(p[1], "text", t("tab_" .. p[2]))
    self:mark(p[1], self.tab == p[2])
  end
  if #self.order > 1 and self.tab ~= "rooms" then
    local o = {}
    for i, d in ipairs(self.order) do o[i] = { d, self.robots[d].name } end
    self:select("robot", "🤖 " .. t("robot"), opts(o), self.selected)
  end
  if self.tab == "home" then
    local paused = s.state == 10
    self:put("btnStart", "text", "▶️ " .. t(paused and "resume" or "start"))
    self:put("btnPause", "text", "⏸️ " .. t("pause"))
    self:put("btnDock", "text", "🏠 " .. t("dock"))
    self:mark("btnStart", RR.JOB[s.act] == true and not paused)
    self:mark("btnPause", paused)
    self:mark("btnDock", RR.DOCKED[s.act] == true)
    if #r.routineList > 0 then
      local o, known = {}, false
      for i, x in ipairs(r.routineList) do o[i] = { x.id, x.name } known = known or x.id == r.routine end
      if not known then r.routine = r.routineList[1].id end
      self:select("routine", "⭐ " .. t("routine"), opts(o), r.routine)
      self:put("btnRoutine", "text", "⭐ " .. t("s_run"))
    end
    self:put("btnFind", "text", "🔔 " .. t("s_find"))
    self:put("btnRefresh", "text", "🔄 " .. t("s_refresh"))
  elseif self.tab == "rooms" then
    local o = {}
    for i, x in ipairs(r.roomList) do o[i] = { tostring(x.id), x.name } end
    self:put("rooms", "text", "🚪 " .. t("rooms"))
    self:put("rooms", "options", opts(o))
    self:put("rooms", "selectedItems", json.util.InitArray(r.picked or {}))
    for _, k in ipairs({ "both", "vacuum", "mop" }) do self:put("mode_" .. k, "text", t("s_" .. k)) self:mark("mode_" .. k, r.set.mode == k) end
    self:select("fan", "💨 " .. t("fan"), choices("f_", { "quiet", "balanced", "turbo", "max", "maxplus" }, "fan"), r.set.fan)
    for _, k in ipairs({ "low", "medium", "high" }) do self:put("water_" .. k, "text", "💧 " .. t("w_" .. k)) self:mark("water_" .. k, r.set.water == k) end
    self:select("route", "〰️ " .. t("route"), choices("r_", { "fast", "standard", "deep", "deepplus" }, "route"), r.set.route)
    for i = 1, 3 do self:put("passes_" .. i, "text", "🔁 " .. i) self:mark("passes_" .. i, tonumber(r.set.passes) == i) end
    self:put("btnClean", "text", "🧹 " .. t("clean_rooms"))
  elseif self.tab == "care" then
    self:put("card", "text", RR.art.care(r))
    self:put("btnEmpty", "text", "🗑️ " .. t("s_empty"))
    self:put("btnWash", "text", "🧽 " .. t("s_wash"))
    self:put("btnDry", "text", "♨️ " .. t(s.drying and "s_stop" or "s_dry"))
    self:mark("btnDry", s.drying == true)
  else
    local o, sel = {}, {}
    for i, c in ipairs(RR.CHILDREN) do o[i] = { c.key, t(c.text) } if self.wanted[c.key] then sel[#sel + 1] = c.key end end
    self:put("devices", "text", "📱 " .. t("devices"))
    self:put("devices", "options", opts(o))
    self:put("devices", "selectedItems", json.util.InitArray(sel))
    self:put("btnEvents", "text", "⚡ " .. t("s_events"))
    self:mark("btnEvents", self.events == true)
    self:put("btnLogout", "text", "🚪 " .. t(self.confirm and "s_sure" or self.demo and "s_exit" or "logout"))
    self:select("language", "🌐 " .. t("language"), opts(RR.LANGS), RR.lang)
    self:put("card", "text", RR.art.info(t("api_info") .. " " .. self.id .. " · v" .. RR.VERSION))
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
-- All shared rows end here: find the control the row is showing and call its handler
local HANDLER = { language = "uiLanguage", email = "uiEmail", region = "uiRegion", robot = "uiRobot", routine = "uiRoutine", rooms = "uiRooms", fan = "uiSetting", route = "uiSetting", devices = "uiDevices",
  btnSend = "uiSendCode", btnResend = "uiSendCode", btnBack = "uiBack", btnDemo = "uiDemo", btnStart = "uiStart", btnPause = "uiPause", btnDock = "uiDock", btnFind = "uiFind", btnRefresh = "uiRefresh", btnRoutine = "uiRunRoutine",
  btnClean = "uiClean", btnEmpty = "uiEmpty", btnWash = "uiWash", btnDry = "uiDry", btnEvents = "uiEvents", btnLogout = "uiLogout", tabHome = "uiTab", tabRooms = "uiTab", tabCare = "uiTab", tabSetup = "uiTab" }
local CHOICE = { lang = "uiLanguage", mode = "uiSetting", water = "uiSetting", passes = "uiSetting" } -- "water_low" calls uiSetting for water with "low"
function QuickApp:uiPress(e)
  local el = e.elementName
  local id = (self.active or {})[el]
  if not id then return end
  local value = self.view[el .. ".value"]
  if value then self:send(el, "value", value, true) end -- a client may have flipped the switch when it was pressed
  local kind, v = id:match("^(%l+)_(%w+)$")
  if kind then return self[CHOICE[kind]](self, { elementName = kind, values = { v } }) end
  self[id:match("^key") and "uiKey" or HANDLER[id]](self, { elementName = id, values = e.values })
end
function QuickApp:uiLanguage(e)
  RR.lang = RR.langFrom(one(e))
  self:internalStorageSet("lang", RR.lang)
  self:say(self.page == "welcome" and RR.t("email_hint") or "")
  self:render()
end
function QuickApp:uiTab(e) self.tab = ({ tabHome = "home", tabRooms = "rooms", tabCare = "care", tabSetup = "setup" })[e.elementName] self.confirm = nil self:say("") self:render() end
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
  self:say(RR.t(self.events and "ev_on" or "ev_off"))
  self:render()
end
function QuickApp:uiLogout()
  if self.demo then return self:leaveDemo() end
  if not self.confirm then
    self.confirm = true
    self:say(RR.t("confirm"))
    setTimeout(function() if self.confirm then self.confirm = nil self:say("") self:render() end end, 6000)
    return self:render()
  end
  self.confirm = nil
  self:signOut()
end
