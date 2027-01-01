-- Lua scene: clean the kitchen and living room every day at 10:00. Change the device ID.
-- DECLARATIONS:
-- { operator = "all", conditions = { { type = "date", property = "cron", operator = "match", value = { "0", "10", "*", "*", "*", "*" }, isTrigger = true } } }
-- ACTIONS:
local ROBOROCK = 123
fibaro.call(ROBOROCK, "setMode", "both")
fibaro.call(ROBOROCK, "cleanRooms", "Kitchen,Living room", 1)
