-- Whole UI and API against the simulated robot.
local realInit = QuickApp.onInit
local t = require("flua-test").new()
local events = {}
local function view(self, id, prop) return self.view[id .. "." .. prop] end
local function wait(cond, what, next_, n)
  n = n or 0
  if cond() then t:expect(true, what) return next_() end
  if n > 400 then t:expect(false, what .. " (timeout)") return t:finish() end
  setTimeout(function() wait(cond, what, next_, n + 1) end, 1000)
end
local checked = 0
local function checkFrames(self) -- the frame of each row in main.lua is visible exactly when something in the row is
  local function leaves(x, out) if x.components then for _, c in ipairs(x.components) do leaves(c, out) end elseif x.name then out[#out + 1] = x.name end return out end
  local layout = self:getView()
  local body = (layout["$jason"] or layout).body
  for _, item in ipairs(body.sections.items) do
    local row, any = leaves(item, {}), false
    if row[1] ~= "hero" then
      for _, id in ipairs(row) do any = any or self.view[id .. ".visible"] == true end
      checked = checked + 1
      if (self.view["row_" .. row[1] .. ".visible"] == true) ~= any then t:expect(false, "frame of " .. row[1] .. " on " .. self.page .. "/" .. self.tab) end
    end
  end
end
local render = QuickApp.render
function QuickApp:render() render(self) checkFrames(self) end
function QuickApp:onInit()
  api.get = (function(old) return function(p, ...) if p == "/users" then return { { id = 2, name = "A", email = "a@example.com" }, { id = 3, email = "" }, { id = 4, email = "A@example.com" } }, 200 end return old(p, ...) end end)(api.get)
  local emit = self.emit
  QuickApp.emit = function(s, n, r) events[n] = (events[n] or 0) + 1 return emit(s, n, r) end
  realInit(self)
  t:assert_eq(self.page, "welcome", "starts on welcome")
  t:assert_eq(#self.emails, 1, "HC3 user e-mails offered once")
  t:expect(view(self, "btnSend", "visible") and not view(self, "btnStart", "visible"), "only welcome controls visible")
  for _, l in ipairs(RR.LANGS) do self:uiLanguage({ values = { l[1] } }) end
  t:assert_eq(RR.lang, "pl", "language switches")
  self:uiLanguage({ values = { "da" } })
  t:expect(view(self, "btnSend", "text"):find("Send mig en kode", 1, true), "danish button")
  for k, row in pairs(RR.texts) do for _, l in ipairs(RR.LANGS) do if not row[l[1]] then t:expect(false, "missing " .. l[1] .. " " .. k) end end end
  for c = 1, 110 do local k = RR.errorKey(c) if not RR.texts[k] then t:expect(false, "no text for " .. k) end local d = RR.errorKey(c, true) if not RR.texts[d] then t:expect(false, d) end end
  self.pending, self.page = { email = "a@example.com" }, "code" self:render() self.pending, self.page = nil, "welcome"
  self:uiDemo()
  local r = self.robots.demo
  local io = self.demoIo.sim
  wait(function() return #r.roomList == 5 and #r.routineList == 2 and r.care and r.total and r.full end, "demo robot loaded", function()
    t:assert_eq(self.page, "main", "dashboard")
    t:assert_eq(r.st.act, "charged", "charged")
    local n = 0 for _ in pairs(self.childMap.demo) do n = n + 1 end
    t:assert_eq(n, 4, "four child devices")
    self:uiTab({ elementName = "tabRooms" })
    t:expect(view(self, "tabRooms", "color") ~= "" and view(self, "tabHome", "color") == "", "only the open tab is coloured")
    t:assert_eq({ view(self, "tabRooms", "text"), view(self, "tabHome", "text") }, { RR.t("tab_rooms"), RR.t("tab_home") }, "tab text does not change")
    t:expect(view(self, "rooms", "visible") and not view(self, "btnStart", "visible"), "rooms tab")
    self:uiClean()
    t:expect(view(self, "msg", "text"):find("mindst ét rum", 1, true), "asks for a room")
    self:uiSetting({ elementName = "mode", values = { "vacuum" } })
    self:setFanSpeed("turbo") self:setRoute("deep") self:setWaterLevel("nonsense")
    t:expect(view(self, "msg", "text"):find("nonsense", 1, true), "bad value reported")
    self:uiRooms({ values = { "16,18" } })
    self:uiRooms({ values = { { "16", "18" } } })
    t:assert_eq(r.picked, { "16", "18" }, "multi select in both shapes")
    self:cleanRooms("køkken, Ukendt")
    t:expect(view(self, "msg", "text"):find("Ukendt", 1, true), "unknown room reported")
    self:cleanRooms("Soveværelse,16", 2)
    wait(function() return r.st.act == "cleaning" end, "cleaning starts", function()
      local m, c
      for _, x in ipairs(io.log) do if x.method == "set_clean_motor_mode" then m = x end if x.method == "app_segment_clean" then c = x end end
      t:assert_eq(m.params, { { fan_power = 103, water_box_mode = 200, mop_mode = 300 } }, "vacuum only: water off, deep route reduced")
      t:assert_eq(c.params, { { segments = { 18, 16 }, ["repeat"] = 2 } }, "segment command")
      t:assert_eq(r.set.passes, 1, "one-off passes do not stick")
      t:assert_eq(self.childDevices[self.childMap.demo.switch].properties.value, true, "switch child on")
      self:start()
      t:expect(view(self, "msg", "text"):find("allerede i gang", 1, true), "second start refused")
      self:uiPause()
      wait(function() return r.st.act == "paused" end, "paused", function()
        self:uiTab({ elementName = "tabHome" })
        t:expect(view(self, "btnStart", "text"):find("Fortsæt", 1, true), "start becomes resume")
        self:uiStart()
        wait(function() return r.st.act == "cleaning" end, "resumed", function()
          wait(function() return r.st.act == "drying" end, "returns, washes and dries", function()
            t:assert_eq(events, { started = 1, paused = 1, finished = 1 }, "events once each")
            local st = json.decode(self:getVariable("state"))
            t:assert_eq(st.robots[1].docked, true, "state variable")
            t:assert_eq(#st.robots[1].rooms, 5, "rooms in state")
            self:uiTab({ elementName = "tabCare" })
            t:expect(view(self, "btnDry", "text"):find("Stop tørring", 1, true), "dry button toggles")
            self:uiDry()
            wait(function() return r.st.act ~= "drying" end, "drying stopped", function()
              io.err = 0 r:apply({ state = 12, battery = 50, error_code = 8 })
              t:expect(events.problem == 1 and self.childDevices[self.childMap.demo.problem].properties.value, "problem event and sensor")
              t:expect(view(self, "hero", "text"):find("Robotten sidder fast", 1, true), "error text in card")
              r:apply({ state = 100, battery = 100, error_code = 0 })
              self:uiTab({ elementName = "tabSetup" })
              self:uiDevices({ values = { "switch", "battery" } })
              t:expect(self.childMap.demo.care == nil and self.childMap.demo.switch, "device selection")
              -- models without set_clean_motor_mode
              local rpc, sent = r.io.rpc, {}
              r.io.rpc = function(m2, p, d, f) sent[#sent + 1] = m2 if m2 == "set_clean_motor_mode" or m2 == "set_water_box_custom_mode" then f("rejected") elseif m2 == "set_custom_mode" then d({ "ok" }) else return rpc(m2, p, d, f) end end
              r:clean({ 17 }, function(ok)
                t:assert_eq(ok, true, "fallback for older models")
                t:assert_eq(table.concat(sent, ","), "set_clean_motor_mode,set_custom_mode,set_water_box_custom_mode,app_segment_clean", "fallback order")
                local calls, call = {}, fibaro.call
                fibaro.call = function(...) calls[#calls + 1] = { ... } end
                self:subscribe(self.id + 999, "gone") self:subscribe("nonsense", "x") self:subscribe(self.childMap.demo.switch, "onRoborock")
                t:assert_eq({ calls[2][1], calls[2][2], calls[2][3], json.decode(calls[2][4]).robots[1].name }, { self.childMap.demo.switch, "onRoborock", "state", "Demo robot" }, "subscriber gets the state")
                calls = {}
                self:emit("problem", r)
                t:assert_eq({ #calls, calls[1][3] }, { 1, "problem" }, "event delivered, missing device skipped")
                fibaro.call = call
                self:uiLogout()
                t:assert_eq(self.page, "welcome", "demo left")
                t:expect(next(self.childDevices) == nil, "demo devices removed")
                t:expect(checked > 200, "row frames checked: " .. checked)
                t:finish()
              end)
            end)
          end)
        end)
      end)
    end)
  end)
end
