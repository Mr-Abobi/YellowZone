--!strict
--[[
	BuildingService — стройка Rust-style: place / upgrade / demolish / doors / TC.
	Ресурсы списываются через InventoryService.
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

local TAG_PIECE = "BuildingPiece"
local TAG_TC = "ToolCupboard"
local TAG_DOOR = "BuildingDoor"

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
	return true -- fallback без инвентаря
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
		if next(pieces) == nil then
			-- первая стена без фундамента — разрешим для теста, но лучше foundation
			if pieceId == "foundation" then
				return true, nil
			end
		end
		for _, p in pieces do
			if (p.cframe.Position - cframe.Position).Magnitude < BuildingConfig.Rules.CellSize * 1.25 then
				return true, nil
			end
		end
		if pieceId == "foundation" then
			return true, nil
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

function BuildingService:PlacePiece(player: Player, pieceId: string, cframe: CFrame, softSideOutward: boolean?): (boolean, string?)
	local def = BuildingConfig.Pieces[pieceId]
	if not def then
		return false, "Unknown piece"
	end

	local pos = getPlayerPosition(player)
	if not pos then
		return false, "No character"
	end
	if (pos - cframe.Position).Magnitude > BuildingConfig.Rules.MaxBuildDistance + 10 then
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

	local part = Instance.new("Part")
	part.Name = "Primary"
	part.Size = def.size
	part.CFrame = cframe
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = GRADE_COLORS[grade] or GRADE_COLORS.Twig
	part.Parent = model
	model.PrimaryPart = part

	-- Billboard HP (для теста)
	local bb = Instance.new("BillboardGui")
	bb.Name = "HPGui"
	bb.Size = UDim2.fromOffset(80, 20)
	bb.StudsOffset = Vector3.new(0, def.size.Y / 2 + 1, 0)
	bb.AlwaysOnTop = true
	bb.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.5
	label.Font = Enum.Font.GothamBold
	label.TextSize = 12
	label.Text = string.format("%s %d/%d", grade, hp, hp)
	label.Parent = bb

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

-- Демонтаж молотком: ~50% ресурсов, только свой / с privilege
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
						label.Text = string.format("%s %d/%d", state.grade, state.hp, state.maxHp)
					end
				end
			end
			if state.hp <= 0 then
				model:Destroy()
				pieces[pieceInstanceId] = nil
			end
			return true
		end
	end
	return true
end

function BuildingService:GetPieceIdFromModel(model: Instance): string?
	return model:GetAttribute("PieceId")
end

function BuildingService:Init()
	local folder = workspace:FindFirstChild("Buildings")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Buildings"
		folder.Parent = workspace
	end
	print("[BuildingService] Ready (Rust-style tiers, doors, locks, TC, demolish)")
end

return BuildingService
