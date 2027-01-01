-- rr_mqtt.lua — Roborock "1.0" frames and the encrypted MQTT command channel.
RR = RR or {}
local L = {}
RR.link = L
local C = RR.crypto
local SALT = "TXdfu$jyZ#TZHsg4"

local function frameKey(ts, key)
  local h, o = string.format("%08x", ts), {}
  for i, p in ipairs({ 6, 7, 4, 8, 2, 3, 1, 5 }) do o[i] = h:sub(p, p) end
  return C.md5(table.concat(o) .. key .. SALT)
end
function L.encode(payload, key, ts, seq, rnd, protocol)
  local body = C.aesEncrypt(payload, frameKey(ts, key))
  local data = "1.0" .. string.pack(">I4I4I4I2I2", seq, rnd, ts, protocol or 101, #body) .. body
  return data .. string.pack(">I4", C.crc32(data))
end
-- returns protocol, plaintext, next position; raises on a damaged frame
function L.decode(data, key, pos)
  pos = pos or 1
  if data:sub(pos, pos + 2) ~= "1.0" then error("version") end
  local _, _, ts, protocol, len, at = string.unpack(">I4I4I4I2I2", data, pos + 3)
  if #data < at + len + 3 then error("length") end
  if string.unpack(">I4", data, at + len) ~= C.crc32(data:sub(pos, at + len - 1)) then error("crc") end
  return protocol, C.aesDecrypt(data:sub(at, at + len - 1), frameKey(ts, key)), at + len + 4
end

local Link = {}
Link.__index = Link
-- h: { ready=function(duid), down=function(), push=function(duid, dps), auth=function(), log=function(level,msg) }
function L.new(session, h)
  return setmetatable({ s = session, h = h, robots = {}, pending = {}, nextId = 10000 + math.random(0, 9000), backoff = 5, ready = {} }, Link)
end

function Link:topic(dir, duid)
  local rr = self.s.rr
  return "rr/m/" .. dir .. "/" .. rr.u .. "/" .. C.md5hex(rr.u .. ":" .. rr.k):sub(3, 10) .. "/" .. duid
end
function Link:add(duid, key)
  self.robots[duid] = key
  if self.connected then self:subscribe(duid) end
end

function Link:connect()
  if self.closed or self.client then return end
  local rr = self.s.rr
  local scheme, host, port = rr.r.m:match("^(%a+)://([%w%.%-]+):?(%d*)/?$")
  local secure = scheme == "ssl" or scheme == "mqtts"
  if not (secure and host:find("%.roborock%.com$")) and not RR.testHost then self.h.log("error", "MQTT: untrusted broker address") return end
  local ok, client = pcall(mqtt.Client.connect, "mqtts://" .. host, {
    port = tonumber(port) or 8883, cleanSession = true, keepAlivePeriod = 60,
    username = C.md5hex(rr.u .. ":" .. rr.k):sub(3, 10), password = C.md5hex(rr.s .. ":" .. rr.k):sub(17)
  })
  if not ok or not client then return self:lost() end
  self.client = client
  local function mine() return self.client == client end
  client:addEventListener("connected", function(e)
    if not mine() then return end
    local rc = tonumber(e and e.returnCode) or 0
    if rc ~= 0 then
      self:lost(rc == 4 or rc == 5)
      return
    end
    self.connected = true
    self.nonce = C.hex(C.hmac(rr.k, tostring(os.time()) .. ":" .. math.random(0, 0x7fffffff) .. ":" .. os.clock())):sub(1, 32)
    for duid in pairs(self.robots) do self:subscribe(duid) end
  end)
  client:addEventListener("message", function(e) if mine() then self:receive(e) end end)
  client:addEventListener("error", function() if mine() then self:lost() end end)
  client:addEventListener("closed", function() if mine() then self:lost() end end)
  setTimeout(function() if mine() and not self.connected then self:lost() end end, 20000)
end

function Link:subscribe(duid)
  local client = self.client
  pcall(function()
    client:subscribe(self:topic("o", duid), { qos = 1, callback = function(err)
      if self.client ~= client then return end
      if err ~= nil and err ~= 0 then self.h.log("warning", "MQTT: subscription refused") return self:lost() end
      self.ready[duid] = true
      self.backoff = 5
      self.h.ready(duid)
    end })
  end)
end

function Link:lost(auth)
  local client = self.client
  self.client, self.connected, self.ready = nil, false, {}
  if client then pcall(function() client:disconnect() end) end
  local p = self.pending
  self.pending = {}
  for _, r in pairs(p) do clearTimeout(r.timer) if r.fail then r.fail("offline") end end
  if self.closed then return end
  self.h.down()
  if auth then self.h.auth() return end
  local wait = self.backoff
  self.backoff = math.min(wait * 2, 300)
  setTimeout(function() self:connect() end, wait * 1000)
end
function Link:close() self.closed = true self:lost() end

function Link:receive(e)
  local duid = type(e) == "table" and tostring(e.topic or ""):match("([^/]+)$")
  local key = duid and self.robots[duid]
  if not key or type(e.payload) ~= "string" then return end
  local pos = 1
  while pos <= #e.payload do
    local ok, protocol, text, nextPos = pcall(L.decode, e.payload, key, pos)
    if not ok then return end -- maps (301) and newer framings are not for us
    pos = nextPos
    if protocol == 102 or protocol == 4 then
      local good, outer = pcall(json.decode, text)
      local dps = good and type(outer) == "table" and type(outer.dps) == "table" and outer.dps
      if dps then self:dispatch(duid, dps) end
    end
  end
end
function Link:dispatch(duid, dps)
  local reply = dps["102"]
  if reply ~= nil then
    if type(reply) == "string" then local ok, x = pcall(json.decode, reply) reply = ok and x or nil end
    local r = type(reply) == "table" and self.pending[reply.id]
    if r and r.duid == duid then
      self.pending[reply.id] = nil
      clearTimeout(r.timer)
      if reply.error ~= nil and reply.error ~= json.null then
        if r.fail then r.fail("rejected", type(reply.error) == "table" and (reply.error.message or reply.error.code) or reply.error) end
      elseif r.done then r.done(reply.result) end
    end
  end
  if dps["121"] or dps["122"] or dps["120"] then self.h.push(duid, dps) end
end

function Link:rpc(duid, method, params, done, fail)
  local function no(why) if fail then fail(why) end return false end
  if not self.ready[duid] then return no("offline") end
  self.nextId = self.nextId >= 32000 and 10001 or self.nextId + 1
  local id, ts, rr = self.nextId, os.time(), self.s.rr
  local inner = json.encode({ id = id, method = method, security = { endpoint = C.b64(C.md5(rr.k):sub(9, 14)), nonce = self.nonce } })
  inner = inner:sub(1, -2) .. ',"params":' .. (params ~= nil and json.encode(params) or "[]") .. "}"
  local payload = json.encode({ dps = { ["101"] = inner }, t = ts })
  local frame = L.encode(payload, self.robots[duid], ts, id, math.random(0, 0x7fffffff))
  local r = { duid = duid, done = done, fail = fail }
  self.pending[id] = r
  r.timer = setTimeout(function() if self.pending[id] == r then self.pending[id] = nil if fail then fail("timeout") end end end, 15000)
  local ok, res = pcall(function() return self.client:publish(self:topic("i", duid), frame, { qos = 1 }) end)
  if not ok or res == false then
    self.pending[id] = nil
    clearTimeout(r.timer)
    return no("offline")
  end
  return true
end
