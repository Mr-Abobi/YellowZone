--!strict
--[[
	BuildingService — серверная логика стройки в стиле Rust.
	
	Поток:
	1. Клиент с Building Plan выбирает piece → шлёт Intent Place
	2. Сервер: privilege (TC), support, ресурсы, snap → создаёт модель Twig
	3. Клиент с Hammer → Intent Upgrade → сервер списывает ресурсы, меняет grade + HP
	4. Дверь ставится только в WallDoorway
	5. Замок вешается на дверь/TC/ящик
	6. TC даёт building privilege в радиусе
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)
local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)

local BuildingService = {}
BuildingService.__index = BuildingService

-- runtime storage (позже заменить на DataStore / профиль клана)
local pieces: { [string]: any } = {}
local locks: { [string]: any } = {}
local toolCupboards: { [string]: any } = {}

local TAG_PIECE = "BuildingPiece"
local TAG_TC = "ToolCupboard"
local TAG_DOOR = "BuildingDoor"
local TAG_LOCK = "BuildingLock"

-- ========== HELPERS ==========

local function newId(): string
	return HttpService:GenerateGUID(false)
end

local function getPlayerPosition(player: Player): Vector3?
	local char = player.Character
	if not char then return nil end
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	return hrp and hrp.Position
end

local function hasResources(inventory: { [string]: number }, cost: { [string]: number }): boolean
	for itemId, amount in cost do
		if (inventory[itemId] or 0) < amount then
			return false
		end
	end
	return true
end

-- Заглушка инвентаря: в реальном проекте — InventoryService
local function getInventoryStub(player: Player): { [string]: number }
	-- TODO: связать с ProfileStore / InventoryService
	return {
		wood = 5000,
		stone = 5000,
		metal_frag = 2000,
	}
end

local function takeResourcesStub(player: Player, cost: { [string]: number }): boolean
	-- TODO: реальное списание
	local inv = getInventoryStub(player)
	if not hasResources(inv, cost) then
		return false
	end
	return true
end

-- Privilege: есть ли у игрока auth на TC, покрывающий точку
function BuildingService:HasPrivilege(player: Player, position: Vector3): boolean
	local userId = player.UserId
	for _, tc in toolCupboards do
		local dist = (tc.cframe.Position - position).Magnitude
		if dist <= (tc.radius or BuildingConfig.Rules.TCPrivilegeRadius) then
			if tc.authorized[userId] then
				return true
			end
			-- есть чужой TC без auth → блокируем
			if BuildingConfig.Rules.BlockBuildInEnemyTC then
				return false
			end
		end
	end
	-- нет TC рядом → можно строить (как в Rust в чистом поле)
	return true
end

-- Упрощённая проверка support: фундамент на земле, стена рядом с foundation edge
function BuildingService:CanSupport(pieceId: string, cframe: CFrame): (boolean, string?)
	local def = BuildingConfig.Pieces[pieceId]
	if not def then
		return false, "Unknown piece"
	end
	if def.canPlaceOnGround and not def.requiresSupport then
		return true, nil
	end
	if def.requiresFrame then
		-- дверь: ищем ближайший WallDoorway
		for _, p in pieces do
			if p.pieceId == "wall_doorway" then
				local dist = (p.cframe.Position - cframe.Position).Magnitude
				if dist < 6 then
					return true, nil
				end
			end
		end
		return false, "Door requires doorway frame"
	end
	if def.requiresSupport then
		-- ищем foundation / floor / wall рядом
		for _, p in pieces do
			local dist = (p.cframe.Position - cframe.Position).Magnitude
			if dist < BuildingConfig.Rules.CellSize * 1.2 then
				return true, nil
			end
		end
		return false, "No support nearby"
	end
	return true, nil
end

-- ========== PLACE ==========

function BuildingService:PlacePiece(player: Player, pieceId: string, cframe: CFrame, softSideOutward: boolean?): (boolean, string?)
	local def = BuildingConfig.Pieces[pieceId]
	if not def then
		return false, "Unknown piece"
	end

	local pos = getPlayerPosition(player)
	if not pos then
		return false, "No character"
	end
	if (pos - cframe.Position).Magnitude > BuildingConfig.Rules.MaxBuildDistance then
		return false, "Too far"
	end

	if not self:HasPrivilege(player, cframe.Position) then
		return false, "No building privilege (enemy TC)"
	end

	local okSupport, supportErr = self:CanSupport(pieceId, cframe)
	if not okSupport then
		return false, supportErr
	end

	-- стоимость
	local cost = def.placeCost or def.placeCostTwig or BuildingConfig.Grades.Twig.placeCost or { wood = 50 }
	if not takeResourcesStub(player, cost) then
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
		tcId = nil,
	}
	pieces[id] = state

	-- создать физическую модель (заглушка Part — потом заменить на реальную модель из Toolbox)
	local model = Instance.new("Model")
	model.Name = def.displayName .. "_" .. id:sub(1, 8)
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
	part.Parent = model
	model.PrimaryPart = part

	-- цвет по тиру (чтобы сразу видно)
	local colors = {
		Twig = Color3.fromRGB(180, 140, 90),
		Wood = Color3.fromRGB(120, 80, 40),
		Stone = Color3.fromRGB(110, 110, 110),
		Metal = Color3.fromRGB(160, 160, 170),
		Armored = Color3.fromRGB(70, 70, 80),
	}
	part.Color = colors[grade] or colors.Twig

	CollectionService:AddTag(model, TAG_PIECE)
	if def.kind == "Door" then
		CollectionService:AddTag(model, TAG_DOOR)
		-- дверь изначально закрыта, без замка открывается всеми
		model:SetAttribute("IsOpen", false)
	end
	if def.kind == "ToolCupboard" then
		CollectionService:AddTag(model, TAG_TC)
		local tcId = id
		toolCupboards[tcId] = {
			id = tcId,
			ownerUserId = player.UserId,
			authorized = { [player.UserId] = true },
			upkeep = {},
			radius = def.radius or BuildingConfig.Rules.TCPrivilegeRadius,
			cframe = cframe,
		}
		model:SetAttribute("TCId", tcId)
	end

	model.Parent = workspace:FindFirstChild("Buildings") or workspace

	return true, id
end

-- ========== UPGRADE (Hammer) ==========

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
	if not takeResourcesStub(player, cost) then
		return false, "Not enough resources"
	end

	state.grade = nextGrade
	state.maxHp = BuildingConfig.GetHpForGrade(nextGrade)
	state.hp = state.maxHp -- как в Rust: полный HP после апгрейда

	-- обновить модель
	for _, model in CollectionService:GetTagged(TAG_PIECE) do
		if model:GetAttribute("PieceId") == pieceInstanceId then
			model:SetAttribute("Grade", nextGrade)
			model:SetAttribute("HP", state.hp)
			model:SetAttribute("MaxHP", state.maxHp)
			local primary = model.PrimaryPart
			if primary then
				local colors = {
					Twig = Color3.fromRGB(180, 140, 90),
					Wood = Color3.fromRGB(120, 80, 40),
					Stone = Color3.fromRGB(110, 110, 110),
					Metal = Color3.fromRGB(160, 160, 170),
					Armored = Color3.fromRGB(70, 70, 80),
				}
				primary.Color = colors[nextGrade] or primary.Color
			end
			break
		end
	end

	return true, nextGrade
end

-- ========== DOORS ==========

function BuildingService:ToggleDoor(player: Player, pieceInstanceId: string): (boolean, string?)
	local state = pieces[pieceInstanceId]
	if not state then
		return false, "Not found"
	end
	local def = BuildingConfig.Pieces[state.pieceId]
	if not def or def.kind ~= "Door" then
		return false, "Not a door"
	end

	-- проверка замка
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
			-- простая анимация: поворот PrimaryPart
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

-- ========== LOCKS ==========

function BuildingService:AttachLock(player: Player, pieceInstanceId: string, lockKind: "Key" | "Code", code: string?): (boolean, string?)
	local state = pieces[pieceInstanceId]
	if not state then
		return false, "Piece not found"
	end
	if state.lockId then
		return false, "Already has lock"
	end

	local cost = lockKind == "Code" and { metal_frag = 100 } or { wood = 75 }
	if not takeResourcesStub(player, cost) then
		return false, "Not enough resources"
	end

	local lockId = newId()
	local lockState = {
		id = lockId,
		kind = lockKind,
		ownerUserId = player.UserId,
		code = (lockKind == "Code") and (code or "0000") or nil,
		authorized = { [player.UserId] = true },
		guestCode = nil,
		parentPieceId = pieceInstanceId,
	}
	locks[lockId] = lockState
	state.lockId = lockId

	return true, lockId
end

function BuildingService:AuthorizeCode(player: Player, pieceInstanceId: string, code: string): (boolean, string?)
	local state = pieces[pieceInstanceId]
	if not state or not state.lockId then
		return false, "No lock"
	end
	local lock = locks[state.lockId]
	if not lock or lock.kind ~= "Code" then
		return false, "Not a code lock"
	end
	if lock.code == code or lock.guestCode == code then
		lock.authorized[player.UserId] = true
		return true, nil
	end
	return false, "Wrong code"
end

-- ========== TC AUTH ==========

function BuildingService:AuthorizeTC(player: Player, tcId: string): (boolean, string?)
	local tc = toolCupboards[tcId]
	if not tc then
		return false, "TC not found"
	end
	-- в Rust любой, кто добрался до открытого TC, может авторизоваться
	tc.authorized[player.UserId] = true
	return true, nil
end

function BuildingService:ClearTCAuth(player: Player, tcId: string): (boolean, string?)
	local tc = toolCupboards[tcId]
	if not tc then
		return false, "TC not found"
	end
	if not tc.authorized[player.UserId] then
		return false, "Not authorized"
	end
	tc.authorized = { [player.UserId] = true } -- оставляем себя
	return true, nil
end

-- ========== DAMAGE ==========

function BuildingService:DamagePiece(pieceInstanceId: string, damage: number): boolean
	local state = pieces[pieceInstanceId]
	if not state then
		return false
	end
	state.hp = math.max(0, state.hp - damage)
	for _, model in CollectionService:GetTagged(TAG_PIECE) do
		if model:GetAttribute("PieceId") == pieceInstanceId then
			model:SetAttribute("HP", state.hp)
			if state.hp <= 0 then
				model:Destroy()
				pieces[pieceInstanceId] = nil
			end
			return true
		end
	end
	return true
end

-- ========== INIT ==========

function BuildingService:Init()
	local folder = workspace:FindFirstChild("Buildings")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Buildings"
		folder.Parent = workspace
	end
	print("[BuildingService] Ready (Rust-style tiers, doors, locks, TC)")
end

return BuildingService
