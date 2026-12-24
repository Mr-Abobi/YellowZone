--!strict
--[[
	InventoryController v0.6 — Variant G UI + I key via UserInputService
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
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

-- Theme (Variant G dark olive)
local THEME = {
	ink = Color3.fromRGB(20, 21, 15),
	panel = Color3.fromRGB(27, 28, 21),
	panel2 = Color3.fromRGB(35, 37, 27),
	cell = Color3.fromRGB(42, 44, 32),
	cellEmpty = Color3.fromRGB(33, 35, 23),
	line = Color3.fromRGB(61, 64, 48),
	fg = Color3.fromRGB(238, 240, 228),
	fgDim = Color3.fromRGB(139, 143, 124),
	accent = Color3.fromRGB(217, 154, 78),
	hp = Color3.fromRGB(193, 82, 75),
	stam = Color3.fromRGB(90, 163, 207),
}

local invOpen = false
local data = { bag = {} :: { any }, hotbar = {} :: { any }, equippedHotbarIndex = 1 }
local equipment = {
	head = nil :: any,
	chest = nil :: any,
	legs = nil :: any,
	boots = nil :: any,
	backpack = nil :: any,
	weapon1 = nil :: any,
	weapon2 = nil :: any,
}

local screenGui: ScreenGui
local rootFrame: Frame
local bagGrid: Frame
local invHotbarGrid: Frame
local hudHotbar: Frame
local openBtn: TextButton
local inspectorFrame: Frame
local inspectorName: TextLabel
local inspectorDesc: TextLabel
local inspectorStats: TextLabel
local selectedSlot: { container: string, index: number }? = nil
local equipBind: BindableEvent
local dragGhost: Frame? = nil
local dragFrom: { container: string, index: number }? = nil
local interactFrame: Frame? = nil
local currentInteractPieceId: string? = nil
local storageSlotsData: { any } = {}
local storageGrid: Frame? = nil
local promptGui: BillboardGui? = nil

local BAG_COLS = ItemsConfig.BagCols or 9
local BAG_ROWS = ItemsConfig.BagRows or 4
local BAG_SIZE = ItemsConfig.BagSize
local HOTBAR_SIZE = ItemsConfig.HotbarSize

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
		DropItem = folder:FindFirstChild("DropItem"),
	}
end

local function shortName(id: string): string
	local def = ItemsConfig.Items[id]
	return def and def.displayName or id
end

local function amountText(slot: any): string
	if not slot then return "" end
	if slot.amount and slot.amount > 1 then
		return tostring(slot.amount)
	end
	return ""
end

local function setMouseForInv(open: boolean)
	if open then
		UserInputService.MouseIconEnabled = true
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
	end
end

local function setBagVisible(vis: boolean)
	invOpen = vis
	if rootFrame then
		rootFrame.Visible = vis
	end
	if screenGui then
		screenGui.Enabled = true
	end
	setMouseForInv(vis)
	print("[Inventory] open=", vis)
end

local function toggleBag()
	setBagVisible(not invOpen)
end

local function fireEquip(index: number)
	data.equippedHotbarIndex = index
	local rem = getRemotes()
	if rem and rem.Equip then rem.Equip:FireServer(index) end
	local slot = data.hotbar[index]
	if equipBind then equipBind:Fire(slot and slot.id or nil) end
	refreshAll()
end

local function paintCell(btn: GuiButton, slot: any, selected: boolean, equipped: boolean)
	btn.BackgroundColor3 = if selected then Color3.fromRGB(60, 55, 35)
		elseif equipped then Color3.fromRGB(50, 70, 45)
		elseif slot then THEME.cell
		else THEME.cellEmpty
	local nameLbl = btn:FindFirstChild("Name") :: TextLabel?
	local countLbl = btn:FindFirstChild("Count") :: TextLabel?
	local numLbl = btn:FindFirstChild("Num") :: TextLabel?
	if nameLbl then
		nameLbl.Text = if slot then shortName(slot.id) else ""
		nameLbl.TextColor3 = THEME.fg
	end
	if countLbl then
		countLbl.Text = amountText(slot)
	end
	if selected and nameLbl then
		nameLbl.TextColor3 = THEME.accent
	end
end

function refreshAll()
	if bagGrid then
		for i = 1, BAG_SIZE do
			local cell = bagGrid:FindFirstChild("Slot" .. i) :: GuiButton?
			if cell then
				local sel = selectedSlot and selectedSlot.container == "bag" and selectedSlot.index == i
				paintCell(cell, data.bag[i], sel == true, false)
			end
		end
	end
	if invHotbarGrid then
		for i = 1, HOTBAR_SIZE do
			local cell = invHotbarGrid:FindFirstChild("Slot" .. i) :: GuiButton?
			if cell then
				local sel = selectedSlot and selectedSlot.container == "hotbar" and selectedSlot.index == i
				paintCell(cell, data.hotbar[i], sel == true, data.equippedHotbarIndex == i)
			end
		end
	end
	if hudHotbar then
		for i = 1, HOTBAR_SIZE do
			local cell = hudHotbar:FindFirstChild("Slot" .. i) :: GuiButton?
			if cell then
				paintCell(cell, data.hotbar[i], false, data.equippedHotbarIndex == i)
			end
		end
	end
	local slot = data.hotbar[data.equippedHotbarIndex or 1]
	if equipBind then equipBind:Fire(slot and slot.id or nil) end
	updateInspector()
end

function updateInspector()
	if not inspectorFrame then return end
	local slot = nil
	if selectedSlot then
		if selectedSlot.container == "bag" then
			slot = data.bag[selectedSlot.index]
		elseif selectedSlot.container == "hotbar" then
			slot = data.hotbar[selectedSlot.index]
		end
	end
	if not slot then
		inspectorName.Text = "—"
		inspectorDesc.Text = "Выберите предмет"
		inspectorStats.Text = ""
		return
	end
	local def = ItemsConfig.Items[slot.id]
	inspectorName.Text = def and def.displayName or slot.id
	inspectorDesc.Text = (def and def.desc) or ""
	local parts = {}
	if def and def.armor then table.insert(parts, "Броня " .. tostring(def.armor)) end
	if def and def.weight then table.insert(parts, string.format("Вес %.1f кг", def.weight)) end
	if def and def.durabilityPct then table.insert(parts, "Прочность " .. tostring(def.durabilityPct) .. "%") end
	if slot.amount and slot.amount > 1 then table.insert(parts, "x" .. tostring(slot.amount)) end
	inspectorStats.Text = table.concat(parts, "   ")
end

local function makeCell(name: string, parent: Instance): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = UDim2.fromScale(1, 1)
	btn.BackgroundColor3 = THEME.cellEmpty
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Parent = parent

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.Parent = btn

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 3)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Color = THEME.line
	stroke.Thickness = 1
	stroke.Parent = btn

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Name = "Name"
	nameLbl.BackgroundTransparency = 1
	nameLbl.Size = UDim2.new(1, -6, 1, -14)
	nameLbl.Position = UDim2.fromOffset(3, 2)
	nameLbl.Text = ""
	nameLbl.TextColor3 = THEME.fg
	nameLbl.TextSize = 11
	nameLbl.Font = Enum.Font.Gotham
	nameLbl.TextWrapped = true
	nameLbl.TextYAlignment = Enum.TextYAlignment.Top
	nameLbl.TextXAlignment = Enum.TextXAlignment.Left
	nameLbl.Parent = btn

	local countLbl = Instance.new("TextLabel")
	countLbl.Name = "Count"
	countLbl.BackgroundTransparency = 1
	countLbl.AnchorPoint = Vector2.new(1, 1)
	countLbl.Position = UDim2.new(1, -3, 1, -2)
	countLbl.Size = UDim2.fromOffset(28, 14)
	countLbl.Text = ""
	countLbl.TextColor3 = THEME.fg
	countLbl.TextSize = 11
	countLbl.Font = Enum.Font.GothamBold
	countLbl.TextXAlignment = Enum.TextXAlignment.Right
	countLbl.Parent = btn

	return btn
end

local function beginDrag(container: string, index: number)
	local list = if container == "hotbar" then data.hotbar elseif container == "storage" then storageSlotsData else data.bag
	local slot = list[index]
	if not slot then return end
	dragFrom = { container = container, index = index }
	if dragGhost then dragGhost:Destroy() end

	-- Floating layer: high ZIndex, Active=false so target cells still receive MouseEnter/Up
	dragGhost = Instance.new("Frame")
	dragGhost.Name = "DragGhost"
	dragGhost.Size = UDim2.fromOffset(56, 56)
	dragGhost.BackgroundColor3 = THEME.cell
	dragGhost.BackgroundTransparency = 0.1
	dragGhost.BorderSizePixel = 0
	dragGhost.ZIndex = 200
	dragGhost.Active = false
	dragGhost.Parent = screenGui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 4)
	c.Parent = dragGhost
	local stroke = Instance.new("UIStroke")
	stroke.Color = THEME.accent
	stroke.Thickness = 2
	stroke.Parent = dragGhost
	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.Text = shortName(slot.id)
	lbl.TextColor3 = THEME.fg
	lbl.TextSize = 11
	lbl.Font = Enum.Font.Gotham
	lbl.TextWrapped = true
	lbl.ZIndex = 201
	lbl.Parent = dragGhost
	local loc = UserInputService:GetMouseLocation()
	dragGhost.Position = UDim2.fromOffset(loc.X + 8, loc.Y + 8)
end

local function endDrag(toContainer: string, toIndex: number)
	if not dragFrom then return end
	if dragGhost then dragGhost:Destroy() dragGhost = nil end
	local from = dragFrom
	dragFrom = nil
	if from.container == toContainer and from.index == toIndex then return end

	-- Block 2x2 items into hotbar
	local fromList = if from.container == "hotbar" then data.hotbar elseif from.container == "storage" then storageSlotsData else data.bag
	local src = fromList[from.index]
	if src and toContainer == "hotbar" then
		local def = ItemsConfig.Items[src.id]
		if def and ((def.gridW or 1) > 1 or (def.gridH or 1) > 1) then
			print("[Inventory] 2x2 cannot go to hotbar")
			return
		end
	end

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

local function selectSlot(container: string, index: number)
	selectedSlot = { container = container, index = index }
	refreshAll()
end

local function wireSlot(btn: TextButton, container: string, index: number)
	btn.MouseButton1Down:Connect(function()
		beginDrag(container, index)
		selectSlot(container, index)
	end)
	btn.MouseButton1Up:Connect(function()
		if dragFrom then endDrag(container, index) end
	end)
	btn.MouseButton1Click:Connect(function()
		if container == "hotbar" and not dragFrom then
			fireEquip(index)
		end
		selectSlot(container, index)
	end)
	btn.MouseButton2Click:Connect(function()
		if container ~= "bag" then return end
		local slot = data.bag[index]
		if not slot then return end
		local def = ItemsConfig.Items[slot.id]
		if def and def.deployPiece then
			local rb = ReplicatedStorage:FindFirstChild("RequestDeploy")
			if rb then rb:Fire(slot.id) end
			setBagVisible(false)
		end
	end)
end

local function buildUI()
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

	-- Always-visible open button
	openBtn = Instance.new("TextButton")
	openBtn.Name = "OpenInvBtn"
	openBtn.AnchorPoint = Vector2.new(1, 0)
	openBtn.Position = UDim2.new(1, -16, 0, 16)
	openBtn.Size = UDim2.fromOffset(120, 36)
	openBtn.BackgroundColor3 = Color3.fromRGB(50, 70, 40)
	openBtn.Text = "Инвентарь [I]"
	openBtn.TextColor3 = THEME.fg
	openBtn.Font = Enum.Font.GothamBold
	openBtn.TextSize = 14
	openBtn.Parent = screenGui
	local oc = Instance.new("UICorner")
	oc.CornerRadius = UDim.new(0, 6)
	oc.Parent = openBtn
	openBtn.MouseButton1Click:Connect(toggleBag)

	-- HUD hotbar (always visible)
	hudHotbar = Instance.new("Frame")
	hudHotbar.Name = "HudHotbar"
	hudHotbar.AnchorPoint = Vector2.new(0.5, 1)
	hudHotbar.Position = UDim2.new(0.5, 0, 1, -18)
	hudHotbar.Size = UDim2.fromScale(0.42, 0.07)
	hudHotbar.BackgroundColor3 = Color3.fromRGB(12, 14, 10)
	hudHotbar.BackgroundTransparency = 0.35
	hudHotbar.BorderSizePixel = 0
	hudHotbar.Parent = screenGui
	local hbc = Instance.new("UICorner")
	hbc.CornerRadius = UDim.new(0, 6)
	hbc.Parent = hudHotbar
	local hudLayout = Instance.new("UIListLayout")
	hudLayout.FillDirection = Enum.FillDirection.Horizontal
	hudLayout.Padding = UDim.new(0.01, 0)
	hudLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	hudLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	hudLayout.Parent = hudHotbar
	for i = 1, HOTBAR_SIZE do
		local holder = Instance.new("Frame")
		holder.Name = "H" .. i
		holder.Size = UDim2.fromScale(1 / HOTBAR_SIZE - 0.01, 0.85)
		holder.BackgroundTransparency = 1
		holder.Parent = hudHotbar
		local btn = makeCell("Slot" .. i, holder)
		local num = Instance.new("TextLabel")
		num.Name = "Num"
		num.BackgroundTransparency = 1
		num.Position = UDim2.fromOffset(3, 1)
		num.Size = UDim2.fromOffset(14, 12)
		num.Text = tostring(i)
		num.TextColor3 = THEME.fgDim
		num.TextSize = 10
		num.Font = Enum.Font.GothamBold
		num.Parent = btn
		local idx = i
		btn.MouseButton1Click:Connect(function()
			if not dragFrom then fireEquip(idx) end
		end)
		wireSlot(btn, "hotbar", idx)
	end

	-- ========== Main inventory root (Variant G) ==========
	rootFrame = Instance.new("Frame")
	rootFrame.Name = "Root"
	rootFrame.AnchorPoint = Vector2.new(0.5, 0.5)
	rootFrame.Position = UDim2.fromScale(0.5, 0.48)
	rootFrame.Size = UDim2.fromScale(0.88, 0.78)
	rootFrame.BackgroundColor3 = THEME.panel
	rootFrame.BorderSizePixel = 0
	rootFrame.Visible = false
	rootFrame.Parent = screenGui
	local rc = Instance.new("UICorner")
	rc.CornerRadius = UDim.new(0, 4)
	rc.Parent = rootFrame
	local rs = Instance.new("UIStroke")
	rs.Color = THEME.line
	rs.Thickness = 1
	rs.Parent = rootFrame

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 16)
	pad.PaddingBottom = UDim.new(0, 16)
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.Parent = rootFrame

	local cols = Instance.new("UIListLayout")
	cols.FillDirection = Enum.FillDirection.Horizontal
	cols.Padding = UDim.new(0, 14)
	cols.SortOrder = Enum.SortOrder.LayoutOrder
	cols.Parent = rootFrame

	-- LEFT: Craft placeholder
	local colLeft = Instance.new("Frame")
	colLeft.Name = "ColLeft"
	colLeft.Size = UDim2.fromScale(0.18, 1)
	colLeft.BackgroundTransparency = 1
	colLeft.LayoutOrder = 1
	colLeft.Parent = rootFrame

	local craftTitle = Instance.new("TextLabel")
	craftTitle.Size = UDim2.new(1, 0, 0, 22)
	craftTitle.BackgroundTransparency = 1
	craftTitle.Text = "КРАФТ"
	craftTitle.TextColor3 = THEME.fgDim
	craftTitle.Font = Enum.Font.GothamBold
	craftTitle.TextSize = 12
	craftTitle.TextXAlignment = Enum.TextXAlignment.Left
	craftTitle.Parent = colLeft

	local craftBox = Instance.new("Frame")
	craftBox.Size = UDim2.new(1, 0, 1, -28)
	craftBox.Position = UDim2.fromOffset(0, 26)
	craftBox.BackgroundColor3 = THEME.panel2
	craftBox.BorderSizePixel = 0
	craftBox.Parent = colLeft
	local cbc = Instance.new("UICorner")
	cbc.CornerRadius = UDim.new(0, 4)
	cbc.Parent = craftBox
	local cbs = Instance.new("UIStroke")
	cbs.Color = THEME.line
	cbs.Thickness = 1
	cbs.Parent = craftBox
	local craftSoon = Instance.new("TextLabel")
	craftSoon.Size = UDim2.fromScale(1, 1)
	craftSoon.BackgroundTransparency = 1
	craftSoon.Text = "СКОРО\n\nОтдельный карман —\nпоявится позже"
	craftSoon.TextColor3 = THEME.fgDim
	craftSoon.Font = Enum.Font.Gotham
	craftSoon.TextSize = 13
	craftSoon.TextWrapped = true
	craftSoon.Parent = craftBox

	-- CENTER: paperdoll + stats
	local colCenter = Instance.new("Frame")
	colCenter.Name = "ColCenter"
	colCenter.Size = UDim2.fromScale(0.24, 1)
	colCenter.BackgroundTransparency = 1
	colCenter.LayoutOrder = 2
	colCenter.Parent = rootFrame

	local gearTitle = Instance.new("TextLabel")
	gearTitle.Size = UDim2.new(1, 0, 0, 22)
	gearTitle.BackgroundTransparency = 1
	gearTitle.Text = "СНАРЯЖЕНИЕ"
	gearTitle.TextColor3 = THEME.fgDim
	gearTitle.Font = Enum.Font.GothamBold
	gearTitle.TextSize = 12
	gearTitle.TextXAlignment = Enum.TextXAlignment.Left
	gearTitle.Parent = colCenter

	local doll = Instance.new("Frame")
	doll.Name = "Paperdoll"
	doll.Size = UDim2.new(1, 0, 0.62, 0)
	doll.Position = UDim2.fromOffset(0, 26)
	doll.BackgroundColor3 = THEME.panel2
	doll.BorderSizePixel = 0
	doll.Parent = colCenter
	local dc = Instance.new("UICorner")
	dc.CornerRadius = UDim.new(0, 4)
	dc.Parent = doll
	local ds = Instance.new("UIStroke")
	ds.Color = THEME.line
	ds.Thickness = 1
	ds.Parent = doll

	local function dollSlot(label: string, xScale: number, yScale: number, key: string)
		local f = Instance.new("Frame")
		f.Name = "Eq_" .. key
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(xScale, yScale)
		f.Size = UDim2.fromScale(0.28, 0.14)
		f.BackgroundColor3 = THEME.cell
		f.BorderSizePixel = 0
		f.Parent = doll
		local fc = Instance.new("UICorner")
		fc.CornerRadius = UDim.new(0, 3)
		fc.Parent = f
		local fs = Instance.new("UIStroke")
		fs.Color = THEME.line
		fs.Thickness = 1
		fs.Parent = f
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.Text = label
		t.TextColor3 = THEME.fgDim
		t.TextSize = 10
		t.Font = Enum.Font.Gotham
		t.TextWrapped = true
		t.Parent = f
	end
	dollSlot("ГОЛОВА", 0.5, 0.12, "head")
	dollSlot("ОРУЖИЕ 1", 0.14, 0.38, "weapon1")
	dollSlot("ТОРС", 0.5, 0.36, "chest")
	dollSlot("РЮКЗАК", 0.86, 0.32, "backpack")
	dollSlot("ОРУЖИЕ 2", 0.86, 0.48, "weapon2")
	dollSlot("НОГИ", 0.5, 0.62, "legs")
	dollSlot("ОБУВЬ", 0.5, 0.88, "boots")

	local stats = Instance.new("Frame")
	stats.Name = "Stats"
	stats.Size = UDim2.new(1, 0, 0.28, 0)
	stats.Position = UDim2.new(0, 0, 0.72, 0)
	stats.BackgroundColor3 = THEME.panel2
	stats.BorderSizePixel = 0
	stats.Parent = colCenter
	local sc = Instance.new("UICorner")
	sc.CornerRadius = UDim.new(0, 4)
	sc.Parent = stats
	local function statRow(y: number, k: string, v: string, color: Color3?)
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -20, 0, 22)
		row.Position = UDim2.new(0, 10, 0, y)
		row.BackgroundTransparency = 1
		row.Parent = stats
		local kl = Instance.new("TextLabel")
		kl.BackgroundTransparency = 1
		kl.Size = UDim2.fromScale(0.55, 1)
		kl.Text = k
		kl.TextColor3 = THEME.fgDim
		kl.Font = Enum.Font.Gotham
		kl.TextSize = 13
		kl.TextXAlignment = Enum.TextXAlignment.Left
		kl.Parent = row
		local vl = Instance.new("TextLabel")
		vl.BackgroundTransparency = 1
		vl.Size = UDim2.fromScale(0.45, 1)
		vl.Position = UDim2.fromScale(0.55, 0)
		vl.Text = v
		vl.TextColor3 = color or THEME.fg
		vl.Font = Enum.Font.GothamBold
		vl.TextSize = 13
		vl.TextXAlignment = Enum.TextXAlignment.Right
		vl.Parent = row
	end
	statRow(8, "Здоровье", "100 / 100", THEME.hp)
	statRow(30, "Выносливость", "100 / 100", THEME.stam)
	statRow(52, "Броня (сумма)", "0")
	local carry = Instance.new("TextLabel")
	carry.BackgroundTransparency = 1
	carry.Position = UDim2.new(0, 10, 0, 78)
	carry.Size = UDim2.new(1, -20, 0, 28)
	carry.Text = "В руках: 0 / 3 брёвен"
	carry.TextColor3 = THEME.fgDim
	carry.Font = Enum.Font.Gotham
	carry.TextSize = 12
	carry.TextXAlignment = Enum.TextXAlignment.Left
	carry.Parent = stats

	-- RIGHT: tabs + grid + hotbar + inspector
	local colRight = Instance.new("Frame")
	colRight.Name = "ColRight"
	colRight.Size = UDim2.fromScale(0.55, 1)
	colRight.BackgroundTransparency = 1
	colRight.LayoutOrder = 3
	colRight.Parent = rootFrame

	-- Tabs (visual only)
	local tabs = Instance.new("Frame")
	tabs.Name = "Tabs"
	tabs.Size = UDim2.new(1, 0, 0, 34)
	tabs.BackgroundColor3 = THEME.panel2
	tabs.BorderSizePixel = 0
	tabs.Parent = colRight
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(0, 4)
	tc.Parent = tabs
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 4)
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.Parent = tabs
	local tabPad = Instance.new("UIPadding")
	tabPad.PaddingLeft = UDim.new(0, 8)
	tabPad.Parent = tabs
	for i, name in { "Всё", "Ресурсы", "Расходники", "Экипировка", "Тактика" } do
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromOffset(80, 24)
		t.BackgroundTransparency = 1
		t.Text = name
		t.TextColor3 = if i == 1 then THEME.fg else THEME.fgDim
		t.Font = Enum.Font.GothamBold
		t.TextSize = 12
		t.Parent = tabs
		if i == 1 then
			local under = Instance.new("Frame")
			under.Size = UDim2.new(1, 0, 0, 2)
			under.Position = UDim2.new(0, 0, 1, -2)
			under.BackgroundColor3 = THEME.accent
			under.BorderSizePixel = 0
			under.Parent = t
		end
	end

	-- Grid wrap
	local gridWrap = Instance.new("Frame")
	gridWrap.Name = "GridWrap"
	gridWrap.Size = UDim2.new(1, 0, 0.55, 0)
	gridWrap.Position = UDim2.fromOffset(0, 42)
	gridWrap.BackgroundColor3 = THEME.panel2
	gridWrap.BorderSizePixel = 0
	gridWrap.Parent = colRight
	local gwc = Instance.new("UICorner")
	gwc.CornerRadius = UDim.new(0, 4)
	gwc.Parent = gridWrap
	local gws = Instance.new("UIStroke")
	gws.Color = THEME.line
	gws.Thickness = 1
	gws.Parent = gridWrap

	bagGrid = Instance.new("Frame")
	bagGrid.Name = "BagGrid"
	bagGrid.Position = UDim2.fromOffset(10, 10)
	bagGrid.Size = UDim2.new(1, -20, 0.72, -10)
	bagGrid.BackgroundTransparency = 1
	bagGrid.Parent = gridWrap
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(1 / BAG_COLS - 0.01, 0, 1 / BAG_ROWS - 0.02, 0)
	gridLayout.CellPadding = UDim2.fromScale(0.008, 0.015)
	gridLayout.FillDirectionMaxCells = BAG_COLS
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = bagGrid
	for i = 1, BAG_SIZE do
		local btn = makeCell("Slot" .. i, bagGrid)
		btn.LayoutOrder = i
		-- override absolute aspect: scale fill
		local aspect = btn:FindFirstChildOfClass("UIAspectRatioConstraint")
		if aspect then aspect:Destroy() end
		btn.Size = UDim2.fromScale(1, 1)
		wireSlot(btn, "bag", i)
	end

	-- Zipper separator
	local zipper = Instance.new("Frame")
	zipper.Size = UDim2.new(1, -20, 0, 8)
	zipper.Position = UDim2.new(0, 10, 0.74, 0)
	zipper.BackgroundColor3 = Color3.fromRGB(80, 60, 30)
	zipper.BorderSizePixel = 0
	zipper.Parent = gridWrap

	local hbCaption = Instance.new("TextLabel")
	hbCaption.BackgroundTransparency = 1
	hbCaption.Position = UDim2.new(0, 10, 0.78, 0)
	hbCaption.Size = UDim2.new(1, -20, 0, 16)
	hbCaption.Text = "↳  ХОТБАР — нижний ряд той же ложи"
	hbCaption.TextColor3 = THEME.fgDim
	hbCaption.Font = Enum.Font.Gotham
	hbCaption.TextSize = 11
	hbCaption.TextXAlignment = Enum.TextXAlignment.Left
	hbCaption.Parent = gridWrap

	invHotbarGrid = Instance.new("Frame")
	invHotbarGrid.Name = "InvHotbar"
	invHotbarGrid.Position = UDim2.new(0, 10, 0.84, 0)
	invHotbarGrid.Size = UDim2.new(1, -20, 0.14, 0)
	invHotbarGrid.BackgroundTransparency = 1
	invHotbarGrid.Parent = gridWrap
	local ihLayout = Instance.new("UIListLayout")
	ihLayout.FillDirection = Enum.FillDirection.Horizontal
	ihLayout.Padding = UDim.new(0.008, 0)
	ihLayout.Parent = invHotbarGrid
	for i = 1, HOTBAR_SIZE do
		local holder = Instance.new("Frame")
		holder.Name = "H" .. i
		holder.Size = UDim2.fromScale(1 / HOTBAR_SIZE - 0.01, 1)
		holder.BackgroundTransparency = 1
		holder.Parent = invHotbarGrid
		local btn = makeCell("Slot" .. i, holder)
		local num = Instance.new("TextLabel")
		num.Name = "Num"
		num.BackgroundTransparency = 1
		num.Position = UDim2.fromOffset(3, 1)
		num.Size = UDim2.fromOffset(14, 12)
		num.Text = tostring(i)
		num.TextColor3 = THEME.fgDim
		num.TextSize = 10
		num.Font = Enum.Font.GothamBold
		num.Parent = btn
		wireSlot(btn, "hotbar", i)
	end

	-- Inspector
	inspectorFrame = Instance.new("Frame")
	inspectorFrame.Name = "Inspector"
	inspectorFrame.Size = UDim2.new(1, 0, 0.28, 0)
	inspectorFrame.Position = UDim2.new(0, 0, 0.72, 0)
	inspectorFrame.BackgroundColor3 = THEME.panel2
	inspectorFrame.BorderSizePixel = 0
	inspectorFrame.Parent = colRight
	local ic = Instance.new("UICorner")
	ic.CornerRadius = UDim.new(0, 4)
	ic.Parent = inspectorFrame
	local is_ = Instance.new("UIStroke")
	is_.Color = THEME.line
	is_.Thickness = 1
	is_.Parent = inspectorFrame

	local iconBox = Instance.new("Frame")
	iconBox.Size = UDim2.fromOffset(56, 56)
	iconBox.Position = UDim2.fromOffset(12, 14)
	iconBox.BackgroundColor3 = THEME.cell
	iconBox.BorderSizePixel = 0
	iconBox.Parent = inspectorFrame
	local ibc = Instance.new("UICorner")
	ibc.CornerRadius = UDim.new(0, 4)
	ibc.Parent = iconBox

	inspectorName = Instance.new("TextLabel")
	inspectorName.BackgroundTransparency = 1
	inspectorName.Position = UDim2.fromOffset(80, 10)
	inspectorName.Size = UDim2.new(1, -200, 0, 22)
	inspectorName.Text = "—"
	inspectorName.TextColor3 = THEME.fg
	inspectorName.Font = Enum.Font.GothamBold
	inspectorName.TextSize = 15
	inspectorName.TextXAlignment = Enum.TextXAlignment.Left
	inspectorName.Parent = inspectorFrame

	inspectorDesc = Instance.new("TextLabel")
	inspectorDesc.BackgroundTransparency = 1
	inspectorDesc.Position = UDim2.fromOffset(80, 32)
	inspectorDesc.Size = UDim2.new(1, -200, 0, 36)
	inspectorDesc.Text = "Выберите предмет"
	inspectorDesc.TextColor3 = THEME.fgDim
	inspectorDesc.Font = Enum.Font.Gotham
	inspectorDesc.TextSize = 12
	inspectorDesc.TextWrapped = true
	inspectorDesc.TextXAlignment = Enum.TextXAlignment.Left
	inspectorDesc.TextYAlignment = Enum.TextYAlignment.Top
	inspectorDesc.Parent = inspectorFrame

	inspectorStats = Instance.new("TextLabel")
	inspectorStats.BackgroundTransparency = 1
	inspectorStats.Position = UDim2.fromOffset(80, 70)
	inspectorStats.Size = UDim2.new(1, -200, 0, 18)
	inspectorStats.Text = ""
	inspectorStats.TextColor3 = THEME.fgDim
	inspectorStats.Font = Enum.Font.Gotham
	inspectorStats.TextSize = 12
	inspectorStats.TextXAlignment = Enum.TextXAlignment.Left
	inspectorStats.Parent = inspectorFrame

	local wearBtn = Instance.new("TextButton")
	wearBtn.Size = UDim2.fromOffset(100, 30)
	wearBtn.Position = UDim2.new(1, -118, 0, 14)
	wearBtn.BackgroundColor3 = THEME.accent
	wearBtn.Text = "Надеть"
	wearBtn.TextColor3 = Color3.fromRGB(32, 20, 10)
	wearBtn.Font = Enum.Font.GothamBold
	wearBtn.TextSize = 13
	wearBtn.Parent = inspectorFrame
	local wbc = Instance.new("UICorner")
	wbc.CornerRadius = UDim.new(0, 3)
	wbc.Parent = wearBtn
	wearBtn.MouseButton1Click:Connect(function()
		if not selectedSlot then return end
		local list = if selectedSlot.container == "hotbar" then data.hotbar else data.bag
		local slot = list[selectedSlot.index]
		if not slot then return end
		local def = ItemsConfig.Items[slot.id]
		if def and def.equipSlot then
			equipment[def.equipSlot] = slot
			print("[Inventory] Equipped to", def.equipSlot, slot.id)
			-- visual feedback on doll
			local dollF = rootFrame:FindFirstChild("ColCenter")
			if dollF then
				local paper = dollF:FindFirstChild("Paperdoll")
				if paper then
					local eq = paper:FindFirstChild("Eq_" .. def.equipSlot)
					if eq then
						local t = eq:FindFirstChildWhichIsA("TextLabel")
						if t then
							t.Text = shortName(slot.id)
							t.TextColor3 = THEME.fg
						end
					end
				end
			end
		else
			print("[Inventory] Item not wearable")
		end
	end)

	local dropBtn = Instance.new("TextButton")
	dropBtn.Size = UDim2.fromOffset(100, 30)
	dropBtn.Position = UDim2.new(1, -118, 0, 50)
	dropBtn.BackgroundColor3 = THEME.panel
	dropBtn.Text = "Выбросить"
	dropBtn.TextColor3 = THEME.fgDim
	dropBtn.Font = Enum.Font.GothamBold
	dropBtn.TextSize = 13
	dropBtn.Parent = inspectorFrame
	local dbc = Instance.new("UICorner")
	dbc.CornerRadius = UDim.new(0, 3)
	dbc.Parent = dropBtn
	local dbs = Instance.new("UIStroke")
	dbs.Color = THEME.line
	dbs.Thickness = 1
	dbs.Parent = dropBtn
	dropBtn.MouseButton1Click:Connect(function()
		if not selectedSlot then return end
		local rem = getRemotes()
		if rem and rem.DropItem then
			rem.DropItem:FireServer(selectedSlot.container, selectedSlot.index)
		else
			-- local fallback: clear slot via Move to empty (server will need DropItem later)
			print("[Inventory] Drop requested", selectedSlot.container, selectedSlot.index)
		end
		selectedSlot = nil
		refreshAll()
	end)

	-- Close button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.Position = UDim2.new(1, -36, 0, 8)
	closeBtn.BackgroundColor3 = Color3.fromRGB(120, 45, 40)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = THEME.fg
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 14
	closeBtn.Parent = rootFrame
	local cbc2 = Instance.new("UICorner")
	cbc2.CornerRadius = UDim.new(0, 4)
	cbc2.Parent = closeBtn
	closeBtn.MouseButton1Click:Connect(function() setBagVisible(false) end)

	print("[Inventory] UI v0.6 Variant G built")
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
	interactFrame.BackgroundColor3 = THEME.panel
	interactFrame.BorderSizePixel = 0
	interactFrame.Parent = screenGui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = interactFrame
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -48, 0, 34)
	title.Position = UDim2.fromOffset(14, 8)
	title.BackgroundTransparency = 1
	title.Text = payload.title or "Объект"
	title.TextColor3 = THEME.fg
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
	info.TextColor3 = THEME.fgDim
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
			local holder = Instance.new("Frame")
			holder.BackgroundTransparency = 1
			holder.LayoutOrder = i
			holder.Parent = storageGrid
			local btn = makeCell("S" .. i, holder)
			btn.Size = UDim2.fromOffset(58, 58)
			local slot = storageSlotsData[i]
			if slot then
				local n = btn:FindFirstChild("Name") :: TextLabel?
				if n then n.Text = shortName(slot.id) end
				local c2 = btn:FindFirstChild("Count") :: TextLabel?
				if c2 then c2.Text = amountText(slot) end
			end
			wireSlot(btn, "storage", i)
		end
	end
end

local function onSync(payload: any)
	if typeof(payload) ~= "table" then return end
	data.bag = payload.bag or {}
	data.hotbar = payload.hotbar or {}
	data.equippedHotbarIndex = payload.equippedHotbarIndex or 1
	refreshAll()
end

local function tryInteract()
	if buildModeSafe() then return end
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

function buildModeSafe(): boolean
	-- soft check: if build mode is active, E is used for rotate in BuildingController
	return false
end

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

-- Single InputBegan handler: I / Tab toggles inventory (ignore processed for I only if needed)
UserInputService.InputBegan:Connect(function(input, gameProcessedEvent)
	-- Inventory toggle: prefer not processed, but also accept when not typing in a TextBox
	if input.KeyCode == Enum.KeyCode.I or input.KeyCode == Enum.KeyCode.Tab then
		if UserInputService:GetFocusedTextBox() then
			return
		end
		-- Always toggle even if processed was true for some core actions
		toggleBag()
		return
	end
	if gameProcessedEvent then return end
	if input.KeyCode == Enum.KeyCode.One then fireEquip(1)
	elseif input.KeyCode == Enum.KeyCode.Two then fireEquip(2)
	elseif input.KeyCode == Enum.KeyCode.Three then fireEquip(3)
	elseif input.KeyCode == Enum.KeyCode.Four then fireEquip(4)
	elseif input.KeyCode == Enum.KeyCode.Five then fireEquip(5)
	elseif input.KeyCode == Enum.KeyCode.Six then fireEquip(6)
	elseif input.KeyCode == Enum.KeyCode.Seven then fireEquip(7)
	elseif input.KeyCode == Enum.KeyCode.Eight then fireEquip(8)
	elseif input.KeyCode == Enum.KeyCode.Nine then fireEquip(9)
	elseif input.KeyCode == Enum.KeyCode.E then
		if not invOpen then tryInteract() end
	elseif input.KeyCode == Enum.KeyCode.Escape then
		closeInteract()
		setBagVisible(false)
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
		if dragFrom then
			task.defer(function()
				if dragFrom then cancelDrag() end
			end)
		end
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
					local holder = storageGrid:FindFirstChild("H" .. i) or storageGrid
					local btn = (holder :: Instance):FindFirstChild("S" .. i) :: TextButton?
					if not btn then btn = storageGrid:FindFirstChild("S" .. i) :: TextButton? end
					if btn then
						local slot = storageSlotsData[i]
						local n = btn:FindFirstChild("Name") :: TextLabel?
						if n then n.Text = if slot then shortName(slot.id) else "" end
						local c2 = btn:FindFirstChild("Count") :: TextLabel?
						if c2 then c2.Text = amountText(slot) end
					end
				end
			end
		end)
	end
end)

player.CharacterAdded:Connect(function()
	task.wait(0.3)
	if not playerGui:FindFirstChild("YellowZoneInventory") then
		buildUI()
	end
	setBagVisible(false)
end)

print("[InventoryController] v0.6 Variant G · I/Tab · drag layer · inspector")
