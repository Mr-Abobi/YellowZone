--!strict
--[[
	Точка входа сервера. Подключает сервисы.
	Позже здесь будет Knit.Start().
]]

local BuildingService = require(script.BuildingService)
local ResourceService = require(script.ResourceService)

BuildingService:Init()
ResourceService:Init()

print("[YellowZone] Server services started")
