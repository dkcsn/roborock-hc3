--%%name:Roborock
--%%type:com.fibaro.deviceController
--%%manufacturer:Roborock
--%%model:HC3 integration
--%%description:Roborock robot vacuums on HC3: guided sign-in, dashboard, child devices and an API for scenes and QuickApps
--%%uid:78fa0bad-4a5c-400b-8b42-f4be20bd5570
--%%var:email=""
--%%useUiView:false
--%%file:src/rr_crypto.lua,rr_crypto
--%%file:src/rr_cloud.lua,rr_cloud
--%%file:src/rr_mqtt.lua,rr_mqtt
--%%file:src/rr_robot.lua,rr_robot
--%%file:src/rr_demo.lua,rr_demo
--%%file:src/rr_i18n.lua,rr_i18n
--%%file:src/rr_art.lua,rr_art
--%%file:src/rr_children.lua,rr_children
--%%file:src/rr_api.lua,rr_api
--%%file:src/rr_onboarding.lua,rr_onboarding
--%%file:src/rr_view.lua,rr_view
--%%file:src/rr_ui.lua,rr_ui
--%%u:{label="hero",text="Roborock"}
--%%u:{{switch="t1",text="-",value="false",visible=false,onReleased="uiPress"},{switch="t2",text="-",value="false",visible=false,onReleased="uiPress"},{switch="t3",text="-",value="false",visible=false,onReleased="uiPress"},{switch="t4",text="-",value="false",visible=false,onReleased="uiPress"}}
--%%u:{label="card",text=" ",visible=false}
--%%u:{multi="multi",text="Choose",visible=false,onToggled="uiPress",options={}}
--%%u:{{switch="a1",text="-",value="false",visible=false,onReleased="uiPress"},{switch="a2",text="-",value="false",visible=false,onReleased="uiPress"},{switch="a3",text="-",value="false",visible=false,onReleased="uiPress"}}
--%%u:{select="sel1",text="Choose",visible=false,onToggled="uiPress",options={}}
--%%u:{select="sel2",text="Choose",visible=false,onToggled="uiPress",options={}}
--%%u:{{switch="b1",text="-",value="false",visible=false,onReleased="uiPress"},{switch="b2",text="-",value="false",visible=false,onReleased="uiPress"},{switch="b3",text="-",value="false",visible=false,onReleased="uiPress"}}
--%%u:{{switch="c1",text="-",value="false",visible=false,onReleased="uiPress"},{switch="c2",text="-",value="false",visible=false,onReleased="uiPress"},{switch="c3",text="-",value="false",visible=false,onReleased="uiPress"}}
--%%u:{button="big",text="OK",visible=false,onReleased="uiPress"}
--%%u:{label="msg",text=" ",visible=false}

-- main.lua — start-up and wiring. The work is done in the rr_* files.
RR.VERSION = "1.0.5"
local K = RR.cloud

function QuickApp:onInit()
  math.randomseed(os.time() + self.id)
  self.robots, self.order, self.emails = {}, {}, {}
  self.page, self.tab, self.region, self.code = "start", "home", "auto", ""
  local lang = self:internalStorageGet("lang")
  RR.lang = RR.langFrom(lang or (api.get("/settings/info") or {}).defaultLanguage)
  self.subs = self:internalStorageGet("subs") or {}
  self.wanted = self:internalStorageGet("wanted") or { switch = true, battery = true, problem = true, care = true }
  self.events = self:internalStorageGet("events") ~= false
  self.selected = self:internalStorageGet("selected")
  self.settings = self:internalStorageGet("settings") or {}
  self:loadChildren()
  if not RR.crypto.selfTest() then self:say(RR.t("e_crypto"), true) self:error("crypto self-test failed") return end
  local session, pending = self:internalStorageGet("session"), self:internalStorageGet("pending")
  if K.validSession(session) then self:openSession(session)
  elseif self:internalStorageGet("demo") then self:startDemo()
  elseif type(pending) == "table" and pending.at and os.time() - pending.at < 600 and K.trusted(pending.base) then -- restarted while waiting for the code
    self.pending, self.codeAt, self.email, self.page = pending, pending.at, pending.email, "code"
    self:render()
  else self:showWelcome() end
end

function QuickApp:addRobot(d, io)
  local r = RR.Robot.new(d, io, { status = function(x, prev) self:onStatus(x, prev) end, info = function(x) self:updateChildren(x) self:publish() self:render() end })
  for k, v in pairs(self.settings[d.duid] or {}) do r.set[k] = math.tointeger(v) or v end -- HC3 storage may return 1 as 1.0
  self.robots[d.duid] = r
  self.order[#self.order + 1] = d.duid
  return r
end
function QuickApp:saveSettings(r) self.settings[r.duid] = r.set self:internalStorageSet("settings", self.settings) end

function QuickApp:clearRobots()
  for _, r in pairs(self.robots) do r:stop() end
  if self.link then self.link:close() self.link = nil end
  self.robots, self.order = {}, {}
end

function QuickApp:openSession(session, fresh)
  self.page = "connecting"
  self:render()
  K.devices(session, function(list, e, c)
    local cached = self:internalStorageGet("devices")
    if not list and e ~= "e_auth" and type(cached) == "table" and #cached > 0 then list = cached end -- cloud hiccup: use the last known robots
    if not list then
      self:say(RR.t(e, c or "?"), true)
      if e == "e_auth" then self:internalStorageSet("session", {}, true) return self:showWelcome("e_auth") end
      self.retry = math.min((self.retry or 30) * 2, 900)
      return setTimeout(function() self:openSession(session, fresh) end, self.retry * 1000)
    end
    self.retry = nil
    local good, other = {}, {}
    for _, d in ipairs(list) do if d.supported then good[#good + 1] = d else other[#other + 1] = d.name .. " (" .. d.model .. ")" end end
    if #good == 0 then
      self:internalStorageSet("session", {}, true)
      self:showWelcome("e_nodev")
      if #other > 0 then self:say(RR.t("e_nodev") .. " " .. RR.t("unsupported", table.concat(other, ", ")), true) end
      return
    end
    self:internalStorageSet("devices", good, true)
    self:clearRobots()
    self.link = RR.link.new(session, {
      ready = function(duid) local r = self.robots[duid] if r then r:refresh() r:poll() r:loadRooms() r:loadCare() end end,
      down = function() self:warning("MQTT: disconnected, reconnecting") end,
      push = function(duid, dps) local r = self.robots[duid] if r then
        local state = tonumber(dps["121"])
        if state and state ~= r.st.state then r:poll(0) elseif tonumber(dps["122"]) and r.full and tonumber(dps["122"]) ~= r.st.battery then r:apply({ battery = dps["122"] }, true) end
      end end,
      auth = function() self:clearRobots() self:internalStorageSet("session", {}, true) self:showWelcome("e_auth") end,
      log = function(level, m) self[level](self, m) end
    })
    for _, d in ipairs(good) do
      local r = self:addRobot(d, {
        rpc = function(...) if self.link then return self.link:rpc(d.duid, ...) end end,
        shadow = function(cb) K.shadow(session, d.duid, cb) end,
        rooms = function(cb) K.rooms(session, d.duid, d.shared, cb) end,
        routines = function(cb) K.routines(session, d.duid, cb) end,
        runRoutine = function(id, cb) K.runRoutine(session, id, cb) end
      })
      self.link:add(d.duid, d.key)
      r:loadRoutines()
      r:poll(20) -- cloud fallback if MQTT is not up by then
    end
    self.link:connect()
    self:say(fresh and RR.t("connected", #good) .. (#other > 0 and " " .. RR.t("unsupported", table.concat(other, ", ")) or "") or "")
    self:ready()
  end)
end

function QuickApp:ready()
  if not self.robots[self.selected] then self.selected = self.order[1] end
  self.page = "main"
  self:syncChildren()
  if self.events then self:ensureEvents() end
  self:publish()
  self:render()
  if self.daily then clearInterval(self.daily) end
  self.daily = setInterval(function() for _, r in pairs(self.robots) do r:loadRooms() r:loadRoutines() r:loadCare() end end, 6 * 3600 * 1000)
end

function QuickApp:onStatus(r, prev)
  self:track(r, prev)
  self:updateChildren(r)
  if r.duid == self.selected then
    local text = RR.t("a_" .. r.st.act) .. (r.st.battery and " · " .. math.floor(r.st.battery) .. "%" or "")
    if self.properties.log ~= text then self:updateProperty("log", text) end
  end
  if prev.act ~= r.st.act then self:debug(r.name .. ":", RR.t("a_" .. r.st.act)) end
  self:publish()
  self:render()
end
-- The state for other QuickApps and scenes: variable "state" (JSON), written only when something changed
function QuickApp:publish()
  local text = json.encode(self:snapshot())
  if text == self.published then return end
  self.published = text
  self:setVariable("state", text)
  self:notify("state", self:snapshot())
end

function QuickApp:uiDemo() self:startDemo() end
function QuickApp:startDemo()
  self:clearRobots()
  self.demo = true
  self:internalStorageSet("demo", true)
  self.demoIo = RR.demo.io(RR.lang)
  local r = self:addRobot(RR.demo.device(), self.demoIo)
  self:say("")
  self:ready()
  r:refresh() r:poll() r:loadRooms() r:loadRoutines() r:loadCare()
end
function QuickApp:leaveDemo()
  self:clearRobots()
  self.demo, self.demoIo = nil, nil
  self:internalStorageSet("demo", false)
  self:dropChildren("demo")
  self:showWelcome()
  self:publish()
end
function QuickApp:signOut() -- child devices stay, so scenes keep working after the next sign-in
  self:clearRobots()
  self:internalStorageSet("session", {}, true)
  self:internalStorageSet("devices", {}, true)
  self:showWelcome()
  self:publish()
end
