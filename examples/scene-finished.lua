-- Lua scene: push message when the robot is done. Change the IDs.
-- DECLARATIONS:
-- { operator = "all", conditions = { { type = "custom-event", property = "Roborock_finished", operator = "==", value = true, isTrigger = true } } }
-- ACTIONS:
local ROBOROCK, USER = 123, 2
for _, v in ipairs(api.get("/devices/" .. ROBOROCK).properties.quickAppVariables) do
  if v.name == "state" then
    local r = json.decode(v.value).robots[1]
    if r then fibaro.alert("push", { USER }, r.name .. ": " .. tostring(r.area) .. " m², " .. tostring(r.battery) .. "%") end
  end
end
