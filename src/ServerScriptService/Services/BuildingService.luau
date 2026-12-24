--!strict
--[[
	BuildingService v0.4
	place / upgrade / demolish / doorway П / door / ramp45 / ladder both faces
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")

local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)
local SocketMath = require(ReplicatedStorage.Shared.Building.SocketMath)

local BuildingService = {}
BuildingService.__index = BuildingService

local pieces: { [string]: any } = {}
local locks: { [string]: any } = {}
local toolCupboards: { [string]: any } = {}
local storages: { [string]: { { id: string, amount: number }? } } = {}
-- doorwayId -> doorPieceId
local doorwayDoors: { [string]: string } = {}

local TAG_PIECE = "BuildingPiece"
local TAG_TC = "ToolCupboard"
local TAG_DOOR = "BuildingDoor"
local TAG_INTERACT = "Interactable"
local TAG_DOORWAY = "DoorwayFrame"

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


local occupiedEdges: { [string]: boolean } = {}

function BuildingService:GetPiecesMap(): { [string]: any }
	return pieces
end

function BuildingService:GetOccupiedEdges(): { [string]: boolean }
	return occupiedEdges
end

function BuildingService:FindNearestDoorway(cframe: CFrame): (string?, CFrame?)
	local bestId: string? = nil
	local bestCf: CFrame? = nil
	local bestDist = 4.5
	for id, p in pieces do
		if p.pieceId == "wall_doorway" then
			local d = (p.cframe.Position - cframe.Position).Magnitude
			if d < bestDist then
				bestDist = d
				bestId = id
				bestCf = p.cframe
			end
		end
	end
	return bestId, bestCf
end

function BuildingService:CanSupport(pieceId: string, cframe: CFrame): (boolean, string?)
	local def = BuildingConfig.Pieces[pieceId]
	if not def then
		return false, "Unknown piece"
	end
	if def.requiresFrame then
		local doorwayId = self:FindNearestDoorway(cframe)
		if not doorwayId then
			return false, "Door needs a doorway frame"
		end
		if doorwayDoors[doorwayId] then
			return false, "Doorway already has a door"
		end
		return true, nil
	end
	if def.canPlaceOnGround or def.snapMode == "free" or def.kind == "Foundation" then
		return true, nil
	end
	-- Socket / stability based support
	local candidates = SocketMath.FindCandidates(pieceId, cframe.Position, pieces, occupiedEdges)
	local best, ok = SocketMath.PickBest(candidates, cframe.Position, BuildingConfig.Rules.CellSize * 2.5)
	if best and ok then
		return true, nil
	end
	-- Fallback: any nearby structure within 2 cells (allows floor-to-floor)
	local cell = BuildingConfig.Rules.CellSize
	for _, p in pieces do
		if (p.cframe.Position - cframe.Position).Magnitude < cell * 2.2 then
			return true, nil
		end
	end
	if next(pieces) == nil and def.kind == "Foundation" then
		return true, nil
	end
	return false, "No socket / support nearby"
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
	door_wood = Color3.fromRGB(95, 60, 30),
	door_metal = Color3.fromRGB(90, 95, 105),
}

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material or Enum.Material.WoodPlanks
	p.Parent = parent
	return p
end

-- П-проём: два столба + верхняя перемычка, центр и низ свободны
local function buildDoorwayVisual(model: Model, cframe: CFrame, color: Color3)
	local cell = BuildingConfig.Rules.CellSize
	local thick = 1.2
	local openW = 4.4
	local openH = 8.5
	local side = (cell - openW) / 2
	local lintelH = cell - openH

	local left = part("PostL", Vector3.new(side, cell, thick), cframe * CFrame.new(-(openW / 2 + side / 2), 0, 0), color, Enum.Material.WoodPlanks, model)
	part("PostR", Vector3.new(side, cell, thick), cframe * CFrame.new(openW / 2 + side / 2, 0, 0), color, Enum.Material.WoodPlanks, model)
	local lintelY = (cell / 2) - lintelH / 2
	part("Lintel", Vector3.new(openW + 0.05, lintelH, thick), cframe * CFrame.new(0, lintelY, 0), color, Enum.Material.WoodPlanks, model)

	model.PrimaryPart = left
	local sensor = part("FrameSensor", Vector3.new(cell * 0.95, cell * 0.95, thick * 0.5), cframe, color, Enum.Material.WoodPlanks, model)
	sensor.Transparency = 1
	sensor.CanCollide = false
end

-- Окно: стена с прямоугольным вырезом
local function buildWindowVisual(model: Model, cframe: CFrame, color: Color3)
	local cell = BuildingConfig.Rules.CellSize
	local thick = 1.2
	local winW, winH = 5, 4
	local sillH = 3.5

	-- bottom sill band
	part("Sill", Vector3.new(cell, sillH, thick), cframe * CFrame.new(0, -cell / 2 + sillH / 2, 0), color, Enum.Material.WoodPlanks, model)
	-- top band
	local topH = cell - sillH - winH
	part("Top", Vector3.new(cell, topH, thick), cframe * CFrame.new(0, cell / 2 - topH / 2, 0), color, Enum.Material.WoodPlanks, model)
	-- left / right of window
	local sideW = (cell - winW) / 2
	local midY = -cell / 2 + sillH + winH / 2
	local left = part("SideL", Vector3.new(sideW, winH, thick), cframe * CFrame.new(-(winW / 2 + sideW / 2), midY, 0), color, Enum.Material.WoodPlanks, model)
	part("SideR", Vector3.new(sideW, winH, thick), cframe * CFrame.new(winW / 2 + sideW / 2, midY, 0), color, Enum.Material.WoodPlanks, model)
	model.PrimaryPart = left
end

-- Рама (пустой каркас)
local function buildFrameVisual(model: Model, cframe: CFrame, color: Color3)
	local cell = BuildingConfig.Rules.CellSize
	local thick = 1.2
	local beam = 1.0
	part("Bot", Vector3.new(cell, beam, thick), cframe * CFrame.new(0, -cell / 2 + beam / 2, 0), color, Enum.Material.WoodPlanks, model)
	part("Top", Vector3.new(cell, beam, thick), cframe * CFrame.new(0, cell / 2 - beam / 2, 0), color, Enum.Material.WoodPlanks, model)
	local left = part("Left", Vector3.new(beam, cell - beam * 2, thick), cframe * CFrame.new(-cell / 2 + beam / 2, 0, 0), color, Enum.Material.WoodPlanks, model)
	part("Right", Vector3.new(beam, cell - beam * 2, thick), cframe * CFrame.new(cell / 2 - beam / 2, 0, 0), color, Enum.Material.WoodPlanks, model)
	model.PrimaryPart = left
end

-- Дверь: панель + рама + ручка
local function buildDoorVisual(model: Model, cframe: CFrame, color: Color3, metal: boolean)
	local mat = if metal then Enum.Material.Metal else Enum.Material.Wood
	local panel = part("Panel", Vector3.new(4.0, 8.0, 0.28), cframe, color, mat, model)
	model.PrimaryPart = panel
	-- frame strips
	local edge = if metal then Color3.fromRGB(60, 65, 70) else Color3.fromRGB(70, 45, 25)
	part("FrameL", Vector3.new(0.25, 8.2, 0.4), cframe * CFrame.new(-2.05, 0, 0), edge, mat, model)
	part("FrameR", Vector3.new(0.25, 8.2, 0.4), cframe * CFrame.new(2.05, 0, 0), edge, mat, model)
	part("FrameT", Vector3.new(4.3, 0.25, 0.4), cframe * CFrame.new(0, 4.05, 0), edge, mat, model)
	part("FrameB", Vector3.new(4.3, 0.25, 0.4), cframe * CFrame.new(0, -4.05, 0), edge, mat, model)
	-- handle
	local handleCol = if metal then Color3.fromRGB(200, 180, 60) else Color3.fromRGB(40, 40, 40)
	part("Handle", Vector3.new(0.2, 0.7, 0.55), cframe * CFrame.new(1.4, 0, 0.35), handleCol, Enum.Material.SmoothPlastic, model)
end

-- 45° пандус на весь cell
local function buildRampVisual(model: Model, cframe: CFrame, color: Color3)
	local cell = BuildingConfig.Rules.CellSize
	local wedge = Instance.new("WedgePart")
	wedge.Name = "Ramp"
	wedge.Size = Vector3.new(cell * 0.95, cell, cell * 0.95)
	-- WedgePart slope faces -Z by default; orient so climb goes along local -Z of placement
	wedge.CFrame = cframe * CFrame.Angles(0, math.rad(180), 0)
	wedge.Anchored = true
	wedge.Color = color
	wedge.Material = Enum.Material.WoodPlanks
	wedge.Parent = model
	model.PrimaryPart = wedge
end

local function buildWallLadderVisual(model: Model, cframe: CFrame, color: Color3)
	-- Rails against wall; rungs protrude on +local Z (climb face).
	-- SocketMath orients +Z away from wall core so steps are usable from outside and inside.
	local cell = BuildingConfig.Rules.CellSize
	local rails = part("Rails", Vector3.new(2, cell * 0.95, 0.2), cframe, color, Enum.Material.Wood, model)
	model.PrimaryPart = rails
	for i = 1, 7 do
		local t = (i - 0.5) / 7
		part(
			"Rung" .. i,
			Vector3.new(1.65, 0.16, 0.4),
			cframe * CFrame.new(0, (t - 0.5) * cell * 0.88, 0.28),
			color,
			Enum.Material.Wood,
			model
		)
	end
end

local function addHpBillboard(primary: BasePart, text: string, height: number)
	local bb = Instance.new("BillboardGui")
	bb.Name = "HPGui"
	bb.Size = UDim2.fromOffset(110, 22)
	bb.StudsOffset = Vector3.new(0, height / 2 + 1.2, 0)
	bb.AlwaysOnTop = true
	bb.Parent = primary
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.5
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.Text = text
	label.Parent = bb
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
	if (pos - cframe.Position).Magnitude > BuildingConfig.Rules.MaxBuildDistance + 16 then
		return false, "Too far"
	end

	if not self:HasPrivilege(player, cframe.Position) then
		return false, "No building privilege (enemy TC)"
	end

	-- doors snap into doorway frame cframe
	local parentDoorwayId: string? = nil
	if def.requiresFrame then
		local dId, dCf = self:FindNearestDoorway(cframe)
		if not dId or not dCf then
			return false, "Door needs a doorway frame"
		end
		if doorwayDoors[dId] then
			return false, "Doorway already has a door"
		end
		parentDoorwayId = dId
		-- place door centered in doorway opening, slightly forward
		cframe = dCf * CFrame.new(0, -1.5, 0)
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

	local stability = 1.0
	local candidates = SocketMath.FindCandidates(pieceId, cframe.Position, pieces, occupiedEdges)
	local best, ok = SocketMath.PickBest(candidates, cframe.Position)
	if best then
		stability = best.stability
		if best.occupiedKey then
			occupiedEdges[best.occupiedKey] = true
		end
	end
	if not SocketMath.IsPlaceable(stability) and def.kind ~= "Foundation" and def.snapMode ~= "free" then
		return false, "Stability too low"
	end

	-- Prevent wall-inside-wall: same center + similar orientation
	if def.kind == "Wall" or def.kind == "WallDoorway" or def.kind == "WallWindow" or def.kind == "WallFrame" then
		for _, other in pieces do
			local odef = BuildingConfig.Pieces[other.pieceId]
			if odef and (odef.kind == "Wall" or odef.kind == "WallDoorway" or odef.kind == "WallWindow" or odef.kind == "WallFrame") then
				if (other.cframe.Position - cframe.Position).Magnitude < 1.5 then
					return false, "Socket occupied"
				end
			end
		end
	end

	local state = {
		id = id,
		pieceId = pieceId,
		grade = grade,
		hp = hp,
		maxHp = hp,
		ownerUserId = player.UserId,
		cframe = cframe,
		stability = stability,
		softSideOutward = softSideOutward or false,
		lockId = nil,
		placeCost = cost,
		interactable = def.interactable == true,
		storageSlots = def.storageSlots,
		workbenchLevel = def.workbenchLevel,
		interactText = def.interactText,
		parentDoorwayId = parentDoorwayId,
	}
	pieces[id] = state
	if parentDoorwayId then
		doorwayDoors[parentDoorwayId] = id
	end

	local model = Instance.new("Model")
	model.Name = (def.displayName or pieceId) .. "_" .. id:sub(1, 8)
	model:SetAttribute("PieceId", id)
	model:SetAttribute("PieceType", pieceId)
	model:SetAttribute("Grade", grade)
	model:SetAttribute("HP", hp)
	model:SetAttribute("MaxHP", hp)
	model:SetAttribute("OwnerUserId", player.UserId)
	model:SetAttribute("Stability", math.floor(stability * 100 + 0.5))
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
	local visual = def.visual

	if visual == "doorway" then
		buildDoorwayVisual(model, cframe, color)
		CollectionService:AddTag(model, TAG_DOORWAY)
	elseif visual == "window" then
		buildWindowVisual(model, cframe, color)
	elseif visual == "frame" then
		buildFrameVisual(model, cframe, color)
	elseif visual == "door" then
		buildDoorVisual(model, cframe, color, pieceId == "door_metal")
		model:SetAttribute("IsOpen", false)
		CollectionService:AddTag(model, TAG_DOOR)
	elseif visual == "ramp45" then
		buildRampVisual(model, cframe, color)
	elseif pieceId == "wall_ladder" then
		buildWallLadderVisual(model, cframe, color)
	else
		local p = part("Primary", def.size, cframe, color, Enum.Material.WoodPlanks, model)
		if def.kind == "Furnace" then
			p.Material = Enum.Material.Brick
		elseif def.kind == "Workbench" or def.kind == "Crate" then
			p.Material = Enum.Material.Wood
		elseif def.kind == "Foundation" then
			p.Material = Enum.Material.Concrete
		end
		model.PrimaryPart = p
	end

	local primary = model.PrimaryPart
	if primary then
		local label
		if def.interactable then
			label = string.format("%s | %d/%d", def.interactText or def.displayName, hp, hp)
		elseif def.kind == "Door" then
			label = string.format("Door %d/%d", hp, hp)
		else
			label = string.format("%s %d/%d", grade, hp, hp)
		end
		addHpBillboard(primary, label, def.size and def.size.Y or 8)
	end

	CollectionService:AddTag(model, TAG_PIECE)
	if def.kind == "ToolCupboard" then
		CollectionService:AddTag(model, TAG_TC)
		toolCupboards[id] = {
			id = id,
			ownerUserId = player.UserId,
			authorized = { [player.UserId] = true },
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
	local def = BuildingConfig.Pieces[state.pieceId]
	if def and def.interactable then
		return false, "Cannot upgrade deployable"
	end
	if def and def.kind == "Door" then
		return false, "Cannot upgrade door this way"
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
				local col = GRADE_COLORS[nextGrade]
				for _, ch in model:GetDescendants() do
					if ch:IsA("BasePart") and ch.Transparency < 1 then
						ch.Color = col
					end
				end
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

	if state.parentDoorwayId then
		doorwayDoors[state.parentDoorwayId] = nil
	end
	-- if demolishing doorway that has door, also remove door
	if state.pieceId == "wall_doorway" and doorwayDoors[pieceInstanceId] then
		local doorId = doorwayDoors[pieceInstanceId]
		doorwayDoors[pieceInstanceId] = nil
		if doorId and pieces[doorId] then
			for _, model in CollectionService:GetTagged(TAG_PIECE) do
				if model:GetAttribute("PieceId") == doorId then
					model:Destroy()
					break
				end
			end
			pieces[doorId] = nil
		end
	end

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
				local angle = BuildingConfig.Rules.DoorOpenAngle
				-- hinge on left (-X local): swing around left edge
				local hingeOffset = CFrame.new(-2.1, 0, 0)
				if not isOpen then
					-- open
					local base = state.cframe
					model:PivotTo(base * hingeOffset * CFrame.Angles(0, math.rad(angle), 0) * hingeOffset:Inverse())
				else
					model:PivotTo(state.cframe)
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
						if state.pieceId:find("door") then
							prefix = "Door"
						end
						label.Text = string.format("%s %d/%d", prefix, state.hp, state.maxHp)
					end
				end
			end
			if state.hp <= 0 then
				if state.parentDoorwayId then
					doorwayDoors[state.parentDoorwayId] = nil
				end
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
	print("[BuildingService] Ready v0.4")
end

return BuildingService
