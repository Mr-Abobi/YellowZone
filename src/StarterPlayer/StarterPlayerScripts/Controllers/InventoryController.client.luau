--!strict
--[[
	InventoryController v0.5 — bulletproof inventory HUD (I / Tab / button)
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)
local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui", 30) :: PlayerGui
local mouse = player:GetMouse()
local camera = Workspace.CurrentCamera

pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)

local invOpen = false
local data = { bag = {} :: { any }, hotbar = {} :: { any }, equippedHotbarIndex = 1 }

local screenGui: ScreenGui
local bagFrame: Frame
local bagGrid: Frame
local hotbarFrame: Frame
local openBtn: TextButton
local equipBind: BindableEvent
local dragGhost: TextLabel? = nil
local dragFrom: { container: string, index: number }? = nil
local interactFrame: Frame? = nil
local currentInteractPieceId: string? = nil
local storageSlotsData: { any } = {}
local storageGrid: Frame? = nil
local promptGui: BillboardGui? = nil
local promptAdornee: BasePart? = nil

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
	if slot.amount and slot.amount > 1 then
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
			cell.BackgroundColor3 = equipped and Color3.fromRGB(70, 140, 90)
				or (slot and Color3.fromRGB(55, 60, 72) or Color3.fromRGB(35, 38, 48))
		end
	end
end

local function fireEquip(index: number)
	data.equippedHotbarIndex = index
	local rem = getRemotes()
	if rem and rem.Equip then rem.Equip:FireServer(index) end
	local slot = data.hotbar[index]
	if equipBind then equipBind:Fire(slot and slot.id or nil) end
	refreshHotbarOnly()
end

local function refreshUI()
	if bagGrid then
		for i = 1, ItemsConfig.BagSize do
			local cell = bagGrid:FindFirstChild("Slot" .. i) :: TextButton?
			if cell then
				local slot = data.bag[i]
				cell.Text = itemLabel(slot)
				cell.BackgroundColor3 = slot and Color3.fromRGB(55, 60, 72) or Color3.fromRGB(35, 38, 48)
			end
		end
	end
	refreshHotbarOnly()
	local slot = data.hotbar[data.equippedHotbarIndex or 1]
	if equipBind then equipBind:Fire(slot and slot.id or nil) end
end

local function makeSlot(name: string, parent: Instance, size: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromOffset(size, size)
	btn.BackgroundColor3 = Color3.fromRGB(35, 38, 48)
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.TextSize = 11
	btn.Font = Enum.Font.Gotham
	btn.Text = ""
	btn.TextWrapped = true
	btn.BorderSizePixel = 0
	btn.Parent = parent
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 4)
	c.Parent = btn
	return btn
end

local function beginDrag(container: string, index: number)
	local list = if container == "hotbar" then data.hotbar elseif container == "storage" then storageSlotsData else data.bag
	local slot = list[index]
	if not slot then return end
	dragFrom = { container = container, index = index }
	if dragGhost then dragGhost:Destroy() end
	dragGhost = Instance.new("TextLabel")
	dragGhost.Size = UDim2.fromOffset(60, 60)
	dragGhost.BackgroundColor3 = Color3.fromRGB(70, 110, 150)
	dragGhost.BackgroundTransparency = 0.15
	dragGhost.TextColor3 = Color3.new(1, 1, 1)
	dragGhost.TextSize = 11
	dragGhost.Font = Enum.Font.Gotham
	dragGhost.Text = itemLabel(slot)
	dragGhost.TextWrapped = true
	dragGhost.ZIndex = 100
	dragGhost.Parent = screenGui
end

local function endDrag(toContainer: string, toIndex: number)
	if not dragFrom then return end
	if dragGhost then dragGhost:Destroy() dragGhost = nil end
	local from = dragFrom
	dragFrom = nil
	if from.container == toContainer and from.index == toIndex then return end
	local rem = getRemotes()
	if from.container == "storage" or toContainer == "storage" then
		if rem and rem.StorageMove and currentInteractPieceId then
			rem.StorageMove:FireServer(currentInteractPieceId, from.container, from.index, toContainer, toIndex)
		end
	elseif rem and rem.Move then
		rem.Move:FireServer(from.container, from.index, toContainer, toIndex)
	end
end

local function cancelDrag()
	dragFrom = nil
	if dragGhost then dragGhost:Destroy() dragGhost = nil end
end

local function wireSlot(btn: TextButton, container: string, index: number)
	btn.MouseButton1Down:Connect(function() beginDrag(container, index) end)
	btn.MouseButton1Up:Connect(function() if dragFrom then endDrag(container, index) end end)
	btn.MouseButton2Click:Connect(function()
		if container ~= "bag" then return end
		local slot = data.bag[index]
		if not slot then return end
		local def = ItemsConfig.Items[slot.id]
		if def and def.deployPiece then
			local rb = ReplicatedStorage:FindFirstChild("RequestDeploy")
			if rb then rb:Fire(slot.id) end
			if invOpen then
				invOpen = false
				bagFrame.Visible = false
			end
		end
	end)
end

local function setBagVisible(vis: boolean)
	invOpen = vis
	if bagFrame then
		bagFrame.Visible = vis
	end
	if screenGui then
		screenGui.Enabled = true
	end
	print("[Inventory] bag visible=", vis, "gui=", screenGui and screenGui.Parent and screenGui.Parent:GetFullName())
end

local function toggleBag()
	setBagVisible(not invOpen)
end

local function buildUI()
	-- destroy old if any
	local old = playerGui:FindFirstChild("YellowZoneInventory")
	if old then old:Destroy() end

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "YellowZoneInventory"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 200
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Enabled = true
	screenGui.Parent = playerGui

	-- permanent open button (always visible)
	openBtn = Instance.new("TextButton")
	openBtn.Name = "OpenInvBtn"
	openBtn.AnchorPoint = Vector2.new(1, 0)
	openBtn.Position = UDim2.new(1, -16, 0, 16)
	openBtn.Size = UDim2.fromOffset(110, 36)
	openBtn.BackgroundColor3 = Color3.fromRGB(40, 90, 140)
	openBtn.Text = "Инвентарь [I]"
	openBtn.TextColor3 = Color3.new(1, 1, 1)
	openBtn.Font = Enum.Font.GothamBold
	openBtn.TextSize = 14
	openBtn.Parent = screenGui
	local oc = Instance.new("UICorner")
	oc.CornerRadius = UDim.new(0, 6)
	oc.Parent = openBtn
	openBtn.MouseButton1Click:Connect(toggleBag)

	-- Hotbar
	hotbarFrame = Instance.new("Frame")
	hotbarFrame.Name = "Hotbar"
	hotbarFrame.AnchorPoint = Vector2.new(0.5, 1)
	hotbarFrame.Position = UDim2.new(0.5, 0, 1, -20)
	hotbarFrame.Size = UDim2.fromOffset(ItemsConfig.HotbarSize * 68 + 16, 74)
	hotbarFrame.BackgroundColor3 = Color3.fromRGB(12, 14, 20)
	hotbarFrame.BackgroundTransparency = 0.25
	hotbarFrame.BorderSizePixel = 0
	hotbarFrame.Parent = screenGui
	local hc = Instance.new("UICorner")
	hc.CornerRadius = UDim.new(0, 8)
	hc.Parent = hotbarFrame
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Parent = hotbarFrame
	for i = 1, ItemsConfig.HotbarSize do
		local btn = makeSlot("Slot" .. i, hotbarFrame, 62)
		btn.Text = tostring(i)
		local idx = i
		btn.MouseButton1Click:Connect(function()
			if not dragFrom then fireEquip(idx) end
		end)
		wireSlot(btn, "hotbar", idx)
	end

	-- Bag panel
	bagFrame = Instance.new("Frame")
	bagFrame.Name = "Bag"
	bagFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	bagFrame.Position = UDim2.fromScale(0.5, 0.45)
	bagFrame.Size = UDim2.fromOffset(520, 400)
	bagFrame.BackgroundColor3 = Color3.fromRGB(22, 24, 32)
	bagFrame.BackgroundTransparency = 0
	bagFrame.BorderSizePixel = 0
	bagFrame.Visible = false
	bagFrame.Parent = screenGui
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(0, 10)
	bc.Parent = bagFrame
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(80, 140, 200)
	stroke.Thickness = 2
	stroke.Parent = bagFrame

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -50, 0, 32)
	title.Position = UDim2.fromOffset(14, 8)
	title.BackgroundTransparency = 1
	title.Text = "Инвентарь  ·  перетащи предметы  ·  ПКМ = поставить"
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 15
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = bagFrame

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(32, 32)
	closeBtn.Position = UDim2.new(1, -40, 0, 6)
	closeBtn.BackgroundColor3 = Color3.fromRGB(160, 50, 50)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.new(1, 1, 1)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 16
	closeBtn.Parent = bagFrame
	local cc = Instance.new("UICorner")
	cc.CornerRadius = UDim.new(0, 6)
	cc.Parent = closeBtn
	closeBtn.MouseButton1Click:Connect(function() setBagVisible(false) end)

	bagGrid = Instance.new("Frame")
	bagGrid.Name = "Grid"
	bagGrid.Position = UDim2.fromOffset(14, 48)
	bagGrid.Size = UDim2.new(1, -28, 1, -60)
	bagGrid.BackgroundTransparency = 1
	bagGrid.Parent = bagFrame
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromOffset(70, 70)
	gridLayout.CellPadding = UDim2.fromOffset(6, 6)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = bagGrid
	for i = 1, ItemsConfig.BagSize do
		local btn = makeSlot("Slot" .. i, bagGrid, 70)
		btn.LayoutOrder = i
		wireSlot(btn, "bag", i)
	end

	print("[Inventory] UI built under", screenGui:GetFullName())
end

local function closeInteract()
	if interactFrame then interactFrame:Destroy() interactFrame = nil end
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
	interactFrame.Size = UDim2.fromOffset(380, if payload.storageSlots then 340 else 150)
	interactFrame.BackgroundColor3 = Color3.fromRGB(24, 26, 34)
	interactFrame.BorderSizePixel = 0
	interactFrame.Parent = screenGui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = interactFrame
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -48, 0, 34)
	title.Position = UDim2.fromOffset(14, 8)
	title.BackgroundTransparency = 1
	title.Text = payload.title or "Объект"
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 18
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = interactFrame
	local xbtn = Instance.new("TextButton")
	xbtn.Size = UDim2.fromOffset(30, 30)
	xbtn.Position = UDim2.new(1, -38, 0, 8)
	xbtn.BackgroundColor3 = Color3.fromRGB(150, 50, 50)
	xbtn.Text = "X"
	xbtn.TextColor3 = Color3.new(1, 1, 1)
	xbtn.Font = Enum.Font.GothamBold
	xbtn.Parent = interactFrame
	xbtn.MouseButton1Click:Connect(closeInteract)
	local info = Instance.new("TextLabel")
	info.Size = UDim2.new(1, -28, 0, 40)
	info.Position = UDim2.fromOffset(14, 46)
	info.BackgroundTransparency = 1
	info.TextColor3 = Color3.fromRGB(200, 200, 200)
	info.Font = Enum.Font.Gotham
	info.TextSize = 14
	info.TextXAlignment = Enum.TextXAlignment.Left
	info.TextWrapped = true
	if payload.workbenchLevel then
		info.Text = "Это верстак " .. tostring(payload.workbenchLevel) .. " lvl"
	elseif payload.kind == "furnace" then
		info.Text = "Это печь"
	elseif payload.kind == "crate" then
		info.Text = "Это ящик — перетащи предметы"
	else
		info.Text = "Это " .. tostring(payload.title)
	end
	info.Parent = interactFrame
	if payload.storageSlots and payload.storageSlots > 0 then
		storageGrid = Instance.new("Frame")
		storageGrid.Position = UDim2.fromOffset(14, 100)
		storageGrid.Size = UDim2.new(1, -28, 1, -114)
		storageGrid.BackgroundTransparency = 1
		storageGrid.Parent = interactFrame
		local gl = Instance.new("UIGridLayout")
		gl.CellSize = UDim2.fromOffset(58, 58)
		gl.CellPadding = UDim2.fromOffset(5, 5)
		gl.Parent = storageGrid
		for i = 1, payload.storageSlots do
			local btn = makeSlot("S" .. i, storageGrid, 58)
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
	if rem and rem.Interact then rem.Interact:FireServer(id) end
end

-- E prompt billboard
local function updatePrompt()
	local unitRay = camera:ScreenPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * BuildingConfig.Rules.InteractDistance, params)
	local show = false
	local adornee: BasePart? = nil
	local text = "E — взаимодействовать"
	if result then
		local model = result.Instance:FindFirstAncestorOfClass("Model")
		if model then
			local isInteract = CollectionService:HasTag(model, "Interactable") or model:GetAttribute("Interactable") == true
			local isDoor = model:GetAttribute("PieceType") == "door_wood" or model:GetAttribute("PieceType") == "door_metal"
			if isInteract or isDoor then
				show = true
				adornee = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
				if isDoor then text = "E — открыть / закрыть" end
			end
		end
	end
	if show and adornee then
		if not promptGui then
			promptGui = Instance.new("BillboardGui")
			promptGui.Name = "YZPrompt"
			promptGui.Size = UDim2.fromOffset(160, 28)
			promptGui.StudsOffset = Vector3.new(0, 2.2, 0)
			promptGui.AlwaysOnTop = true
			local lab = Instance.new("TextLabel")
			lab.Name = "T"
			lab.Size = UDim2.fromScale(1, 1)
			lab.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
			lab.BackgroundTransparency = 0.35
			lab.TextColor3 = Color3.new(1, 1, 1)
			lab.Font = Enum.Font.GothamBold
			lab.TextSize = 14
			lab.Parent = promptGui
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 4)
			corner.Parent = lab
		end
		promptGui.Adornee = adornee
		promptGui.Parent = adornee
		local lab = promptGui:FindFirstChild("T") :: TextLabel?
		if lab then lab.Text = text end
	elseif promptGui then
		promptGui.Parent = nil
	end
end

-- Init
ensureBind()
buildUI()

ContextActionService:BindActionAtPriority("YZ_Inv", function(_, state)
	if state == Enum.UserInputState.Begin then
		toggleBag()
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, 4000, Enum.KeyCode.I, Enum.KeyCode.Tab)

UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.I or input.KeyCode == Enum.KeyCode.Tab then
		return -- handled by ContextAction
	end
	if processed then return end
	if input.KeyCode == Enum.KeyCode.One then fireEquip(1)
	elseif input.KeyCode == Enum.KeyCode.Two then fireEquip(2)
	elseif input.KeyCode == Enum.KeyCode.Three then fireEquip(3)
	elseif input.KeyCode == Enum.KeyCode.Four then fireEquip(4)
	elseif input.KeyCode == Enum.KeyCode.Five then fireEquip(5)
	elseif input.KeyCode == Enum.KeyCode.Six then fireEquip(6)
	elseif input.KeyCode == Enum.KeyCode.E then tryInteract()
	elseif input.KeyCode == Enum.KeyCode.Escape then
		closeInteract()
		setBagVisible(false)
	end
end)

UserInputService.InputChanged:Connect(function(input)
	if dragGhost and input.UserInputType == Enum.UserInputType.MouseMovement then
		local loc = UserInputService:GetMouseLocation()
		dragGhost.Position = UDim2.fromOffset(loc.X + 10, loc.Y + 10)
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		if dragFrom then task.defer(function() if dragFrom then cancelDrag() end end) end
	end
end)

local acc = 0
RunService.RenderStepped:Connect(function(dt)
	acc += dt
	if acc < 0.12 then return end
	acc = 0
	updatePrompt()
end)

task.spawn(function()
	local folder = ReplicatedStorage:WaitForChild("Remotes", 25)
	if not folder then return end
	local sync = folder:WaitForChild("InventorySync", 15)
	if sync then sync.OnClientEvent:Connect(onSync) end
	local ir = folder:WaitForChild("InteractResult", 15)
	if ir then
		ir.OnClientEvent:Connect(function(payload)
			if typeof(payload) == "table" then openInteractUI(payload) end
		end)
	end
	local ss = folder:FindFirstChild("StorageSync")
	if ss then
		ss.OnClientEvent:Connect(function(pieceId, slots)
			if pieceId == currentInteractPieceId and storageGrid then
				storageSlotsData = slots or {}
				for i = 1, 24 do
					local btn = storageGrid:FindFirstChild("S" .. i) :: TextButton?
					if btn then btn.Text = itemLabel(storageSlotsData[i]) end
				end
			end
		end)
	end
end)

-- rebuild UI if PlayerGui cleared on respawn
player.CharacterAdded:Connect(function()
	task.wait(0.3)
	if not playerGui:FindFirstChild("YellowZoneInventory") then
		buildUI()
		refreshUI()
	end
end)

print("[InventoryController] Ready v0.5 — I/Tab/button | DnD | E prompt")
