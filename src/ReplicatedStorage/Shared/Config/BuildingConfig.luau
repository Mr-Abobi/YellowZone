--!strict
--[[
	BuildingConfig v0.4 — grades, costs, piece definitions, snap modes.
]]

local BuildingConfig = {}

export type Grade = "Twig" | "Wood" | "Stone" | "Metal" | "Armored"

BuildingConfig.Grades = {
	Twig = { hp = 10, upgradeCost = {}, placeCost = { wood = 50 }, order = 0 },
	Wood = { hp = 250, upgradeCost = { wood = 200 }, order = 1 },
	Stone = { hp = 500, upgradeCost = { stone = 300 }, order = 2 },
	Metal = { hp = 1000, upgradeCost = { metal_frag = 200 }, order = 3 },
	Armored = { hp = 2000, upgradeCost = { metal_frag = 25 }, order = 4 },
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
		snapMode = "center",
	},
	foundation_triangle = {
		id = "foundation_triangle",
		kind = "Foundation",
		displayName = "Фундамент (треуг.)",
		size = Vector3.new(CELL, 2, CELL * 0.866),
		requiresSupport = false,
		canPlaceOnGround = true,
		placeCostTwig = { wood = 25 },
		snapMode = "center",
		visual = "triangle_foundation",
	},
	wall = {
		id = "wall",
		kind = "Wall",
		displayName = "Стена",
		size = Vector3.new(CELL, CELL, 1.2),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 50 },
		hasSoftSide = true,
		snapMode = "edge",
	},
	wall_half = {
		id = "wall_half",
		kind = "Wall",
		displayName = "Полустена",
		size = Vector3.new(CELL, CELL / 2, 1.2),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 50 },
		hasSoftSide = true,
		snapMode = "edge",
	},
	wall_doorway = {
		id = "wall_doorway",
		kind = "WallDoorway",
		displayName = "Дверной проём",
		size = Vector3.new(CELL, CELL, 1.2),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 35 },
		hasSoftSide = true,
		snapMode = "edge",
		visual = "doorway",
		acceptsDoor = true,
	},
	wall_window = {
		id = "wall_window",
		kind = "WallWindow",
		displayName = "Оконный проём",
		size = Vector3.new(CELL, CELL, 1.2),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 35 },
		hasSoftSide = true,
		snapMode = "edge",
		visual = "window",
	},
	wall_frame = {
		id = "wall_frame",
		kind = "WallFrame",
		displayName = "Рама стены",
		size = Vector3.new(CELL, CELL, 1.2),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 30 },
		snapMode = "edge",
		visual = "frame",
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
	floor_triangle = {
		id = "floor_triangle",
		kind = "Floor",
		displayName = "Пол (треуг.)",
		size = Vector3.new(CELL, 0.5, CELL * 0.866),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 13 },
		snapMode = "center",
		visual = "triangle_floor",
	},
	stairs = {
		id = "stairs",
		kind = "Stairs",
		displayName = "Лестница / пандус",
		size = Vector3.new(CELL * 0.95, CELL, CELL * 0.95),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 50 },
		snapMode = "center",
		visual = "ramp45",
	},
	floor_hatch = {
		id = "floor_hatch",
		kind = "FloorHatch",
		displayName = "Люк / Плита",
		size = Vector3.new(CELL * 0.85, 0.35, CELL * 0.85),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 40 },
		snapMode = "center",
		climbable = true,
	},
	wall_ladder = {
		id = "wall_ladder",
		kind = "WallLadder",
		displayName = "Лестница на стену",
		size = Vector3.new(2, CELL * 0.95, 0.55),
		requiresSupport = true,
		canPlaceOnGround = false,
		placeCostTwig = { wood = 30 },
		snapMode = "wall_face",
		climbable = true,
	},
	door_wood = {
		id = "door_wood",
		kind = "Door",
		displayName = "Деревянная дверь",
		size = Vector3.new(4.2, 8.2, 0.35),
		requiresSupport = false,
		canPlaceOnGround = false,
		requiresFrame = true,
		placeCost = { wood = 300 },
		baseHp = 200,
		grade = "Wood",
		snapMode = "doorway",
		visual = "door",
	},
	door_metal = {
		id = "door_metal",
		kind = "Door",
		displayName = "Металлическая дверь",
		size = Vector3.new(4.2, 8.2, 0.35),
		requiresSupport = false,
		canPlaceOnGround = false,
		requiresFrame = true,
		placeCost = { metal_frag = 150 },
		baseHp = 250,
		grade = "Metal",
		snapMode = "doorway",
		visual = "door",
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
}

BuildingConfig.GetUpgradeCost = function(grade: Grade, _pieceId: string): { [string]: number }
	local g = BuildingConfig.Grades[grade]
	return (g and g.upgradeCost) or {}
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
	MaxBuildDistance = 22,
	SnapAngleDegrees = 90,
	CellSize = CELL,
	DefaultSoftSideInward = true,
	TCPrivilegeRadius = 48,
	BlockBuildInEnemyTC = true,
	InteractDistance = 12,
	DoorOpenAngle = 95,
}

return BuildingConfig
