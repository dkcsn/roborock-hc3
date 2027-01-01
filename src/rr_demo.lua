-- rr_demo.lua — simulated robot. Speaks the same RPC vocabulary as a real one, so every screen and command can be tried without hardware.
RR = RR or {}
RR.demo = {}
local NAMES = { en = { "Kitchen", "Living room", "Bedroom", "Bathroom", "Hallway", "Morning round", "After dinner" }, da = { "Køkken", "Stue", "Soveværelse", "Badeværelse", "Entré", "Morgenrunde", "Efter aftensmad" },
  sv = { "Kök", "Vardagsrum", "Sovrum", "Badrum", "Hall", "Morgonrunda", "Efter middagen" }, no = { "Kjøkken", "Stue", "Soverom", "Bad", "Gang", "Morgenrunde", "Etter middag" },
  de = { "Küche", "Wohnzimmer", "Schlafzimmer", "Bad", "Flur", "Morgenrunde", "Nach dem Essen" }, pl = { "Kuchnia", "Salon", "Sypialnia", "Łazienka", "Korytarz", "Poranna runda", "Po kolacji" } }

function RR.demo.device() return { duid = "demo", name = "Demo robot", model = "roborock.vacuum.demo", product = "Roborock", key = string.rep("0", 16) } end

function RR.demo.io(lang)
  local n = NAMES[lang] or NAMES.en
  local M = { state = 100, battery = 100, area = 0, secs = 0, segs = {}, all = { 16, 17, 18, 19, 20 }, since = os.time(), inc = 0, err = 0, dry = 0, motor = { fan_power = 102, water_box_mode = 235, mop_mode = 300 },
    used = { main_brush_work_time = 420000, side_brush_work_time = 500000, filter_work_time = 180000, sensor_dirty_time = 92000 }, log = {} }
  local function go(state) M.state, M.since = state, os.time() end
  local function start(segs) M.segs, M.area, M.secs, M.inc, M.dry, M.last = segs, 0, 0, #segs == #M.all and 1 or 3, 0, os.time() go(#segs == #M.all and 5 or 18) end
  local function tick() -- advances with the clock: about 20 s per room
    local now = os.time()
    local t = now - M.since
    if M.state == 5 or M.state == 18 then
      local dt = now - (M.last or now)
      M.last, M.secs, M.area = now, M.secs + dt * 20, M.area + dt * 450000
      M.battery = math.max(20, M.battery - dt * 0.2)
      if M.secs >= #M.segs * 400 then M.inc = 0 go(6) end
    elseif M.state == 6 and t >= 8 then go(23)
    elseif M.state == 23 and t >= 10 then M.dry = now + 900 go(8)
    elseif M.state == 22 and t >= 8 then go(8)
    elseif M.state == 8 then
      M.battery = math.min(100, M.battery + 0.5 * (now - (M.last or now)))
    end
    M.last = now
  end
  local H = {}
  function H.get_status()
    tick()
    local cleaning = M.state == 5 or M.state == 18
    return { { state = M.state, battery = math.floor(M.battery), clean_time = M.secs, clean_area = M.area, error_code = M.err, in_cleaning = M.inc, fan_power = M.motor.fan_power, water_box_mode = M.motor.water_box_mode,
      mop_mode = M.motor.mop_mode, dry_status = M.dry > os.time() and 1 or 0, rdt = math.max(0, M.dry - os.time()), dock_error_status = 0, dock_type = 14, map_status = 3,
      clean_percent = #M.segs > 0 and M.inc > 0 and math.min(99, M.secs * 100 // (#M.segs * 400) | 0) or 0, cleaning_info = cleaning and { segment_id = M.segs[math.min(#M.segs, M.secs // 400 + 1 | 0)] } or nil } }
  end
  function H.get_room_mapping() return { { 16, "1" }, { 17, "2" }, { 18, "3" }, { 19, "4" }, { 20, "5" } } end
  function H.get_consumable() return { M.used } end
  function H.get_clean_summary() return { clean_time = 612000, clean_area = 9840000000, clean_count = 214 } end
  function H.set_clean_motor_mode(p) M.motor = p[1] end
  function H.set_clean_repeat_times() end
  function H.app_start() if M.state == 10 then M.last = os.time() go(5) else start(M.all) end end
  function H.app_segment_clean(p) start(p[1].segments) end
  function H.resume_segment_clean() M.last = os.time() go(18) end
  H.resume_zoned_clean = H.resume_segment_clean
  function H.app_zoned_clean() start({ 17 }) M.inc = 2 end
  function H.app_pause() go(10) end
  function H.app_stop() M.inc = 0 go(3) end
  function H.app_charge() M.inc = 0 go(6) end
  function H.app_goto_target() go(3) end
  function H.app_start_collect_dust() go(22) end
  function H.app_start_wash() go(23) end
  function H.app_set_dryer_status(p) M.dry = p.status == 1 and os.time() + 900 or 0 end
  function H.reset_consumable(p) M.used[p[1]] = 0 end
  for _, k in ipairs({ "find_me", "change_sound_volume", "set_child_lock_status" }) do H[k] = function() end end
  return {
    sim = M,
    rpc = function(method, params, done, fail)
      setTimeout(function()
        M.log[#M.log + 1] = { method = method, params = params }
        if not H[method] then if fail then fail("rejected", "unknown_method") end return end
        local r = H[method](params)
        if done then done(r == nil and { "ok" } or r) end
      end, 150)
      return true
    end,
    rooms = function(cb) local t = {} for i = 1, 5 do t[i] = { id = i, name = n[i] } end cb(t) end,
    routines = function(cb) cb({ { id = 1, name = "⭐ " .. n[6] }, { id = 2, name = "⭐ " .. n[7] } }) end,
    runRoutine = function(id, cb) start(id == "1" and M.all or { 16, 17 }) cb(true) end
  }
end
