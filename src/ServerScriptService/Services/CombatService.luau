--!strict
--[[
	CombatService — melee (копьё) по BuildingPiece.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)

local CombatService = {}
CombatService.__index = CombatService

local BuildingServiceRef: any = nil
local InventoryServiceRef: any = nil

function CombatService:SetDeps(buildingService: any, inventoryService: any)
	BuildingServiceRef = buildingService
	InventoryServiceRef = inventoryService
end

function CombatService:MeleeAttack(player: Player, targetPieceId: string?): (boolean, string?)
	if not InventoryServiceRef then
		return false, "No inventory"
	end
	local itemId = InventoryServiceRef:GetEquippedItemId(player)
	if itemId ~= "spear" then
		return false, "Equip spear"
	end
	local def = ItemsConfig.Items.spear
	local damage = (def and def.damage) or 25
	local range = (def and def.range) or 8

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return false, "No character"
	end

	if targetPieceId and BuildingServiceRef then
		local state = BuildingServiceRef:GetPieceState(targetPieceId)
		if state then
			local d = (state.cframe.Position - hrp.Position).Magnitude
			if d > range + 4 then
				return false, "Too far"
			end
		end
		local ok = BuildingServiceRef:DamagePiece(targetPieceId, damage)
		if ok then
			print(string.format("[Combat] %s spear hit piece %s for %d", player.Name, targetPieceId:sub(1, 8), damage))
			return true, nil
		end
		return false, "Piece gone"
	end

	local closestId: string? = nil
	local closestDist = range
	for _, model in CollectionService:GetTagged("BuildingPiece") do
		local primary = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
		if primary then
			local d = (primary.Position - hrp.Position).Magnitude
			if d < closestDist then
				closestDist = d
				closestId = model:GetAttribute("PieceId")
			end
		end
	end
	if closestId and BuildingServiceRef then
		BuildingServiceRef:DamagePiece(closestId, damage)
		print(string.format("[Combat] %s spear hit nearby piece %s for %d", player.Name, closestId:sub(1, 8), damage))
		return true, nil
	end
	return false, "No target"
end

function CombatService:Init()
	print("[CombatService] Ready (spear)")
end

return CombatService
