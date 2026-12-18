--!strict
--[[
	Серверный bootstrap: Remotes + сервисы.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

-- Remotes folder
local remotes = ReplicatedStorage:FindFirstChild("Remotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = ReplicatedStorage
end

local function ensureRemote(name: string): RemoteEvent
	local r = remotes:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = remotes
	end
	return r :: RemoteEvent
end

local PlacePiece = ensureRemote("PlacePiece")
local UpgradePiece = ensureRemote("UpgradePiece")
local DemolishPiece = ensureRemote("DemolishPiece")
local MeleeAttack = ensureRemote("MeleeAttack")
local InventorySync = ensureRemote("InventorySync")
local EquipHotbar = ensureRemote("EquipHotbar")

local BuildingService = require(script.BuildingService)
local ResourceService = require(script.ResourceService)
local InventoryService = require(script.InventoryService)
local CombatService = require(script.CombatService)

BuildingService:SetInventoryService(InventoryService)
CombatService:SetDeps(BuildingService, InventoryService)

BuildingService:Init()
ResourceService:Init()
InventoryService:Init()
CombatService:Init()

-- Rate limit simple
local lastAction: { [number]: number } = {}
local function canAct(player: Player, cooldown: number): boolean
	local now = os.clock()
	local t = lastAction[player.UserId] or 0
	if now - t < cooldown then
		return false
	end
	lastAction[player.UserId] = now
	return true
end

PlacePiece.OnServerEvent:Connect(function(player: Player, pieceId: any, cframe: any, softSide: any)
	if typeof(pieceId) ~= "string" or typeof(cframe) ~= "CFrame" then return end
	if not canAct(player, 0.15) then return end
	local ok, err = BuildingService:PlacePiece(player, pieceId, cframe, softSide == true)
	if not ok then
		warn("[Place]", player.Name, err)
	end
end)

UpgradePiece.OnServerEvent:Connect(function(player: Player, pieceInstanceId: any)
	if typeof(pieceInstanceId) ~= "string" then return end
	if not canAct(player, 0.2) then return end
	-- требовать hammer в руках
	local eq = InventoryService:GetEquippedItemId(player)
	if eq ~= "hammer" and eq ~= "building_plan" then
		-- разрешим hammer only; building_plan не апгрейдит
		if eq ~= "hammer" then
			warn("[Upgrade] need hammer equipped")
			return
		end
	end
	local ok, err = BuildingService:UpgradePiece(player, pieceInstanceId)
	if not ok then
		warn("[Upgrade]", player.Name, err)
	end
end)

DemolishPiece.OnServerEvent:Connect(function(player: Player, pieceInstanceId: any)
	if typeof(pieceInstanceId) ~= "string" then return end
	if not canAct(player, 0.25) then return end
	local ok, err = BuildingService:DemolishPiece(player, pieceInstanceId)
	if not ok then
		warn("[Demolish]", player.Name, err)
	end
end)

MeleeAttack.OnServerEvent:Connect(function(player: Player, pieceInstanceId: any)
	if not canAct(player, 0.35) then return end
	local id = if typeof(pieceInstanceId) == "string" then pieceInstanceId else nil
	local ok, err = CombatService:MeleeAttack(player, id)
	if not ok then
		-- silent miss ok
	end
end)

EquipHotbar.OnServerEvent:Connect(function(player: Player, index: any)
	if typeof(index) ~= "number" then return end
	InventoryService:SetEquipped(player, index)
end)

print("[YellowZone] Server v0.2 started — build/inv/combat")
