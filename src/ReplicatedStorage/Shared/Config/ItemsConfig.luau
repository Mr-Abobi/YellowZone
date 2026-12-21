--!strict
--[[
	ItemsConfig v0.4
]]

local ItemsConfig = {}

ItemsConfig.Items = {
	wood = { id = "wood", displayName = "Дерево", stack = 5000, category = "Resource" },
	stone = { id = "stone", displayName = "Камень", stack = 5000, category = "Resource" },
	metal_ore = { id = "metal_ore", displayName = "Металлическая руда", stack = 2000, category = "Resource" },
	sulfur_ore = { id = "sulfur_ore", displayName = "Серная руда", stack = 2000, category = "Resource" },
	metal_frag = { id = "metal_frag", displayName = "Металлические фрагменты", stack = 5000, category = "Resource" },
	charcoal = { id = "charcoal", displayName = "Уголь", stack = 2000, category = "Resource" },
	cloth = { id = "cloth", displayName = "Ткань", stack = 1000, category = "Resource" },
	scrap = { id = "scrap", displayName = "Скрап", stack = 2000, category = "Resource" },

	rock = { id = "rock", displayName = "Камень (инструмент)", stack = 1, category = "Tool", toolId = "rock" },
	stone_hatchet = { id = "stone_hatchet", displayName = "Каменный топор", stack = 1, category = "Tool", toolId = "stone_hatchet" },
	hatchet = { id = "hatchet", displayName = "Топор", stack = 1, category = "Tool", toolId = "hatchet" },
	stone_pickaxe = { id = "stone_pickaxe", displayName = "Каменная кирка", stack = 1, category = "Tool", toolId = "stone_pickaxe" },
	pickaxe = { id = "pickaxe", displayName = "Кирка", stack = 1, category = "Tool", toolId = "pickaxe" },
	building_plan = { id = "building_plan", displayName = "План строительства", stack = 1, category = "Tool" },
	hammer = { id = "hammer", displayName = "Молоток", stack = 1, category = "Tool" },
	-- low damage vs structures: ~5 hits on Twig (10 HP)
	spear = { id = "spear", displayName = "Копьё", stack = 1, category = "Weapon", damage = 25, range = 8, durability = 100, durabilityLoss = 2 },

	lock_key = { id = "lock_key", displayName = "Замок с ключом", stack = 10, category = "Deployable" },
	lock_code = { id = "lock_code", displayName = "Кодовый замок", stack = 10, category = "Deployable" },
	door_wood = { id = "door_wood", displayName = "Деревянная дверь", stack = 5, category = "Deployable", deployPiece = "door_wood" },
	door_metal = { id = "door_metal", displayName = "Металлическая дверь", stack = 5, category = "Deployable", deployPiece = "door_metal" },
	tool_cupboard = { id = "tool_cupboard", displayName = "Шкаф инструментов", stack = 1, category = "Deployable", deployPiece = "tool_cupboard" },

	furnace = { id = "furnace", displayName = "Печь", stack = 3, category = "Deployable", deployPiece = "furnace" },
	workbench_1 = { id = "workbench_1", displayName = "Верстак 1 lvl", stack = 2, category = "Deployable", deployPiece = "workbench_1" },
	workbench_2 = { id = "workbench_2", displayName = "Верстак 2 lvl", stack = 1, category = "Deployable", deployPiece = "workbench_2" },
	crate = { id = "crate", displayName = "Ящик", stack = 5, category = "Deployable", deployPiece = "crate" },
	wall_ladder = { id = "wall_ladder", displayName = "Лестница на стену", stack = 10, category = "Deployable", deployPiece = "wall_ladder" },
	floor_hatch = { id = "floor_hatch", displayName = "Люк / Плита", stack = 10, category = "Deployable", deployPiece = "floor_hatch" },
}

ItemsConfig.StarterKit = {
	{ id = "building_plan", amount = 1, to = "hotbar" },
	{ id = "hammer", amount = 1, to = "hotbar" },
	{ id = "spear", amount = 1, to = "hotbar" },
	{ id = "rock", amount = 1, to = "hotbar" },
	-- много ресов на тест
	{ id = "wood", amount = 15000, to = "bag" },
	{ id = "stone", amount = 5000, to = "bag" },
	{ id = "metal_frag", amount = 2000, to = "bag" },
	{ id = "furnace", amount = 2, to = "bag" },
	{ id = "workbench_1", amount = 1, to = "bag" },
	{ id = "crate", amount = 3, to = "bag" },
	{ id = "wall_ladder", amount = 6, to = "bag" },
	{ id = "floor_hatch", amount = 4, to = "bag" },
	{ id = "door_wood", amount = 4, to = "bag" },
	{ id = "door_metal", amount = 2, to = "bag" },
	{ id = "tool_cupboard", amount = 1, to = "bag" },
}

ItemsConfig.HotbarSize = 6
ItemsConfig.BagSize = 30

return ItemsConfig
