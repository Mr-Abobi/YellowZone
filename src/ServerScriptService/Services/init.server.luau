--!strict
--[[
	Серверный bootstrap v0.3: Remotes + сервисы.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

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
local MoveSlot = ensureRemote("MoveSlot")
local Interact = ensureRemote("Interact")
local InteractResult = ensureRemote("InteractResult")
local StorageSync = ensureRemote("StorageSync")
local StorageMove = ensureRemote("StorageMove")
local DeployItem = ensureRemote("DeployItem")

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

-- Deploy from bag item (furnace/workbench/crate/ladder)
DeployItem.OnServerEvent:Connect(function(player: Player, itemId: any, cframe: any)
	if typeof(itemId) ~= "string" or typeof(cframe) ~= "CFrame" then return end
	if not canAct(player, 0.2) then return end
	local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)
	local def = ItemsConfig.Items[itemId]
	if not def or not def.deployPiece then
		warn("[Deploy] not deployable", itemId)
		return
	end
	if InventoryService:Count(player, itemId) < 1 then
		warn("[Deploy] no item in inv")
		return
	end
	-- consume 1 then place (PlacePiece takes placeCost resources — for deployables we already "own" the item)
	-- For v0.3: item represents the built object → place without resource cost, just remove item
	if not InventoryService:Remove(player, itemId, 1) then
		return
	end
	-- temporarily skip cost by placing with a zero-cost override path:
	-- PlacePiece always takes cost. Workaround: Add cost back if take fails after remove...
	-- Better: place with free flag. Patch: give resources equal to cost then place.
	local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)
	local pieceDef = BuildingConfig.Pieces[def.deployPiece]
	local cost = pieceDef and (pieceDef.placeCost or pieceDef.placeCostTwig) or {}
	for rid, amt in cost do
		InventoryService:Add(player, rid, amt, true)
	end
	local ok, err = BuildingService:PlacePiece(player, def.deployPiece, cframe, false)
	if not ok then
		-- refund item
		InventoryService:Add(player, itemId, 1, true)
		-- remove the temp resources if place failed before take... PlacePiece takes them
		warn("[Deploy]", player.Name, err)
	end
end)

UpgradePiece.OnServerEvent:Connect(function(player: Player, pieceInstanceId: any)
	if typeof(pieceInstanceId) ~= "string" then return end
	if not canAct(player, 0.2) then return end
	local eq = InventoryService:GetEquippedItemId(player)
	if eq ~= "hammer" then
		warn("[Upgrade] need hammer equipped, got", eq)
		return
	end
	local ok, err = BuildingService:UpgradePiece(player, pieceInstanceId)
	if not ok then
		warn("[Upgrade]", player.Name, err)
	end
end)

DemolishPiece.OnServerEvent:Connect(function(player: Player, pieceInstanceId: any)
	if typeof(pieceInstanceId) ~= "string" then return end
	if not canAct(player, 0.25) then return end
	-- FIX: только с молотком
	local eq = InventoryService:GetEquippedItemId(player)
	if eq ~= "hammer" then
		warn("[Demolish] need hammer equipped, got", eq)
		return
	end
	local ok, err = BuildingService:DemolishPiece(player, pieceInstanceId)
	if not ok then
		warn("[Demolish]", player.Name, err)
	end
end)

MeleeAttack.OnServerEvent:Connect(function(player: Player, pieceInstanceId: any)
	if not canAct(player, 0.35) then return end
	local id = if typeof(pieceInstanceId) == "string" then pieceInstanceId else nil
	local ok, err = CombatService:MeleeAttack(player, id)
	if not ok and err then
		-- print miss reason once in a while
	end
end)

EquipHotbar.OnServerEvent:Connect(function(player: Player, index: any)
	if typeof(index) ~= "number" then return end
	InventoryService:SetEquipped(player, index)
end)

MoveSlot.OnServerEvent:Connect(function(player: Player, fromC: any, fromI: any, toC: any, toI: any)
	if typeof(fromC) ~= "string" or typeof(toC) ~= "string" then return end
	if typeof(fromI) ~= "number" or typeof(toI) ~= "number" then return end
	if not canAct(player, 0.05) then return end
	InventoryService:MoveSlot(player, fromC, fromI, toC, toI)
end)

-- Interact: open furnace / workbench / crate menu
Interact.OnServerEvent:Connect(function(player: Player, pieceInstanceId: any)
	if typeof(pieceInstanceId) ~= "string" then return end
	if not canAct(player, 0.2) then return end
	local state = BuildingService:GetPieceState(pieceInstanceId)
	if not state or not state.interactable then
		return
	end
	local pos = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not pos then return end
	local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)
	if ((pos :: BasePart).Position - state.cframe.Position).Magnitude > BuildingConfig.Rules.InteractDistance then
		return
	end

	local payload: any = {
		pieceId = pieceInstanceId,
		kind = state.pieceId,
		title = state.interactText or state.pieceId,
		workbenchLevel = state.workbenchLevel,
		storageSlots = state.storageSlots,
	}
	if state.storageSlots then
		local st = BuildingService:GetStorage(pieceInstanceId) or {}
		local slots = {}
		for i = 1, state.storageSlots do
			slots[i] = st[i]
		end
		payload.storage = slots
	end
	InteractResult:FireClient(player, payload)
end)

-- Move between player inv and crate/furnace storage
-- from: "bag"|"hotbar"|"storage", to: same; storage needs pieceId
StorageMove.OnServerEvent:Connect(function(
	player: Player,
	pieceInstanceId: any,
	fromC: any,
	fromI: any,
	toC: any,
	toI: any
)
	if typeof(pieceInstanceId) ~= "string" then return end
	if typeof(fromC) ~= "string" or typeof(toC) ~= "string" then return end
	if typeof(fromI) ~= "number" or typeof(toI) ~= "number" then return end
	if not canAct(player, 0.05) then return end

	local state = BuildingService:GetPieceState(pieceInstanceId)
	if not state or not state.storageSlots then return end
	local storage = BuildingService:GetStorage(pieceInstanceId)
	if not storage then return end

	local data = InventoryService:Get(player)

	local function getSlot(container: string, index: number): ({ id: string, amount: number }?)
		if container == "bag" then
			return data.bag[index]
		elseif container == "hotbar" then
			return data.hotbar[index]
		elseif container == "storage" then
			return storage[index]
		end
		return nil
	end

	local function setSlot(container: string, index: number, slot: { id: string, amount: number }?)
		if container == "bag" then
			data.bag[index] = slot
		elseif container == "hotbar" then
			data.hotbar[index] = slot
		elseif container == "storage" then
			BuildingService:SetStorageSlot(pieceInstanceId, index, slot)
		end
	end

	local src = getSlot(fromC, fromI)
	if not src then return end
	local dst = getSlot(toC, toI)

	if not dst then
		setSlot(toC, toI, src)
		setSlot(fromC, fromI, nil)
	elseif dst.id == src.id then
		local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)
		local maxStack = (ItemsConfig.Items[src.id] and ItemsConfig.Items[src.id].stack) or 1
		local space = maxStack - dst.amount
		if space <= 0 then
			setSlot(fromC, fromI, dst)
			setSlot(toC, toI, src)
		else
			local move = math.min(space, src.amount)
			dst.amount += move
			src.amount -= move
			if src.amount <= 0 then
				setSlot(fromC, fromI, nil)
			end
		end
	else
		setSlot(fromC, fromI, dst)
		setSlot(toC, toI, src)
	end

	InventoryService:Sync(player)
	local st = BuildingService:GetStorage(pieceInstanceId) or {}
	local slots = {}
	for i = 1, state.storageSlots do
		slots[i] = st[i]
	end
	StorageSync:FireClient(player, pieceInstanceId, slots)
end)

print("[YellowZone] Server v0.3 started — edge-snap, inv DnD, furnace/workbench/crate")
