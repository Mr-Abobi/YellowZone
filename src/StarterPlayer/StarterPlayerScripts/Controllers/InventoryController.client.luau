--!strict
--[[
	InventoryController — UI инвентаря на клавишу I, хотбар 1-6.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- отключаем дефолтный backpack
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local invOpen = false
local data = {
	bag = {},
	hotbar = {},
	equippedHotbarIndex = 1,
}

local screenGui: ScreenGui
local bagFrame: Frame
local hotbarFrame: Frame
local equipBind: BindableEvent

local function ensureBind()
	local b = ReplicatedStorage:FindFirstChild("EquippedItemChanged")
	if not b then
		b = Instance.new("BindableEvent")
		b.Name = "EquippedItemChanged"
		b.Parent = ReplicatedStorage
	end
	equipBind = b :: BindableEvent
end

local function itemLabel(slot: any): string
	if not slot then return "" end
	local def = ItemsConfig.Items[slot.id]
	local name = def and def.displayName or slot.id
	if slot.amount > 1 then
		return name .. " x" .. tostring(slot.amount)
	end
	return name
end

local function refreshUI()
	if not bagFrame or not hotbarFrame then return end

	for i = 1, ItemsConfig.BagSize do
		local cell = bagFrame:FindFirstChild("Slot" .. i) :: TextButton?
		if cell then
			local slot = data.bag[i]
			cell.Text = itemLabel(slot)
			cell.BackgroundColor3 = slot and Color3.fromRGB(50, 55, 65) or Color3.fromRGB(30, 32, 38)
		end
	end

	for i = 1, ItemsConfig.HotbarSize do
		local cell = hotbarFrame:FindFirstChild("Slot" .. i) :: TextButton?
		if cell then
			local slot = data.hotbar[i]
			local equipped = data.equippedHotbarIndex == i
			cell.Text = tostring(i) .. "\n" .. itemLabel(slot)
			cell.BackgroundColor3 = equipped and Color3.fromRGB(70, 120, 80)
				or (slot and Color3.fromRGB(50, 55, 65) or Color3.fromRGB(30, 32, 38))
		end
	end

	local slot = data.hotbar[data.equippedHotbarIndex or 1]
	local itemId = slot and slot.id or nil
	if equipBind then
		equipBind:Fire(itemId)
	end
end

local function buildUI()
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "YellowZoneInventory"
	screenGui.ResetOnSpawn = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	-- Hotbar always visible
	hotbarFrame = Instance.new("Frame")
	hotbarFrame.Name = "Hotbar"
	hotbarFrame.AnchorPoint = Vector2.new(0.5, 1)
	hotbarFrame.Position = UDim2.new(0.5, 0, 1, -20)
	hotbarFrame.Size = UDim2.fromOffset(ItemsConfig.HotbarSize * 64 + 10, 70)
	hotbarFrame.BackgroundColor3 = Color3.fromRGB(20, 22, 28)
	hotbarFrame.BackgroundTransparency = 0.3
	hotbarFrame.BorderSizePixel = 0
	hotbarFrame.Parent = screenGui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = hotbarFrame

	for i = 1, ItemsConfig.HotbarSize do
		local btn = Instance.new("TextButton")
		btn.Name = "Slot" .. i
		btn.Size = UDim2.fromOffset(60, 60)
		btn.BackgroundColor3 = Color3.fromRGB(30, 32, 38)
		btn.TextColor3 = Color3.new(1, 1, 1)
		btn.TextSize = 11
		btn.Font = Enum.Font.Gotham
		btn.Text = tostring(i)
		btn.Parent = hotbarFrame
		local idx = i
		btn.MouseButton1Click:Connect(function()
			data.equippedHotbarIndex = idx
			refreshUI()
			local remote = ReplicatedStorage:FindFirstChild("Remotes")
				and ReplicatedStorage.Remotes:FindFirstChild("EquipHotbar")
			if remote then
				remote:FireServer(idx)
			end
		end)
	end

	-- Bag (toggle I)
	bagFrame = Instance.new("Frame")
	bagFrame.Name = "Bag"
	bagFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	bagFrame.Position = UDim2.fromScale(0.5, 0.45)
	bagFrame.Size = UDim2.fromOffset(420, 320)
	bagFrame.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
	bagFrame.BackgroundTransparency = 0.1
	bagFrame.BorderSizePixel = 0
	bagFrame.Visible = false
	bagFrame.Parent = screenGui

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, 0, 0, 28)
	title.BackgroundTransparency = 1
	title.Text = "Инвентарь  [I]"
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 16
	title.Parent = bagFrame

	local grid = Instance.new("Frame")
	grid.Name = "Grid"
	grid.Position = UDim2.fromOffset(10, 36)
	grid.Size = UDim2.new(1, -20, 1, -46)
	grid.BackgroundTransparency = 1
	grid.Parent = bagFrame

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(64, 64)
	gridLayout.CellPadding = UDim2.fromOffset(4, 4)
	gridLayout.Parent = grid

	for i = 1, ItemsConfig.BagSize do
		local btn = Instance.new("TextButton")
		btn.Name = "Slot" .. i
		btn.BackgroundColor3 = Color3.fromRGB(30, 32, 38)
		btn.TextColor3 = Color3.new(1, 1, 1)
		btn.TextSize = 10
		btn.Font = Enum.Font.Gotham
		btn.Text = ""
		btn.Parent = grid
	end
end

local function toggleBag()
	invOpen = not invOpen
	if bagFrame then
		bagFrame.Visible = invOpen
	end
end

local function onSync(payload: any)
	if typeof(payload) ~= "table" then return end
	data.bag = payload.bag or {}
	data.hotbar = payload.hotbar or {}
	data.equippedHotbarIndex = payload.equippedHotbarIndex or 1
	refreshUI()
end

-- Init
ensureBind()
buildUI()

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.I then
		toggleBag()
	elseif input.KeyCode == Enum.KeyCode.One then
		data.equippedHotbarIndex = 1; refreshUI()
	elseif input.KeyCode == Enum.KeyCode.Two then
		data.equippedHotbarIndex = 2; refreshUI()
	elseif input.KeyCode == Enum.KeyCode.Three then
		data.equippedHotbarIndex = 3; refreshUI()
	elseif input.KeyCode == Enum.KeyCode.Four then
		data.equippedHotbarIndex = 4; refreshUI()
	elseif input.KeyCode == Enum.KeyCode.Five then
		data.equippedHotbarIndex = 5; refreshUI()
	elseif input.KeyCode == Enum.KeyCode.Six then
		data.equippedHotbarIndex = 6; refreshUI()
	end
end)

task.spawn(function()
	local folder = ReplicatedStorage:WaitForChild("Remotes", 15)
	if folder then
		local sync = folder:WaitForChild("InventorySync", 10)
		if sync then
			sync.OnClientEvent:Connect(onSync)
		end
	end
end)

print("[InventoryController] Ready — I open bag | 1-6 equip hotbar")
