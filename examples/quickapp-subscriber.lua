--%%name:Roborock listener
--%%type:com.fibaro.genericDevice
-- QuickApp: gets told about everything the robot does. Change the device ID.
local ROBOROCK = 123
function QuickApp:onInit() fibaro.call(ROBOROCK, "subscribe", self.id, "onRoborock") end
function QuickApp:onRoborock(event, text)
  local data = json.decode(text)
  if event == "problem" then self:warning(data.name, "needs help, error", data.error, data.dockError)
  elseif event == "finished" then self:debug(data.name, "finished:", data.area, "m²") end
end
