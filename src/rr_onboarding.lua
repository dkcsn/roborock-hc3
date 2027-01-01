-- rr_onboarding.lua — welcome -> e-mail -> code on the keypad -> ready. No typing in variables unless the address is unknown to HC3.
RR = RR or {}
local K = RR.cloud

function QuickApp:clientId()
  local id = self:internalStorageGet("clientId")
  if type(id) ~= "string" or id == "" then
    id = RR.crypto.b64(RR.crypto.md5(os.time() .. ":" .. math.random(0, 0x7fffffff) .. ":" .. self.id))
    self:internalStorageSet("clientId", id, true)
  end
  return id
end
-- Addresses already known to this HC3, plus the "email" variable
function QuickApp:emailOptions()
  local out, seen = {}, {}
  local function add(e)
    e = K.trim(e)
    if e:match("^[^ @]+@[^ @]+%.[^ @]+$") and not seen[e:lower()] then seen[e:lower()] = true out[#out + 1] = { type = "option", text = e, value = e } end
  end
  add(self:getVariable("email"))
  for _, u in ipairs(api.get("/users") or {}) do add(u.email) end
  return out
end
function QuickApp:showWelcome(err)
  self.page, self.code, self.pending = "welcome", "", nil
  local o = self:emailOptions()
  if not self.email and #o > 0 then self.email = o[1].value end
  self.emails = o
  if (self.properties.log or "") ~= "" then self:updateProperty("log", "") end
  self:say(err and RR.t(err) or RR.t("email_hint"), err ~= nil)
  self:render()
end
function QuickApp:uiEmail(e) self.email = e.values[1] self:render() end
function QuickApp:uiRegion(e) self.region = e.values[1] self:render() end
function QuickApp:uiSendCode()
  if self.working then return end
  if not self.email then return self:say(RR.t("email_hint"), true) end
  local wait = 60 - (os.time() - (self.codeAt or 0)) -- Roborock blocks accounts that ask too often
  if wait > 0 then return self:say(RR.t("e_wait", wait), true) end
  self.working = true
  self:say(RR.t("sending"))
  local email, id = self.email, self:clientId()
  local function fail(e, c) self.working = nil self:say(RR.t(e, c or "?"), true) end
  K.findRegion(email, self.region, id, function(base, e)
    if not base then return fail(e) end
    K.sendCode(base, email, id, function(ok, e2, c)
      if not ok then return fail(e2, c) end
      self.working, self.codeAt = nil, os.time()
      self.pending = { email = email, base = base }
      self:internalStorageSet("pending", { email = email, base = base, at = self.codeAt }, true)
      self.page, self.code = "code", ""
      self:say("")
      self:render()
    end)
  end)
end
function QuickApp:uiKey(e)
  if self.page ~= "code" or self.working then return end
  local k = tostring(e.elementName):match("^key(.+)$")
  if k == "Del" then self.code = self.code:sub(1, -2)
  elseif k == "Ok" then return self:submitCode()
  elseif #self.code < 6 then self.code = self.code .. k end
  self:render()
  if k ~= "Del" and #self.code == 6 then self:submitCode() end
end
function QuickApp:uiBack() self:internalStorageSet("pending", {}, true) self:showWelcome() end
function QuickApp:submitCode()
  if self.working or not self.pending or #self.code < 4 then return end
  self.working = true
  self:say(RR.t("signing_in"))
  local p = self.pending
  K.login(p.base, p.email, self.code, self:clientId(), function(session, e, c)
    self.working = nil
    if not session then self.code = "" self:say(RR.t(e, c or "?"), true) return self:render() end
    self:internalStorageSet("session", session, true)
    self:internalStorageSet("pending", {}, true)
    self.pending, self.code = nil, ""
    self:openSession(session, true)
  end)
end
-- For scripts: fibaro.call(id, "enterCode", "123456")
function QuickApp:enterCode(code) if self.page == "code" then self.code = tostring(code or ""):gsub("%D", ""):sub(1, 6) self:render() self:submitCode() end end
