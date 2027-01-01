-- rr_robot.lua — one robot: status model, rooms, routines, cleaning commands. Transport-agnostic (MQTT or demo).
RR = RR or {}
local Robot = {}
Robot.__index = Robot
RR.Robot = Robot

RR.FAN = { quiet = 101, balanced = 102, turbo = 103, max = 104, maxplus = 108 }
RR.ROUTE = { fast = 304, standard = 300, deep = 301, deepplus = 303 }
RR.WATER = { low = 201, medium = 202, high = 203 }
RR.WATER_SLIDER = { low = 5, medium = 15, high = 25 } -- added to 220 on robots with a water slider
RR.MODES = { vacuum = true, mop = true, both = true }
RR.LIFE = { main_brush_work_time = 300, side_brush_work_time = 200, filter_work_time = 150, sensor_dirty_time = 30 } -- hours

-- state code -> activity
local ACT = { [1] = "starting", [2] = "ready", [3] = "ready", [4] = "remote", [5] = "cleaning", [6] = "returning", [7] = "remote", [8] = "charging", [9] = "chargeerr", [10] = "paused",
  [11] = "cleaning", [12] = "error", [13] = "off", [14] = "updating", [15] = "returning", [16] = "goto", [17] = "cleaning", [18] = "cleaning", [22] = "emptying", [23] = "washing", [25] = "washing",
  [26] = "gowash", [28] = "remote", [29] = "mapping", [32] = "goto", [33] = "attaching", [34] = "attaching", [100] = "charged", [101] = "offline", [103] = "locked", [202] = "drying",
  [6301] = "mopping", [6302] = "cleaning", [6303] = "mopping", [6304] = "mopping", [6305] = "cleaning", [6306] = "mopping", [6307] = "mopping", [6308] = "cleaning", [6309] = "mopping", [6310] = "gowash" }
RR.CLEANING = { starting = true, cleaning = true, mopping = true, mapping = true }
RR.JOB = { starting = true, cleaning = true, mopping = true, mapping = true, gowash = true, washing = true, emptying = true, paused = true, attaching = true }
RR.DOCKED = { charging = true, charged = true, drying = true }

-- error code -> text key
local ERR = { [1] = "lidar", [2] = "bumper", [3] = "wheels", [4] = "cliff", [5] = "brush", [6] = "side", [7] = "wheels", [8] = "trapped", [9] = "bin", [10] = "filter", [12] = "battery", [13] = "charge", [14] = "battery",
  [16] = "tilt", [17] = "side", [18] = "internal", [19] = "charge", [21] = "bumper", [22] = "dock", [23] = "dock", [24] = "zone", [27] = "mop", [28] = "zone", [29] = "filter", [30] = "zone", [31] = "zone", [32] = "internal",
  [34] = "dustdock", [35] = "dustdock", [36] = "mop", [37] = "mop", [38] = "clean", [39] = "dirty", [41] = "clean", [45] = "mop", [54] = "mop", [59] = "wheels", [60] = "wheels", [61] = "lidar", [62] = "filter", [67] = "arm", [68] = "arm",
  [69] = "arm", [70] = "arm", [71] = "arm", [76] = "mop", [79] = "mop", [85] = "mop", [95] = "mop", [98] = "lidar" }
local DOCKERR = { [32] = "bin", [33] = "dustdock", [34] = "dustdock", [35] = "dustdock", [38] = "clean", [39] = "dirty", [42] = "dock", [44] = "dirty", [46] = "bin", [53] = "dirty" }
function RR.errorKey(code, dock) return "err_" .. ((dock and DOCKERR or ERR)[code] or "unknown") end

-- d: {duid,name,model,key,shared}; io: {rpc,shadow,rooms,routines,runRoutine}; on: {status(robot,prev), info(robot)}
function Robot.new(d, io, on)
  return setmetatable({ duid = d.duid, name = d.name, model = d.model, product = d.product, dev = d, io = io, on = on, st = { act = "connecting" }, roomList = {}, routineList = {}, fastUntil = 0,
    set = { mode = "both", fan = "balanced", water = "medium", route = "standard", passes = 1 } }, Robot)
end

local function num(v) if v == true then return 1 elseif v == false then return 0 end return tonumber(v) end
local function first(r) return type(r) == "table" and (r[1] ~= nil and r[1] or r) or nil end
local function acked(r) if type(r) == "table" then r = r[1] end return type(r) == "string" and r:lower() == "ok" end

function Robot:apply(s, partial)
  local prev, n = self.st, {}
  if partial then for k, v in pairs(prev) do n[k] = v end end
  n.state = num(s.state) or prev.state
  n.battery = num(s.battery) or prev.battery
  if not partial then
    local live = type(s.cleaning_info) == "table" and s.cleaning_info or {}
    n.fan = num(live.fan_power) or num(s.fan_power)
    n.water = num(live.water_box_status) or num(s.water_box_mode)
    n.route = num(live.mop_mode) or num(s.mop_mode)
    n.segment = num(live.segment_id)
    n.area = num(s.clean_area) and math.floor(num(s.clean_area) / 100000 + 0.5) / 10
    n.minutes = num(s.clean_time) and num(s.clean_time) // 60 | 0
    n.percent = num(s.clean_percent)
    n.error, n.dockError = num(s.error_code) or 0, num(s.dock_error_status) or 0
    n.drying = num(s.dry_status) == 1
    n.dryMinutes = n.drying and num(s.rdt) and math.ceil(num(s.rdt) / 60) or nil
    n.inCleaning = num(s.in_cleaning) or 0
    n.returning = num(s.in_returning) == 1
    n.dock = num(s.dock_type)
    n.map = s.map_status
    n.waterShort = num(s.water_shortage_status) == 1
    if n.water and n.water >= 221 and n.water <= 250 then self.slider = true end
    self.full = true
  end
  if n.segment and n.segment > 0 then n.room = self:roomName(n.segment) end
  n.act = ACT[n.state] or "other"
  if n.act == "charging" and n.battery == 100 then n.act = "charged" end
  if n.drying and (n.act == "charging" or n.act == "charged" or n.act == "ready") then n.act = "drying" end
  if (n.error or 0) > 0 and not RR.CLEANING[n.act] then n.act = "error" end
  self.st, self.online = n, true
  if prev.map ~= nil and n.map ~= nil and prev.map ~= n.map then self:loadRooms() end
  self.on.status(self, prev)
end

function Robot:offline()
  local prev = self.st
  if prev.act == "offline" then return end
  self.online = false
  self.st = { act = "offline", battery = prev.battery, state = prev.state }
  self.on.status(self, prev)
end

local function dig(v, out, depth) -- the cloud "shadow" nests dps 121/122 at varying depth
  if type(v) ~= "table" or depth > 8 then return out end
  for k, x in pairs(v) do
    if tostring(k) == "121" and tonumber(x) then out.state = tonumber(x) elseif tostring(k) == "122" and tonumber(x) then out.battery = tonumber(x) end
    dig(x, out, depth + 1)
  end
  return out
end
function Robot:refresh(cb)
  self.io.rpc("get_status", nil, function(r)
    local s = first(r)
    if type(s) == "table" and num(s.state) then self.misses = 0 self:apply(s) end
    if cb then cb(true) end
  end, function(why)
    self.misses = (self.misses or 0) + 1
    if self.io.shadow then
      self.io.shadow(function(r)
        local s = dig(r, {}, 0)
        if s.state then self:apply(s, true) elseif self.misses >= 3 then self:offline() end
      end)
    elseif self.misses >= 3 then self:offline() end
    if cb then cb(false, why) end
  end)
end
function Robot:interval()
  local a = self.st.act
  if os.time() < self.fastUntil then return 5 end
  if RR.JOB[a] and a ~= "paused" or a == "returning" or a == "goto" then return 15 end
  if a == "drying" or a == "offline" or a == "connecting" then return 60 end
  if a == "charged" or a == "charging" then return 180 end
  return 90
end
-- Self-scheduling poll; a newer call replaces the pending one.
function Robot:poll(delay)
  if self.timer then clearTimeout(self.timer) end
  if self.stopped then return end
  self.timer = setTimeout(function()
    self.timer = nil
    self:refresh()
    self:poll()
  end, (delay or self:interval()) * 1000)
end
function Robot:fast() self.fastUntil = os.time() + 60 self:poll(2) end
function Robot:stop() self.stopped = true if self.timer then clearTimeout(self.timer) self.timer = nil end end

-- Rooms and routines -------------------------------------------------------
function Robot:roomName(id) for _, r in ipairs(self.roomList) do if r.id == id then return r.name end end end
function Robot:loadRooms()
  self.io.rooms(function(cloud)
    local names = {}
    for _, r in ipairs(type(cloud) == "table" and cloud or {}) do
      if type(r) == "table" and (r.id or r.roomId) and type(r.name) == "string" then
        local id = r.id or r.roomId
        names[type(id) == "number" and string.format("%.0f", id) or tostring(id)] = r.name
      end
    end
    self.io.rpc("get_room_mapping", nil, function(m)
      if type(m) ~= "table" then return end
      if #m >= 2 and type(m[1]) ~= "table" then m = { m } end
      local list, seen = {}, {}
      for _, p in ipairs(m) do
        local id = type(p) == "table" and tonumber(p[1])
        if id and not seen[id] then
          seen[id] = true
          local cid = type(p[2]) == "number" and string.format("%.0f", p[2]) or tostring(p[2])
          list[#list + 1] = { id = math.floor(id), name = names[cid] or ("#" .. math.floor(id)) }
        end
      end
      table.sort(list, function(a, b) return a.name < b.name end)
      self.roomList = list
      self.on.info(self)
    end)
  end)
end
function Robot:loadRoutines()
  self.io.routines(function(r)
    if type(r) ~= "table" then return end
    local list = {}
    for _, s in ipairs(r) do
      local id = type(s.id) == "number" and string.format("%.0f", s.id) or tostring(s.id or "")
      if id:match("^%d+$") and type(s.name) == "string" then list[#list + 1] = { id = id, name = s.name } end
    end
    self.routineList = list
    self.on.info(self)
  end)
end
function Robot:loadCare()
  self.io.rpc("get_consumable", nil, function(r)
    local c = first(r)
    if type(c) ~= "table" then return end
    local care, low = {}, nil
    for k, hours in pairs(RR.LIFE) do
      local sec = tonumber(c[k])
      if sec and sec >= 0 then
        local pct = math.max(0, math.min(100, math.floor((1 - sec / (hours * 3600)) * 100 + 0.5)))
        care[k] = { pct = pct, left = math.max(0, math.floor(hours - sec / 3600 + 0.5)) }
        if not low or pct < low then low = pct end
      end
    end
    self.care, self.careLow = care, low
    self.on.info(self)
  end)
  self.io.rpc("get_clean_summary", nil, function(r)
    if type(r) ~= "table" then return end
    local t, a, n = tonumber(r.clean_time or r[1]), tonumber(r.clean_area or r[2]), tonumber(r.clean_count or r[3])
    if t and a and n then self.total = { hours = t // 3600 | 0, area = a // 1000000 | 0, count = n | 0 } self.on.info(self) end
  end)
end

-- Name / id list -> segment ids. Accepts "Kitchen,Bath", "16,17", {"Kitchen",17}.
function Robot:findRooms(sel)
  if type(sel) ~= "table" then
    local t = {}
    for p in tostring(sel or ""):gmatch("[^,;]+") do t[#t + 1] = p end
    sel = t
  end
  local ids, used = {}, {}
  for _, want in ipairs(sel) do
    local w, hit = RR.cloud.trim(want), nil
    for _, r in ipairs(self.roomList) do if r.name:lower() == w:lower() or tonumber(w) == r.id then hit = r.id break end end
    if not hit then return nil, w end
    if not used[hit] then used[hit] = true ids[#ids + 1] = hit end
  end
  return ids
end

-- Commands -----------------------------------------------------------------
-- Every command ends in done(true) or done(false, errorKey, detail).
function Robot:send(method, params, done)
  done = done or function() end
  self.io.rpc(method, params, function(r)
    if acked(r) then self:fast() done(true) else done(false, "e_rejected", method) end
  end, function(why, detail)
    done(false, why == "rejected" and "e_rejected" or why == "timeout" and "e_timeout" or "e_offline", detail or method)
  end)
end
function Robot:waterCode(level)
  if type(level) == "number" then return 220 + level end
  if self.slider then return 220 + RR.WATER_SLIDER[level] end
  return RR.WATER[level]
end
function Robot:motor()
  local s = self.set
  local route = s.route
  if s.mode == "vacuum" and (route == "deep" or route == "deepplus") then route = "standard" end
  return { fan_power = s.mode == "mop" and 105 or RR.FAN[s.fan], water_box_mode = s.mode == "vacuum" and 200 or self:waterCode(s.water), mop_mode = RR.ROUTE[route] }
end
-- Suction, water and route in one command; models without it get the older separate commands.
function Robot:applyMotor(done)
  local m = self:motor()
  self:send("set_clean_motor_mode", { m }, function(ok, e, d)
    if ok or e ~= "e_rejected" then return done(ok, e, d) end
    self:send("set_custom_mode", { m.fan_power }, function(ok2, e2, d2)
      if not ok2 then return done(false, e2, d2) end
      self:send("set_water_box_custom_mode", { m.water_box_mode }, function(ok3, e3, d3)
        if ok3 or e3 == "e_rejected" and self.set.mode ~= "mop" then done(true) else done(false, e3, d3) end
      end)
    end)
  end)
end
-- rooms: nil = whole home, else list of segment ids
function Robot:clean(rooms, done)
  if self.busy then return done(false, "e_busy") end
  if RR.JOB[self.st.act] or self.st.act == "updating" or self.st.act == "locked" then return done(false, "e_working") end
  if rooms and #rooms == 0 then return done(false, "e_norooms") end
  local token = {}
  self.busy = token
  local function finish(...) if self.busy == token then self.busy = nil end done(...) end
  local passes = self.set.passes
  self:applyMotor(function(ok, e, d)
    if not ok then return finish(false, e, d) end
    if rooms then return self:send("app_segment_clean", { { segments = rooms, ["repeat"] = passes } }, finish) end
    self:send("set_clean_repeat_times", { ["repeat"] = passes }, function(ok2, e2, d2)
      if not ok2 and (passes > 1 or e2 ~= "e_rejected") then return finish(false, e2, d2) end
      self:send("app_start", nil, finish)
    end)
  end)
end
function Robot:resume(done)
  local m = ({ [1] = "app_start", [2] = "resume_zoned_clean", [3] = "resume_segment_clean", [4] = "app_resume_build_map" })[self.st.inCleaning] or self.st.returning and "app_charge"
  if self.st.state ~= 10 or not m then return done(false, "e_notpaused") end
  self:send(m, nil, done)
end
function Robot:runRoutine(want, done)
  for _, r in ipairs(self.routineList) do
    if r.id == tostring(want) or r.name:lower() == tostring(want):lower() then
      return self.io.runRoutine(r.id, function(res, e, c) if res then self:fast() done(true) else done(false, e, c) end end)
    end
  end
  done(false, "e_noroutine", tostring(want))
end

function Robot:snapshot()
  local s, rooms, routines, care = self.st, {}, {}, {}
  for i, r in ipairs(self.roomList) do rooms[i] = { id = r.id, name = r.name } end
  for i, r in ipairs(self.routineList) do routines[i] = r.name end
  for k, c in pairs(self.care or {}) do care[k:gsub("_work_time", ""):gsub("_dirty_time", "")] = c.pct end
  return { id = self.duid, name = self.name, model = self.model, online = self.online == true, activity = s.act, state = s.state, cleaning = RR.CLEANING[s.act] == true, docked = RR.DOCKED[s.act] == true,
    battery = s.battery, error = s.error or 0, dockError = s.dockError or 0, room = s.room, area = s.area, minutes = s.minutes, progress = s.percent, drying = s.drying == true, dryMinutes = s.dryMinutes,
    rooms = json.util.InitArray(rooms), routines = json.util.InitArray(routines), maintenance = next(care) and care or nil }
end
