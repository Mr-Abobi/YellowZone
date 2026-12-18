--!strict
--[[
	BuildingConfig — тиры, HP, стоимости, куски построек как в Rust.
	
	Rust reference (упрощённо под Roblox):
	- Ставим всегда Twig → апгрейд Hammer'ом
	- Тиры: Twig → Wood → Stone → Metal (Sheet Metal) → Armored
	- Soft side / Hard side
	- Двери только в Doorway
	- Замки: Key (дерево) и Code (металл)
	- Tool Cupboard даёт privilege в радиусе
]]

local BuildingConfig = {}

export type Grade = "Twig" | "Wood" | "Stone" | "Metal" | "Armored"

-- ===================== GRADES (как Rust HP) =====================
BuildingConfig.Grades = {
	Twig = {
		hp = 10,
		upgradeCost = {}, -- ставится за wood при place
		placeCost = { wood = 50 }, -- пример для стены
		order = 0,
	},
	Wood = {
		hp = 250,
		upgradeCost = { wood = 200 },
		order = 1,
	},
	Stone = {
		hp = 500,
		upgradeCost = { stone = 300 },
		order = 2,
	},
	Metal = { -- Sheet Metal
		hp = 1000,
		upgradeCost = { metal_frag = 200 },
		order = 3,
	},
	Armored = {
		hp = 2000,
		upgradeCost = { metal_frag = 25 }, -- в Rust HQM; у нас упрощённо metal_frag
		order = 4,
	},
} :: { [Grade]: { hp: number, upgradeCost: { [string]: number }, placeCost: { [string]: number }?, order: number } }

BuildingConfig.GradeOrder = { "Twig", "Wood", "Stone", "Metal", "Armored" }

-- ===================== PIECES =====================
-- size в studs. 1 «клетка» Rust ~3m → у нас 12 studs (удобно для Roblox)
local CELL = 12

BuildingConfig.Pieces = {
	foundation = {
		id = "foundation",
		kind = "Foundation",
		displayName = "Фундамент",
		size = Vector3.new(CELL, 2, CELL),
		requiresSupport = false,
		canPlaceOnGround = true,
		sockets = { "Socket_N", "Socket_E", "Socket_S", "Socket_W", "Socket_Up" },
		placeCostTwig = { wood = 50 },
	},
	wall = {
		id = "wall",
		kind = "Wall",
		displayName = "Стена",
		size = Vector3.new(CELL, CELL, 1.5),
		requiresSupport = true, -- edge фундамента / другой стены
		canPlaceOnGround = false,
		sockets = { "Socket_Top", "Socket_Bottom", "Socket_L", "Socket_R" },
		placeCostTwig = { wood = 50 },
		hasSoftSide = true,
	},
	wall_doorway = {
		id = "wall_doorway",
		kind = "WallDoorway",
		displayName = "Дверной проём",
		size = Vector3.new(CELL, CELL, 1.5),
		requiresSupport = true,
		canPlaceOnGround = false,
		sockets = { "Socket_Top", "Socket_Bottom", "Socket_Door" },
		placeCostTwig = { wood = 35 },
		hasSoftSide = true,
	},
	wall_window = {
		id = "wall_window",
		kind = "WallWindow",
		displayName = "Окно",
		size = Vector3.new(CELL, CELL, 1.5),
		requiresSupport = true,
		canPlaceOnGround = false,
		sockets = { "Socket_Top", "Socket_Bottom" },
		placeCostTwig = { wood = 35 },
		hasSoftSide = true,
	},
	floor = {
		id = "floor",
		kind = "Floor",
		displayName = "Пол / Потолок",
		size = Vector3.new(CELL, 0.5, CELL),
		requiresSupport = true, -- верх стены
		canPlaceOnGround = false,
		sockets = { "Socket_N", "Socket_E", "Socket_S", "Socket_W", "Socket_Up", "Socket_Down" },
		placeCostTwig = { wood = 25 },
	},
	stairs = {
		id = "stairs",
		kind = "Stairs",
		displayName = "Лестница",
		size = Vector3.new(CELL, CELL, CELL),
		requiresSupport = true,
		canPlaceOnGround = false,
		sockets = { "Socket_Bottom", "Socket_Top" },
		placeCostTwig = { wood = 50 },
	},
	door_wood = {
		id = "door_wood",
		kind = "Door",
		displayName = "Деревянная дверь",
		size = Vector3.new(4, 8, 0.5),
		requiresSupport = false,
		canPlaceOnGround = false,
		requiresFrame = true, -- только в WallDoorway
		sockets = { "Socket_Hinge" },
		placeCost = { wood = 300 }, -- ставится сразу не twig
		baseHp = 200,
		grade = "Wood",
	},
	door_metal = {
		id = "door_metal",
		kind = "Door",
		displayName = "Металлическая дверь",
		size = Vector3.new(4, 8, 0.5),
		requiresSupport = false,
		canPlaceOnGround = false,
		requiresFrame = true,
		sockets = { "Socket_Hinge" },
		placeCost = { metal_frag = 150 },
		baseHp = 250,
		grade = "Metal",
	},
	tool_cupboard = {
		id = "tool_cupboard",
		kind = "ToolCupboard",
		displayName = "Шкаф инструментов (TC)",
		size = Vector3.new(2, 4, 1),
		requiresSupport = false,
		canPlaceOnGround = true, -- или на полу
		sockets = {},
		placeCost = { wood = 1000 },
		radius = 48, -- ~4 клетки privilege
		baseHp = 100,
	},
	lock_key = {
		id = "lock_key",
		kind = "LockKey",
		displayName = "Замок с ключом",
		placeCost = { wood = 75 },
	},
	lock_code = {
		id = "lock_code",
		kind = "LockCode",
		displayName = "Кодовый замок",
		placeCost = { metal_frag = 100 },
	},
}

-- Стоимость апгрейда стены/фундамента/пола одного «блока» (можно масштабировать)
BuildingConfig.GetUpgradeCost = function(grade: Grade, pieceId: string): { [string]: number }
	local g = BuildingConfig.Grades[grade]
	if not g then
		return {}
	end
	-- двери имеют свою стоимость, не через grade upgrade
	return g.upgradeCost
end

BuildingConfig.GetHpForGrade = function(grade: Grade): number
	local g = BuildingConfig.Grades[grade]
	return g and g.hp or 10
end

BuildingConfig.NextGrade = function(current: Grade): Grade?
	local order = BuildingConfig.Grades[current].order
	for name, data in BuildingConfig.Grades do
		if data.order == order + 1 then
			return name :: Grade
		end
	end
	return nil
end

-- Правила размещения (сервер проверяет)
BuildingConfig.Rules = {
	MaxBuildDistance = 20, -- studs от игрока
	SnapAngleDegrees = 90,
	CellSize = CELL,
	-- soft side: при постановке стены игрок смотрит → soft side внутрь по умолчанию
	DefaultSoftSideInward = true,
	-- TC
	TCPrivilegeRadius = 48,
	-- нельзя строить в чужом TC без auth
	BlockBuildInEnemyTC = true,
}

return BuildingConfig
