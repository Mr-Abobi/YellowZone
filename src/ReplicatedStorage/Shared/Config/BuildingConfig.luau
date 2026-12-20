--!strict
--[[
	BuildingConfig — тиры, HP, стоимости, куски построек как в Rust.
	v0.3: edge-snap для стен, stairs visual, wall_ladder / floor_hatch, deployables.
]]

local BuildingConfig = {}

export type Grade = "Twig" | "Wood" | "Stone" | "Metal" | "Armored"

BuildingConfig.Grades = {
	Twig = {
		hp = 10,
		upgradeCost = {},
		placeCost = { wood = 50 },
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
	Metal = {
		hp = 1000,
		upgradeCost = { metal_frag = 200 },
		order = 3,
	},
	Armored = {
		hp = 2000,
		upgradeCost = { metal_frag = 25 },
		order = 4,
	},
} :: { [Grade]: { hp: number, upgradeCost: { [string]: number }, placeCost: { [string]: number }?, order: number } }

BuildingConfig.GradeOrder = { "Twig", "Wood", "Stone", "Metal", "Armored" }

local CELL = 12

BuildingConfig.Pieces = {
	foundation = {
		id = "foundation",
		kind = "Foundation",
		displayName = "Фундамент",
		size = Vector3.new(CELL, 2, CELL),
		requiresSupport = false,
		canPlaceOnGround = true,
		placeCostTwig = { wood = 50 },
		snapMode = "center", -- центр клетки
	},
	wall = {
		id = "wall",
		kind = "Wall",
		displayName = "Стена",
		size = Vector3.new(CELL, CELL, 1.5),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 50 },
		hasSoftSide = true,
		snapMode = "edge", -- на ребре клетки
	},
	wall_doorway = {
		id = "wall_doorway",
		kind = "WallDoorway",
		displayName = "Дверной проём",
		size = Vector3.new(CELL, CELL, 1.5),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 35 },
		hasSoftSide = true,
		snapMode = "edge",
	},
	wall_window = {
		id = "wall_window",
		kind = "WallWindow",
		displayName = "Окно",
		size = Vector3.new(CELL, CELL, 1.5),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 35 },
		hasSoftSide = true,
		snapMode = "edge",
	},
	floor = {
		id = "floor",
		kind = "Floor",
		displayName = "Пол / Потолок",
		size = Vector3.new(CELL, 0.5, CELL),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 25 },
		snapMode = "center",
	},
	stairs = {
		id = "stairs",
		kind = "Stairs",
		displayName = "Лестница",
		-- не куб: тонкая «ступенька» по высоте клетки, глубина ~CELL
		size = Vector3.new(CELL * 0.9, CELL, CELL * 0.55),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 50 },
		snapMode = "center",
		visual = "stairs", -- сервер соберёт ступени
	},
	-- Плита / люк на полу (как ladder hatch / floor frame в Rust) — можно «лезть»
	floor_hatch = {
		id = "floor_hatch",
		kind = "FloorHatch",
		displayName = "Люк / Плита пола",
		size = Vector3.new(CELL * 0.9, 0.4, CELL * 0.9),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 40 },
		snapMode = "center",
		climbable = true,
	},
	-- Лестница на стену (как wall ladder в Rust) — посередине стены
	wall_ladder = {
		id = "wall_ladder",
		kind = "WallLadder",
		displayName = "Лестница на стену",
		size = Vector3.new(2, CELL * 0.95, 0.6),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 30 },
		snapMode = "wall_face", -- центр грани стены
		climbable = true,
	},
	door_wood = {
		id = "door_wood",
		kind = "Door",
		displayName = "Деревянная дверь",
		size = Vector3.new(4, 8, 0.5),
		requiresSupport = false,
		canPlaceOnGround = false,
		requiresFrame = true,
		placeCost = { wood = 300 },
		baseHp = 200,
		grade = "Wood",
		snapMode = "doorway",
	},
	door_metal = {
		id = "door_metal",
		kind = "Door",
		displayName = "Металлическая дверь",
		size = Vector3.new(4, 8, 0.5),
		requiresSupport = false,
		canPlaceOnGround = false,
		requiresFrame = true,
		placeCost = { metal_frag = 150 },
		baseHp = 250,
		grade = "Metal",
		snapMode = "doorway",
	},
	tool_cupboard = {
		id = "tool_cupboard",
		kind = "ToolCupboard",
		displayName = "Шкаф инструментов (TC)",
		size = Vector3.new(2, 4, 1),
		requiresSupport = false,
		canPlaceOnGround = true,
		placeCost = { wood = 1000 },
		radius = 48,
		baseHp = 100,
		snapMode = "free",
	},
	-- Deployables (ставятся из инвентаря, не из build-plan cycle)
	furnace = {
		id = "furnace",
		kind = "Furnace",
		displayName = "Печь",
		size = Vector3.new(3, 3.5, 3),
		requiresSupport = false,
		canPlaceOnGround = true,
		placeCost = { stone = 200, wood = 50 },
		baseHp = 150,
		snapMode = "free",
		interactable = true,
		interactText = "Печь",
		storageSlots = 6,
	},
	workbench_1 = {
		id = "workbench_1",
		kind = "Workbench",
		displayName = "Верстак 1 lvl",
		size = Vector3.new(3, 2.5, 2),
		requiresSupport = false,
		canPlaceOnGround = true,
		placeCost = { wood = 250, metal_frag = 50 },
		baseHp = 120,
		snapMode = "free",
		interactable = true,
		interactText = "Верстак 1 lvl",
		workbenchLevel = 1,
	},
	workbench_2 = {
		id = "workbench_2",
		kind = "Workbench",
		displayName = "Верстак 2 lvl",
		size = Vector3.new(3.5, 2.8, 2.2),
		requiresSupport = false,
		canPlaceOnGround = true,
		placeCost = { wood = 500, metal_frag = 200 },
		baseHp = 180,
		snapMode = "free",
		interactable = true,
		interactText = "Верстак 2 lvl",
		workbenchLevel = 2,
	},
	crate = {
		id = "crate",
		kind = "Crate",
		displayName = "Ящик",
		size = Vector3.new(2.5, 2, 2.5),
		requiresSupport = false,
		canPlaceOnGround = true,
		placeCost = { wood = 100 },
		baseHp = 80,
		snapMode = "free",
		interactable = true,
		interactText = "Ящик",
		storageSlots = 12,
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

BuildingConfig.GetUpgradeCost = function(grade: Grade, _pieceId: string): { [string]: number }
	local g = BuildingConfig.Grades[grade]
	if not g then
		return {}
	end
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

BuildingConfig.Rules = {
	MaxBuildDistance = 20,
	SnapAngleDegrees = 90,
	CellSize = CELL,
	DefaultSoftSideInward = true,
	TCPrivilegeRadius = 48,
	BlockBuildInEnemyTC = true,
	InteractDistance = 12,
}

return BuildingConfig
