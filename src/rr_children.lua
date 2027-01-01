-- rr_children.lua — child devices per robot, so rooms, panels and block scenes can use the robot like any other device.
RR = RR or {}
class "RRSwitch"(QuickAppChild)
function RRSwitch:__init(d) QuickAppChild.__init(self, d) end
function RRSwitch:turnOn() self.parent:childCommand(self.id, "start") end
function RRSwitch:turnOff() self.parent:childCommand(self.id, "dock") end
function RRSwitch:toggle() if self.properties.value then self:turnOff() else self:turnOn() end end
class "RRSensor"(QuickAppChild)
function RRSensor:__init(d) QuickAppChild.__init(self, d) end

RR.CHILDREN = {
  { key = "switch", type = "com.fibaro.binarySwitch", class = RRSwitch, text = "d_switch" },
  { key = "battery", type = "com.fibaro.multilevelSensor", class = RRSensor, text = "d_battery", unit = "%" },
  { key = "problem", type = "com.fibaro.binarySensor", class = RRSensor, text = "d_problem" },
  { key = "care", type = "com.fibaro.multilevelSensor", class = RRSensor, text = "d_care", unit = "%" }
}
function QuickApp:loadChildren()
  self:initChildDevices({ ["com.fibaro.binarySwitch"] = RRSwitch, ["com.fibaro.multilevelSensor"] = RRSensor, ["com.fibaro.binarySensor"] = RRSensor })
  self.childMap = self:internalStorageGet("children") or {} -- { [duid] = { key = deviceId } }
  for _, keys in pairs(self.childMap) do for k, id in pairs(keys) do if not self.childDevices[id] then keys[k] = nil end end end -- removed by hand in HC3
end
-- Create what is wanted and missing, remove what was switched off. Robots that vanished from the account keep their devices.
function QuickApp:syncChildren()
  local changed = false
  for duid, r in pairs(self.robots) do
    local map = self.childMap[duid] or {}
    self.childMap[duid] = map
    for _, c in ipairs(RR.CHILDREN) do
      local want = self.wanted[c.key] == true
      if want and not map[c.key] then
        local props = { value = c.type == "com.fibaro.multilevelSensor" and 0 or false }
        if c.unit then props.unit = c.unit end
        local ok, child = pcall(function() return self:createChildDevice({ name = (r.name .. " " .. RR.t(c.text)):gsub("[/\\]", "-"), type = c.type, initialProperties = props }, c.class) end)
        if ok and child then map[c.key] = child.id changed = true else self:warning("child device:", tostring(child)) end
      elseif not want and map[c.key] then
        pcall(function() self:removeChildDevice(map[c.key]) end)
        map[c.key] = nil
        changed = true
      end
    end
    self:updateChildren(r)
  end
  if changed then self:internalStorageSet("children", self.childMap) end
end
function QuickApp:dropChildren(duid)
  for _, id in pairs(self.childMap[duid] or {}) do pcall(function() self:removeChildDevice(id) end) end
  self.childMap[duid] = nil
  self:internalStorageSet("children", self.childMap)
end
function QuickApp:updateChildren(r)
  local map, s = self.childMap[r.duid], r.st
  if not map then return end
  local function put(key, prop, v)
    local c = map[key] and self.childDevices[map[key]]
    if c and v ~= nil and c.properties[prop] ~= v then c:updateProperty(prop, v) end
  end
  local off = s.act == "offline"
  if not off and s.act ~= "connecting" then put("switch", "value", RR.JOB[s.act] == true and s.act ~= "paused") end
  put("switch", "log", RR.t("a_" .. s.act))
  put("battery", "value", s.battery)
  put("care", "value", r.careLow)
  if not off and r.full then
    put("problem", "value", (s.error or 0) > 0 or (s.dockError or 0) > 0)
    put("problem", "log", (s.error or 0) > 0 and RR.t(RR.errorKey(s.error)) or (s.dockError or 0) > 0 and RR.t(RR.errorKey(s.dockError, true)) or "")
  end
  for _, k in ipairs({ "switch", "battery", "problem", "care" }) do put(k, "dead", off) end
end
function QuickApp:childCommand(childId, method)
  for duid, keys in pairs(self.childMap) do
    for _, id in pairs(keys) do if id == childId and self.robots[duid] then return self[method](self, duid) end end
  end
end
