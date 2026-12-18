--!strict
--[[
	InventoryService — серверный инвентарь + хотбар.
	Стартовый кит при первом появлении персонажа.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)

local InventoryService = {}
InventoryService.__index = InventoryService

export type Slot = { id: string, amount: number }
export type InvData = {
	bag: { Slot? }, -- 1..BagSize
	hotbar: { Slot? }, -- 1..HotbarSize
	equippedHotbarIndex: number?, -- 1..6
}

local inventories: { [number]: InvData } = {} -- userId -> data

local function emptyBag(): { Slot? }
	local t = table.create(ItemsConfig.BagSize)
	return t
end

local function emptyHotbar(): { Slot? }
	local t = table.create(ItemsConfig.HotbarSize)
	return t
end

local function findStack(list: { Slot? }, itemId: string): number?
	for i, slot in list do
		if slot and slot.id == itemId then
			local maxStack = (ItemsConfig.Items[itemId] and ItemsConfig.Items[itemId].stack) or 1
			if slot.amount < maxStack then
				return i
			end
		end
	end
	return nil
end

local function findEmpty(list: { Slot? }): number?
	for i = 1, #list do
		if list[i] == nil then
			return i
		end
	end
	-- если table.create не заполнил nil-ами до размера
	for i = 1, (list == inventories[0] and 0 or 99) do
		if list[i] == nil and i <= ItemsConfig.BagSize then
			return i
		end
	end
	for i = 1, ItemsConfig.BagSize do
		if list[i] == nil then
			return i
		end
	end
	return nil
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

function InventoryService:Add(player: Player, itemId: string, amount: number): boolean
	if not ItemsConfig.Items[itemId] then
		warn("[Inventory] Unknown item", itemId)
		return false
	end
	local data = self:Get(player)
	local maxStack = ItemsConfig.Items[itemId].stack or 1
	local left = amount

	local function fillList(list: { Slot? })
		while left > 0 do
			local idx = findStack(list, itemId)
			if idx then
				local slot = list[idx] :: Slot
				local space = maxStack - slot.amount
				local add = math.min(space, left)
				slot.amount += add
				left -= add
			else
				local empty = nil
				for i = 1, (list == data.hotbar and ItemsConfig.HotbarSize or ItemsConfig.BagSize) do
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

	fillList(data.hotbar)
	fillList(data.bag)
	self:Sync(player)
	return left == 0
end

function InventoryService:Remove(player: Player, itemId: string, amount: number): boolean
	if self:Count(player, itemId) < amount then
		return false
	end
	local data = self:Get(player)
	local left = amount

	local function takeFrom(list: { Slot? })
		for i = #list, 1, -1 do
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

	takeFrom(data.bag)
	takeFrom(data.hotbar)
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

function InventoryService:GiveStarterKit(player: Player)
	local data = self:Get(player)
	-- инструменты сразу в хотбар
	data.hotbar[1] = { id = "building_plan", amount = 1 }
	data.hotbar[2] = { id = "hammer", amount = 1 }
	data.hotbar[3] = { id = "spear", amount = 1 }
	data.hotbar[4] = { id = "rock", amount = 1 }
	data.equippedHotbarIndex = 1
	-- ресурсы в сумку
	self:Add(player, "wood", 2000)
	self:Add(player, "stone", 1000)
	self:Add(player, "metal_frag", 500)
	self:Sync(player)
	print("[Inventory] Starter kit given to", player.Name)
end

function InventoryService:Sync(player: Player)
	local data = self:Get(player)
	local remote = ReplicatedStorage:FindFirstChild("Remotes")
		and ReplicatedStorage.Remotes:FindFirstChild("InventorySync")
	if remote and remote:IsA("RemoteEvent") then
		-- сериализуем без дыр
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

	print("[InventoryService] Ready")
end

return InventoryService
