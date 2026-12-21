--!strict
--[[
	CombatService v0.5 — spear with soft/hard side mult + durability.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)
local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)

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
	local baseDamage = (def and def.damage) or 25
	local range = (def and def.range) or 8

	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return false, "No character"
	end

	local function hitPiece(pieceId: string): boolean
		if not BuildingServiceRef then return false end
		local state = BuildingServiceRef:GetPieceState(pieceId)
		if not state then return false end
		if (state.cframe.Position - hrp.Position).Magnitude > range + 6 then
			return false
		end
		-- soft side: player facing the soft (LookVector) side of wall
		local softSide = true
		local toPlayer = (hrp.Position - state.cframe.Position)
		local look = state.cframe.LookVector
		-- if player is more on the -Look side, treat as hard (outer)
		if toPlayer:Dot(look) < 0 then
			softSide = false
		end
		local mult = BuildingConfig.GetDamageMult(state.grade or "Twig", softSide)
		local dmg = math.max(0.5, baseDamage * mult)
		BuildingServiceRef:DamagePiece(pieceId, dmg)
		-- durability
		if InventoryServiceRef.DamageEquipped then
			InventoryServiceRef:DamageEquipped(player, def.durabilityLoss or 2)
		end
		print(string.format("[Combat] %s spear %s dmg=%.1f (%s) grade=%s", player.Name, pieceId:sub(1, 8), dmg, softSide and "soft" or "hard", tostring(state.grade)))
		return true
	end

	if targetPieceId and hitPiece(targetPieceId) then
		return true, nil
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
	if closestId and hitPiece(closestId) then
		return true, nil
	end
	return false, "No target"
end

function CombatService:Init()
	print("[CombatService] Ready v0.5 (soft/hard spear)")
end

return CombatService
