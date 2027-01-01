-- rr_api.lua — PUBLIC API. Every method here can be called from scenes and other QuickApps with fibaro.call(id, "method", ...).
-- The last argument "robot" (name or id) is optional; without it the robot selected in the UI is used.
RR = RR or {}

function QuickApp:robotFor(which)
  if which == nil or which == "" then return self.robots[self.selected] end
  for duid, r in pairs(self.robots) do if duid == which or r.name:lower() == tostring(which):lower() then return r end end
end
-- Shared result path: message in the UI, log line, "result" callback for subscribers.
function QuickApp:result(name, r, ok, e, detail)
  local text = ok and RR.t("ok_sent") or RR.t(e or "e_other", detail or "?")
  self:say(text, not ok)
  if ok then self:debug(name, "ok") else self:warning(name .. ":", text) end
  self:notify("result", { command = name, ok = ok == true, error = not ok and (e or "e_other") or nil, text = text, robot = r and r.name or nil })
  self:render()
end
local function act(name, fn) -- defines QuickApp:<name>(..., robot)
  QuickApp[name] = function(self, ...)
    local a = { ... }
    local argc = RR.ARGC[name] or 0
    local r = self:robotFor(a[argc + 1])
    if not r then return self:result(name, nil, false, a[argc + 1] and "e_norobot" or "e_offline", a[argc + 1]) end
    self:say(RR.t("working"))
    fn(self, r, function(ok, e, d) self:result(name, r, ok, e, d) end, a[1], a[2], a[3], a[4], a[5])
  end
end
RR.ARGC = { cleanRooms = 2, runRoutine = 1, setMode = 1, setFanSpeed = 1, setWaterLevel = 1, setRoute = 1, setPasses = 1, setVolume = 1, setChildLock = 1, cleanZone = 5, goTo = 2, resetConsumable = 1, command = 2 }

act("start", function(_, r, done) if r.st.state == 10 and ((r.st.inCleaning or 0) > 0 or r.st.returning) then r:resume(done) else r:clean(nil, done) end end)
act("pause", function(_, r, done) r:send("app_pause", nil, done) end)
act("resume", function(_, r, done) r:resume(done) end)
act("stop", function(_, r, done) r:send("app_stop", nil, done) end)
act("dock", function(_, r, done) r:send("app_charge", nil, done) end)
act("findRobot", function(_, r, done) r:send("find_me", nil, done) end)
act("emptyDustbin", function(_, r, done) r:send("app_start_collect_dust", nil, done) end)
act("washMop", function(_, r, done) r:send("app_start_wash", nil, done) end)
act("startDrying", function(_, r, done) r:send("app_set_dryer_status", { status = 1 }, done) end)
act("stopDrying", function(_, r, done) r:send("app_set_dryer_status", { status = 0 }, done) end)
-- cleanRooms("Kitchen,Bath", passes, robot)
act("cleanRooms", function(self, r, done, rooms, passes)
  local ids, bad = r:findRooms(rooms)
  if not ids then return done(false, "e_noroom", bad) end
  if passes ~= nil and passes ~= "" then
    local n = math.tointeger(tonumber(passes))
    if not n or n < 1 or n > 3 then return done(false, "e_value", passes) end
    local old = r.set.passes
    r.set.passes = n
    r:clean(ids, done) -- the values are read when the sequence starts
    r.set.passes = old
  else r:clean(ids, done) end
end)
act("runRoutine", function(_, r, done, name) r:runRoutine(name, done) end)
-- Settings for the next start
local function setting(name, key, valid, convert)
  act(name, function(self, r, done, v)
    if convert then v = convert(v) end
    if v == nil or not valid(v) then return done(false, "e_value", v) end
    r.set[key] = v
    self:saveSettings(r)
    self:say(RR.t("settings_note"))
    self:render()
  end)
end
setting("setMode", "mode", function(v) return RR.MODES[v] end)
setting("setFanSpeed", "fan", function(v) return RR.FAN[v] end)
setting("setRoute", "route", function(v) return RR.ROUTE[v] end)
setting("setPasses", "passes", function(v) return v >= 1 and v <= 3 end, function(v) return math.tointeger(tonumber(v)) end)
setting("setWaterLevel", "water", function(v) return RR.WATER[v] or type(v) == "number" and v >= 1 and v <= 30 end, function(v) return math.tointeger(tonumber(v)) or v end) -- low/medium/high, or 1-30 on slider models
act("setVolume", function(_, r, done, v)
  v = math.tointeger(tonumber(v))
  if not v or v < 0 or v > 100 then return done(false, "e_value", v) end
  r:send("change_sound_volume", { v }, done)
end)
act("setChildLock", function(_, r, done, on) r:send("set_child_lock_status", { lock_status = (on == true or on == "true" or tonumber(on) == 1) and 1 or 0 }, done) end)
-- cleanZone(x1, y1, x2, y2, passes, robot) and goTo(x, y, robot): millimetres, dock is about 25500,25500
act("cleanZone", function(_, r, done, x1, y1, x2, y2, n)
  local p = { tonumber(x1), tonumber(y1), tonumber(x2), tonumber(y2), tonumber(n or 1) }
  if #p ~= 5 or p[5] < 1 or p[5] > 3 then return done(false, "e_value", "zone") end
  for i = 1, 5 do p[i] = math.floor(p[i]) end
  r:send("app_zoned_clean", { { math.min(p[1], p[3]), math.min(p[2], p[4]), math.max(p[1], p[3]), math.max(p[2], p[4]), p[5] } }, done)
end)
act("goTo", function(_, r, done, x, y)
  x, y = tonumber(x), tonumber(y)
  if not x or not y then return done(false, "e_value", "position") end
  r:send("app_goto_target", { math.floor(x), math.floor(y) }, done)
end)
-- resetConsumable("main_brush"|"side_brush"|"filter"|"sensor"): cannot be undone
act("resetConsumable", function(_, r, done, what)
  local key = ({ main_brush = "main_brush_work_time", side_brush = "side_brush_work_time", filter = "filter_work_time", sensor = "sensor_dirty_time" })[what]
  if not key then return done(false, "e_value", what) end
  r:send("reset_consumable", { key }, function(ok, e, d) if ok then r:loadCare() end done(ok, e, d) end)
end)
-- command("get_status", "[]", robot): any raw RPC. The reply goes to subscribers as event "reply".
act("command", function(self, r, done, method, params)
  if type(method) ~= "string" or not method:match("^[a-z_]+$") then return done(false, "e_value", method) end
  if type(params) == "string" and params ~= "" then
    local ok, p = pcall(json.decode, params)
    if not ok then return done(false, "e_value", "JSON") end
    params = type(p) == "table" and next(p) ~= nil and p or nil
  elseif params == "" then params = nil end
  r.io.rpc(method, params, function(res) self:notify("reply", { command = method, result = res, robot = r.name }) r:fast() done(true) end, function(why) done(false, why == "rejected" and "e_rejected" or "e_timeout", method) end)
end)
function QuickApp:refreshStatus() for _, r in pairs(self.robots) do r:poll(0) r:loadRooms() r:loadRoutines() r:loadCare() end end

-- State for others ---------------------------------------------------------
function QuickApp:snapshot()
  local list = {}
  for _, duid in ipairs(self.order) do list[#list + 1] = self.robots[duid]:snapshot() end
  return { version = RR.VERSION, demo = self.demo == true, connected = self.page == "main", selected = self.robots[self.selected] and self.robots[self.selected].name or nil, robots = json.util.InitArray(list) }
end
-- getState(myId, "myMethod"): calls back myMethod(json)
function QuickApp:getState(id, method) if tonumber(id) and type(method) == "string" then fibaro.call(tonumber(id), method, json.encode(self:snapshot())) end end
-- subscribe(myId, "myMethod"): from now on myMethod(event, json) is called on every event. Survives restarts.
function QuickApp:subscribe(id, method)
  id = math.tointeger(tonumber(id))
  if not id or id == self.id or type(method) ~= "string" or not method:match("^[%a_][%w_]*$") then return self:warning("subscribe: needs a device id and a method name") end
  self.subs[tostring(id)] = method
  self:internalStorageSet("subs", self.subs)
  fibaro.call(id, method, "state", json.encode(self:snapshot()))
end
function QuickApp:unsubscribe(id)
  self.subs[tostring(math.tointeger(tonumber(id)) or id)] = nil
  self:internalStorageSet("subs", self.subs)
end
function QuickApp:notify(event, data)
  if not next(self.subs or {}) then return end
  local text, gone = json.encode(data), nil
  for id, method in pairs(self.subs) do
    if api.get("/devices/" .. id) then fibaro.call(tonumber(id), method, event, text) else gone = id end
  end
  if gone then self:unsubscribe(gone) end
end

-- Scene events --------------------------------------------------------------
RR.EVENTS = { started = "Roborock started cleaning", finished = "Roborock finished and is back in the dock", paused = "Roborock was paused", problem = "Roborock needs help", lowbattery = "Roborock battery is at 20% or less" }
function QuickApp:ensureEvents()
  for name, text in pairs(RR.EVENTS) do
    local full = "Roborock_" .. name
    if not api.get("/customEvents/" .. full) then api.post("/customEvents", { name = full, userDescription = text }) end
  end
end
function QuickApp:emit(name, r)
  self:debug("event:", name, r.name)
  if self.events then fibaro.emitCustomEvent("Roborock_" .. name) end
  self:notify(name, r:snapshot())
end
-- Derives events from a status change
function QuickApp:track(r, prev)
  local s = r.st
  if prev.act == "connecting" or prev.act == "offline" then r.job = RR.JOB[s.act] end -- no false alarms after a restart
  if RR.CLEANING[s.act] and not r.job then r.job = true self:emit("started", r) end
  if s.act == "paused" and prev.act ~= "paused" and prev.act ~= "connecting" then self:emit("paused", r) end
  if r.job and RR.DOCKED[s.act] and (s.inCleaning or 0) == 0 then r.job = nil self:emit("finished", r) end
  local bad, was = (s.error or 0) > 0 or (s.dockError or 0) > 0, (prev.error or 0) > 0 or (prev.dockError or 0) > 0
  if bad and not was then self:emit("problem", r) end
  if s.battery and prev.battery and s.battery <= 20 and prev.battery > 20 then self:emit("lowbattery", r) end
end
