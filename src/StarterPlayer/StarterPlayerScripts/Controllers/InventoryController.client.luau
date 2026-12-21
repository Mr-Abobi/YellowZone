--!strict
--[[
	InventoryController v0.4
	I opens bag (ContextAction + UIS fallback), DnD, deploy RMB, E interact
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)
local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local mouse = player:GetMouse()
local camera = Workspace.CurrentCamera

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local invOpen = false
local data = {
	bag = {} :: { any },
	hotbar = {} :: { any },
	equippedHotbarIndex = 1,
}

local screenGui: ScreenGui
local bagFrame: Frame
local bagGrid: Frame
local hotbarFrame: Frame
local equipBind: BindableEvent
local dragGhost: TextLabel? = nil
local dragFrom: { container: string, index: number }? = nil

local interactFrame: Frame? = nil
local currentInteractPieceId: string? = nil
local storageSlotsData: { any } = {}
local storageGrid: Frame? = nil

local function ensureBind()
	local b = ReplicatedStorage:FindFirstChild("EquippedItemChanged")
	if not b then
		b = Instance.new("BindableEvent")
		b.Name = "EquippedItemChanged"
		b.Parent = ReplicatedStorage
	end
	equipBind = b :: BindableEvent
end

local function getRemotes()
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then return nil end
	return {
		Sync = folder:FindFirstChild("InventorySync"),
		Equip = folder:FindFirstChild("EquipHotbar"),
		Move = folder:FindFirstChild("MoveSlot"),
		Interact = folder:FindFirstChild("Interact"),
		InteractResult = folder:FindFirstChild("InteractResult"),
		StorageSync = folder:FindFirstChild("StorageSync"),
		StorageMove = folder:FindFirstChild("StorageMove"),
		ToggleDoor = folder:FindFirstChild("ToggleDoor"),
	}
end

local function itemLabel(slot: any): string
	if not slot then return "" end
	local def = ItemsConfig.Items[slot.id]
	local name = def and def.displayName or slot.id
	if slot.amount > 1 then
		return name .. "\nx" .. tostring(slot.amount)
	end
	return name
end

local function refreshHotbarOnly()
	if not hotbarFrame then return end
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
end

local function fireEquip(index: number)
	data.equippedHotbarIndex = index
	local rem = getRemotes()
	if rem and rem.Equip then
		rem.Equip:FireServer(index)
	end
	local slot = data.hotbar[index]
	if equipBind then
		equipBind:Fire(slot and slot.id or nil)
	end
	refreshHotbarOnly()
end

local function refreshUI()
	if not bagGrid or not hotbarFrame then return end
	for i = 1, ItemsConfig.BagSize do
		local cell = bagGrid:FindFirstChild("Slot" .. i) :: TextButton?
		if cell then
			local slot = data.bag[i]
			cell.Text = itemLabel(slot)
			cell.BackgroundColor3 = slot and Color3.fromRGB(50, 55, 65) or Color3.fromRGB(30, 32, 38)
		end
	end
	refreshHotbarOnly()
	local slot = data.hotbar[data.equippedHotbarIndex or 1]
	if equipBind then
		equipBind:Fire(slot and slot.id or nil)
	end
end

local function makeSlotButton(name: string, parent: Instance, size: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(size, size)
	btn.BackgroundColor3 = Color3.fromRGB(30, 32, 38)
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.TextSize = 10
	btn.Font = Enum.Font.Gotham
	btn.Text = ""
	btn.TextWrapped = true
	btn.AutoButtonColor = true
	btn.Parent = parent
	return btn
end

local function beginDrag(container: string, index: number)
	local list = if container == "hotbar" then data.hotbar elseif container == "storage" then storageSlotsData else data.bag
	local slot = list[index]
	if not slot then return end
	dragFrom = { container = container, index = index }
	if dragGhost then
		dragGhost:Destroy()
	end
	dragGhost = Instance.new("TextLabel")
	dragGhost.Size = UDim2.fromOffset(56, 56)
	dragGhost.BackgroundColor3 = Color3.fromRGB(60, 90, 120)
	dragGhost.BackgroundTransparency = 0.2
	dragGhost.TextColor3 = Color3.new(1, 1, 1)
	dragGhost.TextSize = 10
	dragGhost.Font = Enum.Font.Gotham
	dragGhost.Text = itemLabel(slot)
	dragGhost.TextWrapped = true
	dragGhost.ZIndex = 50
	dragGhost.Parent = screenGui
end

local function endDrag(toContainer: string, toIndex: number)
	if not dragFrom then return end
	if dragGhost then
		dragGhost:Destroy()
		dragGhost = nil
	end
	local from = dragFrom
	dragFrom = nil
	if from.container == toContainer and from.index == toIndex then
		return
	end
	local rem = getRemotes()
	if from.container == "storage" or toContainer == "storage" then
		if rem and rem.StorageMove and currentInteractPieceId then
			rem.StorageMove:FireServer(currentInteractPieceId, from.container, from.index, toContainer, toIndex)
		end
	else
		if rem and rem.Move then
			rem.Move:FireServer(from.container, from.index, toContainer, toIndex)
		end
	end
end

local function cancelDrag()
	dragFrom = nil
	if dragGhost then
		dragGhost:Destroy()
		dragGhost = nil
	end
end

local function wireSlot(btn: TextButton, container: string, index: number)
	btn.MouseButton1Down:Connect(function()
		beginDrag(container, index)
	end)
	btn.MouseButton1Up:Connect(function()
		if dragFrom then
			endDrag(container, index)
		end
	end)
	btn.MouseButton2Click:Connect(function()
		if container ~= "bag" then return end
		local slot = data.bag[index]
		if not slot then return end
		local def = ItemsConfig.Items[slot.id]
		if def and def.deployPiece then
			local rb = ReplicatedStorage:FindFirstChild("RequestDeploy")
			if rb then
				rb:Fire(slot.id)
			end
			if invOpen then
				invOpen = false
				if bagFrame then bagFrame.Visible = false end
			end
		end
	end)
end

local function toggleBag()
	invOpen = not invOpen
	if bagFrame then
		bagFrame.Visible = invOpen
	end
	if screenGui then
		screenGui.Enabled = true
	end
	print("[Inventory] bag visible=", invOpen)
end

local function buildUI()
	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "YellowZoneInventory"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 100
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Enabled = true
	screenGui.Parent = playerGui

	hotbarFrame = Instance.new("Frame")
	hotbarFrame.Name = "Hotbar"
	hotbarFrame.AnchorPoint = Vector2.new(0.5, 1)
	hotbarFrame.Position = UDim2.new(0.5, 0, 1, -24)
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
		local btn = makeSlotButton("Slot" .. i, hotbarFrame, 60)
		btn.TextSize = 11
		btn.Text = tostring(i)
		local idx = i
		btn.MouseButton1Click:Connect(function()
			if not dragFrom then
				fireEquip(idx)
			end
		end)
		wireSlot(btn, "hotbar", idx)
	end

	bagFrame = Instance.new("Frame")
	bagFrame.Name = "Bag"
	bagFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	bagFrame.Position = UDim2.fromScale(0.5, 0.42)
	bagFrame.Size = UDim2.fromOffset(480, 380)
	bagFrame.BackgroundColor3 = Color3.fromRGB(18, 20, 26)
	bagFrame.BackgroundTransparency = 0.05
	bagFrame.BorderSizePixel = 0
	bagFrame.Visible = false
	bagFrame.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = bagFrame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -40, 0, 28)
	title.Position = UDim2.fromOffset(12, 6)
	title.BackgroundTransparency = 1
	title.Text = "Инвентарь  [I]  ·  ПКМ = поставить deployable"
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 14
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = bagFrame

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.Position = UDim2.new(1, -32, 0, 4)
	closeBtn.BackgroundColor3 = Color3.fromRGB(120, 50, 50)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 14
	closeBtn.Parent = bagFrame
	closeBtn.MouseButton1Click:Connect(function()
		invOpen = false
		bagFrame.Visible = false
	end)

	bagGrid = Instance.new("Frame")
	bagGrid.Name = "Grid"
	bagGrid.Position = UDim2.fromOffset(12, 40)
	bagGrid.Size = UDim2.new(1, -24, 1, -52)
	bagGrid.BackgroundTransparency = 1
	bagGrid.Parent = bagFrame

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(64, 64)
	gridLayout.CellPadding = UDim2.fromOffset(4, 4)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = bagGrid

	for i = 1, ItemsConfig.BagSize do
		local btn = makeSlotButton("Slot" .. i, bagGrid, 64)
		btn.LayoutOrder = i
		wireSlot(btn, "bag", i)
	end
end

local function closeInteract()
	if interactFrame then
		interactFrame:Destroy()
		interactFrame = nil
	end
	currentInteractPieceId = nil
	storageSlotsData = {}
	storageGrid = nil
end

local function openInteractUI(payload: any)
	closeInteract()
	currentInteractPieceId = payload.pieceId
	storageSlotsData = payload.storage or {}

	interactFrame = Instance.new("Frame")
	interactFrame.Name = "InteractModal"
	interactFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	interactFrame.Position = UDim2.fromScale(0.5, 0.5)
	interactFrame.Size = UDim2.fromOffset(360, if payload.storageSlots then 320 else 140)
	interactFrame.BackgroundColor3 = Color3.fromRGB(22, 24, 30)
	interactFrame.BorderSizePixel = 0
	interactFrame.Parent = screenGui

	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = interactFrame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -40, 0, 32)
	title.Position = UDim2.fromOffset(12, 8)
	title.BackgroundTransparency = 1
	title.Text = payload.title or "Объект"
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 18
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = interactFrame

	local xbtn = Instance.new("TextButton")
	xbtn.Size = UDim2.fromOffset(28, 28)
	xbtn.Position = UDim2.new(1, -36, 0, 8)
	xbtn.BackgroundColor3 = Color3.fromRGB(140, 50, 50)
	xbtn.Text = "X"
	xbtn.TextColor3 = Color3.new(1, 1, 1)
	xbtn.Font = Enum.Font.GothamBold
	xbtn.Parent = interactFrame
	xbtn.MouseButton1Click:Connect(closeInteract)

	local info = Instance.new("TextLabel")
	info.Size = UDim2.new(1, -24, 0, 40)
	info.Position = UDim2.fromOffset(12, 44)
	info.BackgroundTransparency = 1
	info.TextColor3 = Color3.fromRGB(200, 200, 200)
	info.Font = Enum.Font.Gotham
	info.TextSize = 14
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.TextYAlignment = Enum.TextYAlignment.Top
	info.TextWrapped = true
	if payload.workbenchLevel then
		info.Text = "Это верстак " .. tostring(payload.workbenchLevel) .. " lvl\n(крафт позже)"
	elseif payload.kind == "furnace" then
		info.Text = "Это печь\n(плавка позже — пока хранилище)"
	elseif payload.kind == "crate" then
		info.Text = "Это ящик\nПеретаскивай предметы"
	else
		info.Text = "Это " .. tostring(payload.title)
	end
	info.Parent = interactFrame

	if payload.storageSlots and payload.storageSlots > 0 then
		storageGrid = Instance.new("Frame")
		storageGrid.Name = "StorageGrid"
		storageGrid.Position = UDim2.fromOffset(12, 100)
		storageGrid.Size = UDim2.new(1, -24, 1, -112)
		storageGrid.BackgroundTransparency = 1
		storageGrid.Parent = interactFrame

		local gl = Instance.new("UIGridLayout")
		gl.CellSize = UDim2.fromOffset(56, 56)
		gl.CellPadding = UDim2.fromOffset(4, 4)
		gl.Parent = storageGrid

		for i = 1, payload.storageSlots do
			local btn = makeSlotButton("S" .. i, storageGrid, 56)
			btn.LayoutOrder = i
			btn.Text = itemLabel(storageSlotsData[i])
			wireSlot(btn, "storage", i)
		end
	end
end

local function onSync(payload: any)
	if typeof(payload) ~= "table" then return end
	data.bag = payload.bag or {}
	data.hotbar = payload.hotbar or {}
	data.equippedHotbarIndex = payload.equippedHotbarIndex or 1
	refreshUI()
end

local function tryInteract()
	local unitRay = camera:ScreenPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * BuildingConfig.Rules.InteractDistance, params)
	if not result then return end
	local model = result.Instance:FindFirstAncestorOfClass("Model")
	if not model then return end
	local isInteract = CollectionService:HasTag(model, "Interactable") or model:GetAttribute("Interactable") == true
	local isDoor = model:GetAttribute("PieceType") == "door_wood" or model:GetAttribute("PieceType") == "door_metal"
	if not isInteract and not isDoor then return end
	local id = model:GetAttribute("PieceId")
	if typeof(id) ~= "string" then return end
	local rem = getRemotes()
	if isDoor and rem and rem.ToggleDoor then
		rem.ToggleDoor:FireServer(id)
		return
	end
	if rem and rem.Interact then
		rem.Interact:FireServer(id)
	end
end

-- Init
ensureBind()
buildUI()

-- High-priority bind so I is not eaten by other systems
ContextActionService:BindActionAtPriority("YZ_ToggleInventory", function(_name, state, _input)
	if state == Enum.UserInputState.Begin then
		toggleBag()
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, 3000, Enum.KeyCode.I)

UserInputService.InputBegan:Connect(function(input, processed)
	-- I also as fallback even if processed (some Studio plugins mark it)
	if input.KeyCode == Enum.KeyCode.I then
		if not processed then
			-- already handled by ContextAction often; avoid double toggle
		end
		return
	end
	if processed then return end
	if input.KeyCode == Enum.KeyCode.One then
		fireEquip(1)
	elseif input.KeyCode == Enum.KeyCode.Two then
		fireEquip(2)
	elseif input.KeyCode == Enum.KeyCode.Three then
		fireEquip(3)
	elseif input.KeyCode == Enum.KeyCode.Four then
		fireEquip(4)
	elseif input.KeyCode == Enum.KeyCode.Five then
		fireEquip(5)
	elseif input.KeyCode == Enum.KeyCode.Six then
		fireEquip(6)
	elseif input.KeyCode == Enum.KeyCode.E then
		tryInteract()
	elseif input.KeyCode == Enum.KeyCode.Escape then
		closeInteract()
		if invOpen then
			invOpen = false
			if bagFrame then bagFrame.Visible = false end
		end
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if dragGhost and input.UserInputType == Enum.UserInputType.MouseMovement then
		local loc = UserInputService:GetMouseLocation()
		dragGhost.Position = UDim2.fromOffset(loc.X + 8, loc.Y + 8)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if dragFrom and dragGhost then
			task.defer(function()
				if dragFrom then
					cancelDrag()
				end
			end)
		end
	end
end)

task.spawn(function()
	local folder = ReplicatedStorage:WaitForChild("Remotes", 20)
	if folder then
		local sync = folder:WaitForChild("InventorySync", 15)
		if sync then
			sync.OnClientEvent:Connect(onSync)
		end
		local ir = folder:WaitForChild("InteractResult", 15)
		if ir then
			ir.OnClientEvent:Connect(function(payload)
				if typeof(payload) == "table" then
					openInteractUI(payload)
				end
			end)
		end
		local ss = folder:FindFirstChild("StorageSync")
		if ss then
			ss.OnClientEvent:Connect(function(pieceId, slots)
				if pieceId == currentInteractPieceId and storageGrid then
					storageSlotsData = slots or {}
					for i = 1, 20 do
						local btn = storageGrid:FindFirstChild("S" .. i) :: TextButton?
						if btn then
							btn.Text = itemLabel(storageSlotsData[i])
						end
					end
				end
			end)
		end
	end
end)

print("[InventoryController] Ready v0.4 — I bag | 1-6 | DnD | E interact | RMB deploy")
