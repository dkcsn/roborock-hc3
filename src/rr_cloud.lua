-- rr_cloud.lua — Roborock account API: region lookup, e-mail code login, signed home/room/routine calls.
RR = RR or {}
local K = {}
RR.cloud = K
local C = RR.crypto

K.REGIONS = { eu = "https://euiot.roborock.com", us = "https://usiot.roborock.com", cn = "https://cniot.roborock.com", ru = "https://ruiot.roborock.com" }
K.ORDER = { "eu", "us", "cn", "ru" }

local function trim(s) return (tostring(s or ""):match("^[ \t\r\n]*(.-)[ \t\r\n]*$")) end
K.trim = trim
local function enc(s) return (tostring(s):gsub("[^A-Za-z0-9%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end)) end

-- Credentials are only ever sent to Roborock hosts over TLS. (RR.testHost exists for the offline tests.)
function K.trusted(url)
  if type(url) ~= "string" then return false end
  if RR.testHost and url:find(RR.testHost, 1, true) == 1 then return true end
  return url:match("^https://[%w%.%-]+%.roborock%.com/?$") ~= nil
end

local function request(method, url, headers, cb)
  net.HTTPClient({ timeout = 15000 }):request(url, {
    options = { method = method, headers = headers, data = method == "POST" and "" or nil },
    success = function(r)
      local ok, x = pcall(json.decode, r.data or "")
      cb(ok and type(x) == "table" and x or nil, r.status)
    end,
    error = function() cb(nil, 0) end
  })
end

local function errKey(x, status)
  if not x then return status == 0 and "e_net" or "e_other", status end
  local c = tonumber(x.code) or tonumber(x.status) or status
  local map = { [9002] = "e_rate", [2008] = "e_noacc", [3039] = "e_noacc", [2003] = "e_email", [2018] = "e_code", [3006] = "e_agree", [3009] = "e_agree", [3030] = "e_region", [2010] = "e_auth" }
  return map[c] or "e_other", c
end

-- cb(base) or cb(nil, errKey)
function K.findRegion(email, region, clientId, cb)
  if K.REGIONS[region] then return cb(K.REGIONS[region]) end
  local i, answers, reached = 0, 0, false
  local function nextOne()
    i = i + 1
    local r = K.ORDER[i]
    if not r then
      if answers > 0 then return cb(nil, "e_noacc") end
      -- Roborock marks this lookup as deprecated. If it is gone, use Europe; other regions can be picked by hand.
      if reached then return cb(K.REGIONS.eu) end
      return cb(nil, "e_net")
    end
    request("POST", K.REGIONS[r] .. "/api/v1/getUrlByEmail?email=" .. enc(email) .. "&needtwostepauth=false", { header_clientid = clientId }, function(x, status)
      if status ~= 0 then reached = true end
      if x and x.code == 200 then answers = answers + 1 end
      local d = x and x.code == 200 and type(x.data) == "table" and x.data or nil
      if d and (d.country or d.countrycode) and K.trusted(d.url) then cb((d.url:gsub("/$", ""))) else nextOne() end
    end)
  end
  nextOne()
end

function K.sendCode(base, email, clientId, cb)
  request("POST", base .. "/api/v1/sendEmailCode?username=" .. enc(email) .. "&type=auth", { header_clientid = clientId }, function(x, status)
    if x and x.code == 200 then cb(true) else cb(false, errKey(x, status)) end
  end)
end

-- cb(session) or cb(nil, errKey, code)
function K.login(base, email, code, clientId, cb)
  request("POST", base .. "/api/v1/loginWithCode?username=" .. enc(email) .. "&verifycode=" .. enc(code) .. "&verifycodetype=AUTH_EMAIL_CODE", { header_clientid = clientId }, function(x, status)
    local d = x and x.code == 200 and x.data
    if type(d) ~= "table" or type(d.rriot) ~= "table" or type(d.token) ~= "string" then return cb(nil, errKey(x, status)) end
    request("GET", base .. "/api/v1/getHomeDetail", { header_clientid = clientId, Authorization = d.token }, function(h, hs)
      local home = h and h.code == 200 and type(h.data) == "table" and h.data.rrHomeId
      if not home then return cb(nil, errKey(h, hs)) end
      local s = { email = email, base = base, homeId = string.format("%.0f", home), rr = d.rriot }
      if not K.validSession(s) then return cb(nil, "e_other", "session") end
      cb(s)
    end)
  end)
end

function K.validSession(s)
  local rr = type(s) == "table" and s.rr
  return type(rr) == "table" and type(rr.u) == "string" and type(rr.s) == "string" and type(rr.h) == "string" and type(rr.k) == "string"
    and type(rr.r) == "table" and K.trusted(rr.r.a) and type(rr.r.m) == "string" and s.homeId ~= nil
end

-- Hawk-signed call. cb(result) or cb(nil, errKey, code)
function K.signed(session, method, path, cb)
  local rr = session.rr
  local ts, nonce = tostring(os.time()), string.format("%08x", math.random(0, 0x7fffffff))
  local mac = C.b64(C.hmac(rr.h, table.concat({ rr.u, rr.s, nonce, ts, C.md5hex(path), "", "" }, ":")))
  local auth = string.format('Hawk id="%s",s="%s",ts="%s",nonce="%s",mac="%s"', rr.u, rr.s, ts, nonce, mac)
  request(method, (rr.r.a:gsub("/$", "")) .. path, { Authorization = auth }, function(x, status)
    if x and x.success then cb(x.result == nil and true or x.result)
    elseif status == 401 then cb(nil, "e_auth", status)
    else cb(nil, errKey(x, status)) end
  end)
end

-- cb(list of {duid,name,model,key,online,pv,supported,shared})
function K.devices(session, cb)
  local function fetch(version, last)
    K.signed(session, "GET", "/" .. version .. "/user/homes/" .. session.homeId, function(res, e, c)
      if type(res) ~= "table" then
        if last then return cb(last) end
        return cb(nil, e, c)
      end
      local products, out, usable = {}, {}, 0
      for _, p in ipairs(res.products or {}) do products[p.id] = p end
      for n, list in ipairs({ res.devices or {}, res.receivedDevices or {} }) do
        for _, d in ipairs(list) do
          local p = products[d.productId] or {}
          local model = tostring(p.model or "?")
          local pv = tostring(d.pv or "1.0")
          local ok = type(d.duid) == "string" and type(d.localKey) == "string" and #d.localKey == 16 and pv == "1.0" and model:find("vacuum", 1, true) ~= nil
          if ok then usable = usable + 1 end
          out[#out + 1] = { duid = d.duid, name = trim((tostring(d.name or "Roborock"):gsub("%c", " "))), model = model, product = p.name, key = d.localKey, online = d.online, pv = pv, supported = ok, shared = n == 2 }
        end
      end
      -- Newer devices are only listed by the v3 endpoint.
      if usable == 0 and version == "v2" then return fetch("v3", out) end
      cb(out)
    end)
  end
  fetch("v2")
end

function K.rooms(session, duid, shared, cb)
  K.signed(session, "GET", shared and ("/user/deviceshare/query/" .. duid .. "/rooms") or ("/user/homes/" .. session.homeId .. "/rooms"), cb)
end
function K.shadow(session, duid, cb) K.signed(session, "GET", "/devices/" .. duid .. "/shadow", cb) end
function K.routines(session, duid, cb) K.signed(session, "GET", "/user/scene/device/" .. duid, cb) end
function K.runRoutine(session, id, cb) K.signed(session, "POST", "/user/scene/" .. id .. "/execute", cb) end
