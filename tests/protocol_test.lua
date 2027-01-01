-- Login, signing, frames and commands against a simulated Roborock cloud and MQTT broker. No network, no account.
local realInit = QuickApp.onInit
local t = require("flua-test").new()
local C, L = RR.crypto, RR.link
local KEY = "0123456789abcdef"
local seen, sent, subs = {}, {}, {}
local listeners
local state = { state = 8, battery = 77, error_code = 0, in_cleaning = 0, clean_area = 12500000, clean_time = 720, map_status = 3, fan_power = 102, water_box_mode = 235, mop_mode = 300 }

local RR_ = { u = "USR", s = "SEC", h = "HKEY", k = "KKEY" }
local function hawkOk(req, path)
  local a = req.headers.Authorization or req.headers.authorization or ""
  local id, s, ts, nonce, mac = a:match('^Hawk id="(.-)",s="(.-)",ts="(.-)",nonce="(.-)",mac="(.-)"$')
  if not id then return false end
  return mac == C.b64(C.hmac(RR_.h, table.concat({ id, s, nonce, ts, C.md5hex(path), "", "" }, ":")))
end
-- fake broker
local function fakeMqtt()
  local on = {}
  local c = {}
  function c:addEventListener(n, fn) on[n] = fn end
  function c:subscribe(topic, o) subs[#subs + 1] = topic setTimeout(function() o.callback(0) end, 10) return 1 end
  function c:disconnect() end
  function c:publish(topic, frame, o)
    local protocol, plain = L.decode(frame, KEY)
    local outer = json.decode(plain)
    local inner = json.decode(outer.dps["101"])
    sent[#sent + 1] = { topic = topic, protocol = protocol, inner = inner, raw = outer.dps["101"] }
    local m, res = inner.method, { "ok" }
    if m == "get_status" then res = { state } elseif m == "get_room_mapping" then res = { { 16, "111" }, { 17, "222" } } elseif m == "get_consumable" then res = { { main_brush_work_time = 540000 } }
    elseif m == "app_segment_clean" then state.state, state.in_cleaning = 18, 3 end
    local reply = json.encode({ t = os.time(), dps = { ["102"] = json.encode({ id = inner.id, result = res }) } })
    setTimeout(function() on.message({ topic = subs[1], payload = L.encode(reply, KEY, os.time(), 1, 2, 102) }) end, 10)
    return 1
  end
  setTimeout(function() on.connected({ returnCode = 0 }) end, 10)
  return c, on
end
local function wait(cond, what, next_, n)
  n = n or 0
  if cond() then t:expect(true, what) return next_() end
  if n > 100 then t:expect(false, what .. " (timeout)") return t:finish() end
  setTimeout(function() wait(cond, what, next_, n + 1) end, 100)
end
function QuickApp:onInit()
  for _, v in ipairs({ -- made with Python's hashlib and hmac
    { "", "d41d8cd98f00b204e9800998ecf8427e", "8bb990c40a7d61cb97597a942125025be50ac8beb74436e3735b98893a7f6620" },
    { "x", "9dd4e461268c8034f5c8564e155c67a6", "c38edc8815c8489f64738978f44008f8596345545f0baa68ef6fcf5c53e57189" },
    { string.rep("æøå", 30), "2789fd6d536f5ee6e6c3e9f31baa083d", "3ba7c2d6b718ec07540de0104aa6472fe704c455c603d954127a709af3fd0703" }
  }) do
    t:assert_eq(C.md5hex(v[1]), v[2], "md5")
    t:assert_eq(C.hex(C.hmac("k", v[1])), v[3], "hmac-sha256")
  end
  t:assert_eq(C.hex(L.encode("hello", KEY, 0x12345678, 42, 11)), "312e300000002a0000000b1234567800650010d75a8ab0beaee5f58806f74791f3e4c1b48fa737", "known frame")
  for n = 1, 70, 7 do
    local _, back = L.decode(L.encode(string.rep("q", n), KEY, 0x12345678, n, 11), KEY)
    t:assert_eq(#back, n, "frame round trip, length " .. n)
  end
  local damaged = L.encode("hello", KEY, 1, 1, 1):gsub(".$", function(c) return string.char(c:byte() ~ 1) end)
  t:expect(not pcall(L.decode, damaged, KEY), "damaged frame refused")
  t:expect(not RR.cloud.trusted("https://evil.com/.roborock.com") and not RR.cloud.trusted("http://euiot.roborock.com") and RR.cloud.trusted("https://api-eu.roborock.com"), "host check")

  local http = net.HTTPServer()
  local base
  http:listen(0, function(req)
    local p = req.url:gsub("^http://[^/]+", "")
    seen[#seen + 1] = req.method .. " " .. p
    local function J(x) return { status = 200, body = json.encode(x) } end
    if p:find("^/none") then return J({ code = 200, data = { url = base } }) end
    if p:find("^/gone") then return { status = 404, body = "" } end
    if p:find("getUrlByEmail") then return J({ code = 200, data = { country = "DK", countrycode = "45", url = base } }) end
    if p:find("sendEmailCode") then return J({ code = 200 }) end
    if p:find("loginWithCode") then if not p:find("verifycode=123456", 1, true) then return J({ code = 2018 }) end return J({ code = 200, data = { token = "TOK", rriot = { u = RR_.u, s = RR_.s, h = RR_.h, k = RR_.k, r = { a = base, m = "ssl://mqtt.test:8883" } } } }) end
    if p:find("getHomeDetail") then return J({ code = 200, data = { rrHomeId = 4711 } }) end
    if not hawkOk(req, p) then return { status = 401, body = "{}" } end
    if p == "/v2/user/homes/4711" then return J({ success = true, result = { products = { { id = "p", model = "roborock.vacuum.test", name = "Test robot" }, { id = "w", model = "roborock.wm.a102" } }, devices = { { duid = "D1", name = "Robo", productId = "p", localKey = KEY, pv = "1.0", online = true }, { duid = "W", name = "Zeo", productId = "w", localKey = KEY, pv = "A01" } } } }) end
    if p == "/user/homes/4711/rooms" then return J({ success = true, result = { { id = 111, name = "Køkken" }, { id = 222, name = "Stue" } } }) end
    if p == "/user/scene/device/D1" then return J({ success = true, result = { { id = 9, name = "Alt" } } }) end
    if p == "/user/scene/9/execute" then return J({ success = true }) end
    return J({ success = false })
  end)
  base = "http://127.0.0.1:" .. math.floor(http.port)
  RR.testHost = base
  RR.cloud.REGIONS.eu = base
  mqtt.Client.connect = function(uri, o)
    t:assert_eq(uri .. ":" .. math.floor(o.port), "mqtts://mqtt.test:8883", "broker")
    t:assert_eq(o.username, "4d9a9e8a", "mqtt user")
    t:assert_eq(o.password, "e6e95db8b3fc4653", "mqtt password")
    local c c, listeners = fakeMqtt()
    return c
  end
  -- region lookup: unknown account, endpoint removed, no network
  local real = RR.cloud.REGIONS
  local function region(path, want, err, next_)
    RR.cloud.REGIONS = { eu = path, us = path, cn = path, ru = path }
    RR.cloud.findRegion("x@example.com", "auto", "c", function(b, e) t:assert_eq({ b or false, e or false }, { want and path or false, err or false }, "region lookup " .. tostring(err)) RR.cloud.REGIONS = real next_() end)
  end
  region(base .. "/none", false, "e_noacc", function() region(base .. "/gone", true, nil, function() region("http://127.0.0.1:9", false, "e_net", function() self:onboard(realInit, listeners) end) end) end)
end
function QuickApp:onboard(realInit)
  self:setVariable("email", "user+test@example.com")
  realInit(self)
  self:uiSendCode()
  wait(function() return self.page == "code" end, "code page", function()
    t:expect(seen[#seen]:find("username=user%2Btest%40example.com", 1, true), "e-mail encoded")
    self:uiSendCode()
    t:expect(self.view["msg.text"]:find("%d+ s"), "no second code within a minute")
    for d in ("111111"):gmatch(".") do self:uiKey({ elementName = "key" .. d }) end
    wait(function() return not self.working and self.code == "" end, "wrong code rejected", function()
      t:assert_eq(self.page, "code", "stays on code page")
      for d in ("123456"):gmatch(".") do self:uiKey({ elementName = "key" .. d }) end
      wait(function() local r = self.robots.D1 return r and r.full and #r.roomList == 2 and #r.routineList == 1 and r.care end, "signed in and robot read over MQTT", function()
        local r = self.robots.D1
        t:assert_eq(#self.order, 1, "washer is not treated as a vacuum")
        t:assert_eq(subs[1], "rr/m/o/USR/" .. "4d9a9e8a" .. "/D1", "reply topic")
        t:assert_eq(sent[1].topic, "rr/m/i/USR/" .. "4d9a9e8a" .. "/D1", "command topic")
        t:assert_eq(sent[1].protocol, 101, "protocol 101")
        t:expect(sent[1].raw:find('"params":[]', 1, true) and #sent[1].inner.security.nonce == 32 and #sent[1].inner.security.endpoint == 8, "rpc envelope")
        t:assert_eq({ r.st.battery, r.st.area, r.st.minutes, r.st.act, r.care.main_brush_work_time.pct }, { 77, 12.5, 12, "charging", 50 }, "status decoded")
        local from = #sent
        self:cleanRooms("stue")
        wait(function() return r.st.act == "cleaning" end, "room cleaning confirmed", function()
          local m = {}
          for i = from + 1, #sent do if sent[i].inner.method ~= "get_status" then m[#m + 1] = sent[i].inner end end
          t:assert_eq({ m[1].method, m[1].params }, { "set_clean_motor_mode", { { fan_power = 102, water_box_mode = 235, mop_mode = 300 } } }, "motor settings first")
          t:assert_eq({ m[2].method, m[2].params }, { "app_segment_clean", { { segments = { 17 }, ["repeat"] = 1 } } }, "then the room command")
          t:assert_eq(self:internalStorageGet("session").rr.k, "KKEY", "session stored")
          t:expect(not self:getVariable("state"):find("KKEY", 1, true) and not self:getVariable("state"):find(KEY, 1, true), "no secrets in public state")
          listeners.error()
          t:assert_eq(self.link.connected, false, "drop noticed")
          local before = #sent
          wait(function() return #sent > before end, "reconnects by itself", function()
            self:runRoutine("alt")
            wait(function() for _, x in ipairs(seen) do if x == "POST /user/scene/9/execute" then return true end end end, "routine executed", function() t:finish() end)
          end)
        end)
      end)
    end)
  end)
end
