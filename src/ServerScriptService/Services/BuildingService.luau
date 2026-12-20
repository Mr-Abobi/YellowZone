--!strict
--[[
	BuildingService v0.3 — place / upgrade / demolish / edge-snap walls / stairs /
	deployables (furnace, workbench, crate) + storage state.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)

local BuildingService = {}
BuildingService.__index = BuildingService

local pieces: { [string]: any } = {}
local locks: { [string]: any } = {}
local toolCupboards: { [string]: any } = {}
-- storage for crates / furnaces: pieceId -> { slots }
local storages: { [string]: { { id: string, amount: number }? } } = {}

local TAG_PIECE = "BuildingPiece"
local TAG_TC = "ToolCupboard"
local TAG_DOOR = "BuildingDoor"
local TAG_INTERACT = "Interactable"

local InventoryServiceRef: any = nil

function BuildingService:SetInventoryService(svc: any)
	InventoryServiceRef = svc
end

local function newId(): string
	return HttpService:GenerateGUID(false)
end

local function getPlayerPosition(player: Player): Vector3?
	local char = player.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return hrp and hrp.Position
end

local function takeCost(player: Player, cost: { [string]: number }): boolean
	if InventoryServiceRef then
		return InventoryServiceRef:TakeCost(player, cost)
	end
	return true
end

local function refundPartial(player: Player, cost: { [string]: number }, mult: number)
	if not InventoryServiceRef then return end
	for itemId, amount in cost do
		local give = math.floor(amount * mult)
		if give > 0 then
			InventoryServiceRef:Add(player, itemId, give)
		end
	end
end

function BuildingService:HasPrivilege(player: Player, position: Vector3): boolean
	local userId = player.UserId
	for _, tc in toolCupboards do
		local dist = (tc.cframe.Position - position).Magnitude
		if dist <= (tc.radius or BuildingConfig.Rules.TCPrivilegeRadius) then
			if tc.authorized[userId] then
				return true
			end
			if BuildingConfig.Rules.BlockBuildInEnemyTC then
				return false
			end
		end
	end
	return true
end

function BuildingService:CanSupport(pieceId: string, cframe: CFrame): (boolean, string?)
	local def = BuildingConfig.Pieces[pieceId]
	if not def then
		return false, "Unknown piece"
	end
	if def.requiresFrame then
		for _, p in pieces do
			if p.pieceId == "wall_doorway" then
				if (p.cframe.Position - cframe.Position).Magnitude < 6 then
					return true, nil
				end
			end
		end
		return false, "Door requires doorway frame"
	end
	if def.canPlaceOnGround and not def.requiresSupport then
		return true, nil
	end
	if def.requiresSupport then
		for _, p in pieces do
			if (p.cframe.Position - cframe.Position).Magnitude < BuildingConfig.Rules.CellSize * 1.4 then
				return true, nil
			end
		end
		if pieceId == "foundation" then
			return true, nil
		end
		-- wall_ladder needs a wall nearby
		if pieceId == "wall_ladder" then
			for _, p in pieces do
				if p.pieceId == "wall" or p.pieceId == "wall_doorway" or p.pieceId == "wall_window" then
					if (p.cframe.Position - cframe.Position).Magnitude < BuildingConfig.Rules.CellSize * 0.8 then
						return true, nil
					end
				end
			end
			return false, "Wall ladder needs a wall"
		end
		return false, "No support nearby (place foundation first)"
	end
	return true, nil
end

local GRADE_COLORS = {
	Twig = Color3.fromRGB(180, 140, 90),
	Wood = Color3.fromRGB(120, 80, 40),
	Stone = Color3.fromRGB(110, 110, 110),
	Metal = Color3.fromRGB(160, 160, 170),
	Armored = Color3.fromRGB(70, 70, 80),
}

local DEPLOY_COLORS = {
	furnace = Color3.fromRGB(90, 70, 55),
	workbench_1 = Color3.fromRGB(100, 75, 45),
	workbench_2 = Color3.fromRGB(80, 85, 95),
	crate = Color3.fromRGB(130, 95, 55),
	wall_ladder = Color3.fromRGB(140, 110, 70),
	floor_hatch = Color3.fromRGB(100, 80, 50),
}

local function buildStairsVisual(model: Model, cframe: CFrame, color: Color3)
	-- 4 ступени вместо куба
	local steps = 4
	local totalH = BuildingConfig.Rules.CellSize
	local stepH = totalH / steps
	local depth = BuildingConfig.Rules.CellSize * 0.55
	local width = BuildingConfig.Rules.CellSize * 0.9
	local stepDepth = depth / steps
	for i = 1, steps do
		local p = Instance.new("Part")
		p.Name = "Step" .. i
		p.Size = Vector3.new(width, stepH * 0.95, stepDepth * 0.95)
		local y = (i - 0.5) * stepH
		local z = depth / 2 - (i - 0.5) * stepDepth
		p.CFrame = cframe * CFrame.new(0, y - totalH / 2, z - depth / 2 + stepDepth / 2)
		p.Anchored = true
		p.Color = color
		p.Material = Enum.Material.Wood
		p.Parent = model
		if i == 1 then
			model.PrimaryPart = p
		end
	end
end

local function buildWallLadderVisual(model: Model, cframe: CFrame, color: Color3)
	local rails = Instance.new("Part")
	rails.Name = "Rails"
	rails.Size = Vector3.new(2, BuildingConfig.Rules.CellSize * 0.95, 0.25)
	rails.CFrame = cframe
	rails.Anchored = true
	rails.Color = color
	rails.Material = Enum.Material.Wood
	rails.Parent = model
	model.PrimaryPart = rails
	for i = 1, 5 do
		local rung = Instance.new("Part")
		rung.Name = "Rung" .. i
		rung.Size = Vector3.new(1.6, 0.2, 0.35)
		local t = (i - 0.5) / 5
		rung.CFrame = cframe * CFrame.new(0, (t - 0.5) * BuildingConfig.Rules.CellSize * 0.9, 0.2)
		rung.Anchored = true
		rung.Color = color
		rung.Parent = model
	end
end

function BuildingService:PlacePiece(player: Player, pieceId: string, cframe: CFrame, softSideOutward: boolean?): (boolean, string?)
	local def = BuildingConfig.Pieces[pieceId]
	if not def then
		return false, "Unknown piece"
	end

	local pos = getPlayerPosition(player)
	if not pos then
		return false, "No character"
	end
	if (pos - cframe.Position).Magnitude > BuildingConfig.Rules.MaxBuildDistance + 14 then
		return false, "Too far"
	end

	if not self:HasPrivilege(player, cframe.Position) then
		return false, "No building privilege (enemy TC)"
	end

	local okSupport, supportErr = self:CanSupport(pieceId, cframe)
	if not okSupport then
		return false, supportErr
	end

	local cost = def.placeCost or def.placeCostTwig or { wood = 50 }
	if not takeCost(player, cost) then
		return false, "Not enough resources"
	end

	local id = newId()
	local grade = def.grade or "Twig"
	local hp = def.baseHp or BuildingConfig.GetHpForGrade(grade)

	local state = {
		id = id,
		pieceId = pieceId,
		grade = grade,
		hp = hp,
		maxHp = hp,
		ownerUserId = player.UserId,
		clanId = nil,
		cframe = cframe,
		softSideOutward = softSideOutward or false,
		lockId = nil,
		placeCost = cost,
		interactable = def.interactable == true,
		storageSlots = def.storageSlots,
		workbenchLevel = def.workbenchLevel,
		interactText = def.interactText,
	}
	pieces[id] = state

	local model = Instance.new("Model")
	model.Name = (def.displayName or pieceId) .. "_" .. id:sub(1, 8)
	model:SetAttribute("PieceId", id)
	model:SetAttribute("PieceType", pieceId)
	model:SetAttribute("Grade", grade)
	model:SetAttribute("HP", hp)
	model:SetAttribute("MaxHP", hp)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("SoftSideOutward", state.softSideOutward)
	if def.interactable then
		model:SetAttribute("Interactable", true)
		model:SetAttribute("InteractText", def.interactText or def.displayName)
		if def.workbenchLevel then
			model:SetAttribute("WorkbenchLevel", def.workbenchLevel)
		end
		if def.storageSlots then
			model:SetAttribute("StorageSlots", def.storageSlots)
			storages[id] = table.create(def.storageSlots)
		end
	end
	if def.climbable then
		model:SetAttribute("Climbable", true)
	end

	local color = DEPLOY_COLORS[pieceId] or GRADE_COLORS[grade] or GRADE_COLORS.Twig

	if def.visual == "stairs" then
		buildStairsVisual(model, cframe, color)
	elseif pieceId == "wall_ladder" then
		buildWallLadderVisual(model, cframe, color)
	else
		local part = Instance.new("Part")
		part.Name = "Primary"
		part.Size = def.size
		part.CFrame = cframe
		part.Anchored = true
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Color = color
		if def.kind == "Furnace" then
			part.Material = Enum.Material.Brick
		elseif def.kind == "Workbench" or def.kind == "Crate" then
			part.Material = Enum.Material.Wood
		else
			part.Material = Enum.Material.WoodPlanks
		end
		part.Parent = model
		model.PrimaryPart = part

		-- doorway hole (simple): thinner middle strip via second part opacity? keep solid for now
		if pieceId == "wall_doorway" then
			part.Transparency = 0.15
			local frame = Instance.new("Part")
			frame.Name = "DoorFrameHint"
			frame.Size = Vector3.new(4, 8, 1.6)
			frame.CFrame = cframe
			frame.Anchored = true
			frame.CanCollide = false
			frame.Transparency = 0.6
			frame.Color = Color3.fromRGB(40, 40, 40)
			frame.Parent = model
		end
	end

	-- Billboard HP
	local primary = model.PrimaryPart
	if primary then
		local bb = Instance.new("BillboardGui")
		bb.Name = "HPGui"
		bb.Size = UDim2.fromOffset(100, 22)
		bb.StudsOffset = Vector3.new(0, (def.size and def.size.Y or 4) / 2 + 1.2, 0)
		bb.AlwaysOnTop = true
		bb.Parent = primary
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeTransparency = 0.5
		label.Font = Enum.Font.GothamBold
		label.TextSize = 12
		if def.interactable then
			label.Text = string.format("%s | %d/%d", def.interactText or def.displayName, hp, hp)
		else
			label.Text = string.format("%s %d/%d", grade, hp, hp)
		end
		label.Parent = bb
	end

	CollectionService:AddTag(model, TAG_PIECE)
	if def.kind == "Door" then
		CollectionService:AddTag(model, TAG_DOOR)
		model:SetAttribute("IsOpen", false)
	end
	if def.kind == "ToolCupboard" then
		CollectionService:AddTag(model, TAG_TC)
		toolCupboards[id] = {
			id = id,
			ownerUserId = player.UserId,
			authorized = { [player.UserId] = true },
			upkeep = {},
			radius = def.radius or BuildingConfig.Rules.TCPrivilegeRadius,
			cframe = cframe,
		}
		model:SetAttribute("TCId", id)
	end
	if def.interactable then
		CollectionService:AddTag(model, TAG_INTERACT)
	end

	local folder = workspace:FindFirstChild("Buildings")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Buildings"
		folder.Parent = workspace
	end
	model.Parent = folder

	print(string.format("[Build] %s placed %s (%s) id=%s", player.Name, pieceId, grade, id:sub(1, 8)))
	return true, id
end

function BuildingService:UpgradePiece(player: Player, pieceInstanceId: string): (boolean, string?)
	local state = pieces[pieceInstanceId]
	if not state then
		return false, "Piece not found"
	end
	if not self:HasPrivilege(player, state.cframe.Position) then
		return false, "No privilege"
	end
	-- deployables don't grade-upgrade
	local def = BuildingConfig.Pieces[state.pieceId]
	if def and (def.interactable or def.grade) then
		if def.interactable and not BuildingConfig.Grades[state.grade] then
			return false, "Cannot upgrade deployable"
		end
	end

	local nextGrade = BuildingConfig.NextGrade(state.grade)
	if not nextGrade then
		return false, "Max grade"
	end

	local cost = BuildingConfig.GetUpgradeCost(nextGrade, state.pieceId)
	if not takeCost(player, cost) then
		return false, "Not enough resources"
	end

	state.grade = nextGrade
	state.maxHp = BuildingConfig.GetHpForGrade(nextGrade)
	state.hp = state.maxHp

	for _, model in CollectionService:GetTagged(TAG_PIECE) do
		if model:GetAttribute("PieceId") == pieceInstanceId then
			model:SetAttribute("Grade", nextGrade)
			model:SetAttribute("HP", state.hp)
			model:SetAttribute("MaxHP", state.maxHp)
			local primary = model.PrimaryPart
			if primary then
				primary.Color = GRADE_COLORS[nextGrade] or primary.Color
				local bb = primary:FindFirstChild("HPGui")
				if bb then
					local label = bb:FindFirstChildWhichIsA("TextLabel")
					if label then
						label.Text = string.format("%s %d/%d", nextGrade, state.hp, state.maxHp)
					end
				end
			end
			break
		end
	end

	print(string.format("[Build] %s upgraded %s -> %s", player.Name, pieceInstanceId:sub(1, 8), nextGrade))
	return true, nextGrade
end

function BuildingService:DemolishPiece(player: Player, pieceInstanceId: string): (boolean, string?)
	local state = pieces[pieceInstanceId]
	if not state then
		return false, "Piece not found"
	end
	if not self:HasPrivilege(player, state.cframe.Position) and state.ownerUserId ~= player.UserId then
		return false, "No privilege"
	end

	local cost = state.placeCost or { wood = 50 }
	refundPartial(player, cost, 0.5)

	for _, model in CollectionService:GetTagged(TAG_PIECE) do
		if model:GetAttribute("PieceId") == pieceInstanceId then
			model:Destroy()
			break
		end
	end
	pieces[pieceInstanceId] = nil
	storages[pieceInstanceId] = nil
	if toolCupboards[pieceInstanceId] then
		toolCupboards[pieceInstanceId] = nil
	end

	print(string.format("[Build] %s demolished %s (50%% refund)", player.Name, pieceInstanceId:sub(1, 8)))
	return true, nil
end

function BuildingService:ToggleDoor(player: Player, pieceInstanceId: string): (boolean, string?)
	local state = pieces[pieceInstanceId]
	if not state then
		return false, "Not found"
	end
	local def = BuildingConfig.Pieces[state.pieceId]
	if not def or def.kind ~= "Door" then
		return false, "Not a door"
	end
	if state.lockId then
		local lock = locks[state.lockId]
		if lock and not lock.authorized[player.UserId] then
			return false, "Locked"
		end
	end
	for _, model in CollectionService:GetTagged(TAG_DOOR) do
		if model:GetAttribute("PieceId") == pieceInstanceId then
			local isOpen = model:GetAttribute("IsOpen") == true
			model:SetAttribute("IsOpen", not isOpen)
			local primary = model.PrimaryPart
			if primary then
				if not isOpen then
					primary.CFrame = primary.CFrame * CFrame.Angles(0, math.rad(90), 0)
				else
					primary.CFrame = primary.CFrame * CFrame.Angles(0, math.rad(-90), 0)
				end
			end
			return true, nil
		end
	end
	return false, "Model missing"
end

function BuildingService:DamagePiece(pieceInstanceId: string, damage: number): boolean
	local state = pieces[pieceInstanceId]
	if not state then
		return false
	end
	state.hp = math.max(0, state.hp - damage)
	for _, model in CollectionService:GetTagged(TAG_PIECE) do
		if model:GetAttribute("PieceId") == pieceInstanceId then
			model:SetAttribute("HP", state.hp)
			local primary = model.PrimaryPart
			if primary then
				local bb = primary:FindFirstChild("HPGui")
				if bb then
					local label = bb:FindFirstChildWhichIsA("TextLabel")
					if label then
						local prefix = state.interactText or state.grade
						label.Text = string.format("%s %d/%d", prefix, state.hp, state.maxHp)
					end
				end
			end
			if state.hp <= 0 then
				model:Destroy()
				pieces[pieceInstanceId] = nil
				storages[pieceInstanceId] = nil
			end
			return true
		end
	end
	return true
end

function BuildingService:GetPieceState(pieceInstanceId: string): any?
	return pieces[pieceInstanceId]
end

function BuildingService:GetStorage(pieceInstanceId: string): { { id: string, amount: number }? }?
	return storages[pieceInstanceId]
end

function BuildingService:SetStorageSlot(pieceInstanceId: string, index: number, slot: { id: string, amount: number }?)
	local st = storages[pieceInstanceId]
	if not st then return end
	st[index] = slot
end

function BuildingService:Init()
	local folder = workspace:FindFirstChild("Buildings")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Buildings"
		folder.Parent = workspace
	end
	print("[BuildingService] Ready v0.3 (edge-snap, stairs, deployables, storage)")
end

return BuildingService
