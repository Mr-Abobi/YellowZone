--!strict
--[[
	InventoryService v0.3 — bag + hotbar, drag-drop MoveSlot, deployables в bag.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)

local InventoryService = {}
InventoryService.__index = InventoryService

export type Slot = { id: string, amount: number }
export type InvData = {
	bag: { Slot? },
	hotbar: { Slot? },
	equippedHotbarIndex: number?,
}

local inventories: { [number]: InvData } = {}

local function emptyBag(): { Slot? }
	return table.create(ItemsConfig.BagSize)
end

local function emptyHotbar(): { Slot? }
	return table.create(ItemsConfig.HotbarSize)
end

function InventoryService:Get(player: Player): InvData
	local data = inventories[player.UserId]
	if not data then
		data = {
			bag = emptyBag(),
			hotbar = emptyHotbar(),
			equippedHotbarIndex = 1,
		}
		inventories[player.UserId] = data
	end
	return data
end

function InventoryService:Count(player: Player, itemId: string): number
	local data = self:Get(player)
	local total = 0
	for _, slot in data.bag do
		if slot and slot.id == itemId then
			total += slot.amount
		end
	end
	for _, slot in data.hotbar do
		if slot and slot.id == itemId then
			total += slot.amount
		end
	end
	return total
end

function InventoryService:Has(player: Player, cost: { [string]: number }): boolean
	for itemId, amount in cost do
		if self:Count(player, itemId) < amount then
			return false
		end
	end
	return true
end

local function listSize(list: { Slot? }, isHotbar: boolean): number
	return if isHotbar then ItemsConfig.HotbarSize else ItemsConfig.BagSize
end

function InventoryService:Add(player: Player, itemId: string, amount: number, preferBag: boolean?): boolean
	if not ItemsConfig.Items[itemId] then
		warn("[Inventory] Unknown item", itemId)
		return false
	end
	local data = self:Get(player)
	local maxStack = ItemsConfig.Items[itemId].stack or 1
	local left = amount
	local prefer = preferBag ~= false -- default bag first for resources/deployables

	local function fillList(list: { Slot? }, size: number)
		while left > 0 do
			local idx: number? = nil
			for i = 1, size do
				local slot = list[i]
				if slot and slot.id == itemId and slot.amount < maxStack then
					idx = i
					break
				end
			end
			if idx then
				local slot = list[idx] :: Slot
				local space = maxStack - slot.amount
				local add = math.min(space, left)
				slot.amount += add
				left -= add
			else
				local empty: number? = nil
				for i = 1, size do
					if list[i] == nil then
						empty = i
						break
					end
				end
				if not empty then
					break
				end
				local add = math.min(maxStack, left)
				list[empty] = { id = itemId, amount = add }
				left -= add
			end
		end
	end

	if prefer then
		fillList(data.bag, ItemsConfig.BagSize)
		fillList(data.hotbar, ItemsConfig.HotbarSize)
	else
		fillList(data.hotbar, ItemsConfig.HotbarSize)
		fillList(data.bag, ItemsConfig.BagSize)
	end
	self:Sync(player)
	return left == 0
end

function InventoryService:Remove(player: Player, itemId: string, amount: number): boolean
	if self:Count(player, itemId) < amount then
		return false
	end
	local data = self:Get(player)
	local left = amount

	local function takeFrom(list: { Slot? }, size: number)
		for i = size, 1, -1 do
			local slot = list[i]
			if slot and slot.id == itemId and left > 0 then
				local take = math.min(slot.amount, left)
				slot.amount -= take
				left -= take
				if slot.amount <= 0 then
					list[i] = nil
				end
			end
		end
	end

	takeFrom(data.bag, ItemsConfig.BagSize)
	takeFrom(data.hotbar, ItemsConfig.HotbarSize)
	self:Sync(player)
	return left == 0
end

function InventoryService:TakeCost(player: Player, cost: { [string]: number }): boolean
	if not self:Has(player, cost) then
		return false
	end
	for itemId, amount in cost do
		self:Remove(player, itemId, amount)
	end
	return true
end

function InventoryService:GetEquippedItemId(player: Player): string?
	local data = self:Get(player)
	local idx = data.equippedHotbarIndex
	if not idx then
		return nil
	end
	local slot = data.hotbar[idx]
	return slot and slot.id or nil
end

function InventoryService:SetEquipped(player: Player, index: number)
	local data = self:Get(player)
	if index >= 1 and index <= ItemsConfig.HotbarSize then
		data.equippedHotbarIndex = index
		self:Sync(player)
	end
end

-- Drag-drop: move between bag/hotbar (and external crate via separate remotes)
-- fromContainer / toContainer: "bag" | "hotbar"
function InventoryService:MoveSlot(
	player: Player,
	fromContainer: string,
	fromIndex: number,
	toContainer: string,
	toIndex: number
): boolean
	local data = self:Get(player)
	local fromList = if fromContainer == "hotbar" then data.hotbar else data.bag
	local toList = if toContainer == "hotbar" then data.hotbar else data.bag
	local fromSize = if fromContainer == "hotbar" then ItemsConfig.HotbarSize else ItemsConfig.BagSize
	local toSize = if toContainer == "hotbar" then ItemsConfig.HotbarSize else ItemsConfig.BagSize

	if fromIndex < 1 or fromIndex > fromSize or toIndex < 1 or toIndex > toSize then
		return false
	end

	local src = fromList[fromIndex]
	if not src then
		return false
	end

	local dst = toList[toIndex]
	if not dst then
		-- empty target: move
		toList[toIndex] = src
		fromList[fromIndex] = nil
	elseif dst.id == src.id then
		-- stack
		local maxStack = (ItemsConfig.Items[src.id] and ItemsConfig.Items[src.id].stack) or 1
		local space = maxStack - dst.amount
		if space <= 0 then
			-- swap
			fromList[fromIndex] = dst
			toList[toIndex] = src
		else
			local move = math.min(space, src.amount)
			dst.amount += move
			src.amount -= move
			if src.amount <= 0 then
				fromList[fromIndex] = nil
			end
		end
	else
		-- swap different items
		fromList[fromIndex] = dst
		toList[toIndex] = src
	end

	self:Sync(player)
	return true
end

function InventoryService:GiveStarterKit(player: Player)
	local data = self:Get(player)
	-- clear
	data.bag = emptyBag()
	data.hotbar = emptyHotbar()
	data.equippedHotbarIndex = 1

	local hb = 1
	for _, entry in ItemsConfig.StarterKit do
		local to = entry.to or "bag"
		if to == "hotbar" and hb <= ItemsConfig.HotbarSize then
			data.hotbar[hb] = { id = entry.id, amount = entry.amount }
			hb += 1
		else
			self:Add(player, entry.id, entry.amount, true)
		end
	end
	-- Add already syncs; ensure equip
	data.equippedHotbarIndex = 1
	self:Sync(player)
	print("[Inventory] Starter kit given to", player.Name)
end

function InventoryService:Sync(player: Player)
	local data = self:Get(player)
	local remote = ReplicatedStorage:FindFirstChild("Remotes")
		and ReplicatedStorage.Remotes:FindFirstChild("InventorySync")
	if remote and remote:IsA("RemoteEvent") then
		local bag = {}
		local hotbar = {}
		for i = 1, ItemsConfig.BagSize do
			bag[i] = data.bag[i]
		end
		for i = 1, ItemsConfig.HotbarSize do
			hotbar[i] = data.hotbar[i]
		end
		remote:FireClient(player, {
			bag = bag,
			hotbar = hotbar,
			equippedHotbarIndex = data.equippedHotbarIndex,
		})
	end
end

function InventoryService:Init()
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			task.wait(0.5)
			if self:Count(player, "hammer") == 0 and self:Count(player, "building_plan") == 0 then
				self:GiveStarterKit(player)
			else
				self:Sync(player)
			end
		end)
		if player.Character then
			task.defer(function()
				self:GiveStarterKit(player)
			end)
		end
	end)

	for _, player in Players:GetPlayers() do
		task.defer(function()
			self:GiveStarterKit(player)
		end)
	end

	print("[InventoryService] Ready v0.3")
end

return InventoryService
