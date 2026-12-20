--!strict
--[[
	ItemsConfig — стаки, имена, категории, стартовый набор.
	v0.3: furnace, workbench, crate в bag; deployables.
]]

local ItemsConfig = {}

ItemsConfig.Items = {
	wood = { id = "wood", displayName = "Дерево", stack = 1000, category = "Resource" },
	stone = { id = "stone", displayName = "Камень", stack = 1000, category = "Resource" },
	metal_ore = { id = "metal_ore", displayName = "Металлическая руда", stack = 1000, category = "Resource" },
	sulfur_ore = { id = "sulfur_ore", displayName = "Серная руда", stack = 1000, category = "Resource" },
	metal_frag = { id = "metal_frag", displayName = "Металлические фрагменты", stack = 1000, category = "Resource" },
	charcoal = { id = "charcoal", displayName = "Уголь", stack = 1000, category = "Resource" },
	cloth = { id = "cloth", displayName = "Ткань", stack = 500, category = "Resource" },
	scrap = { id = "scrap", displayName = "Скрап", stack = 1000, category = "Resource" },

	rock = { id = "rock", displayName = "Камень (инструмент)", stack = 1, category = "Tool", toolId = "rock" },
	stone_hatchet = { id = "stone_hatchet", displayName = "Каменный топор", stack = 1, category = "Tool", toolId = "stone_hatchet" },
	hatchet = { id = "hatchet", displayName = "Топор", stack = 1, category = "Tool", toolId = "hatchet" },
	stone_pickaxe = { id = "stone_pickaxe", displayName = "Каменная кирка", stack = 1, category = "Tool", toolId = "stone_pickaxe" },
	pickaxe = { id = "pickaxe", displayName = "Кирка", stack = 1, category = "Tool", toolId = "pickaxe" },
	building_plan = { id = "building_plan", displayName = "План строительства", stack = 1, category = "Tool" },
	hammer = { id = "hammer", displayName = "Молоток", stack = 1, category = "Tool" },
	spear = { id = "spear", displayName = "Копьё", stack = 1, category = "Weapon", damage = 25, range = 8 },

	lock_key = { id = "lock_key", displayName = "Замок с ключом", stack = 10, category = "Deployable" },
	lock_code = { id = "lock_code", displayName = "Кодовый замок", stack = 10, category = "Deployable" },
	door_wood = { id = "door_wood", displayName = "Деревянная дверь", stack = 5, category = "Deployable" },
	door_metal = { id = "door_metal", displayName = "Металлическая дверь", stack = 5, category = "Deployable" },
	tool_cupboard = { id = "tool_cupboard", displayName = "Шкаф инструментов", stack = 1, category = "Deployable" },

	-- v0.3 deployables (крафтятся / выдаются в bag)
	furnace = { id = "furnace", displayName = "Печь", stack = 3, category = "Deployable", deployPiece = "furnace" },
	workbench_1 = { id = "workbench_1", displayName = "Верстак 1 lvl", stack = 2, category = "Deployable", deployPiece = "workbench_1" },
	workbench_2 = { id = "workbench_2", displayName = "Верстак 2 lvl", stack = 1, category = "Deployable", deployPiece = "workbench_2" },
	crate = { id = "crate", displayName = "Ящик", stack = 5, category = "Deployable", deployPiece = "crate" },
	wall_ladder = { id = "wall_ladder", displayName = "Лестница на стену", stack = 10, category = "Deployable", deployPiece = "wall_ladder" },
	floor_hatch = { id = "floor_hatch", displayName = "Люк / Плита", stack = 10, category = "Deployable", deployPiece = "floor_hatch" },
}

-- Инструменты / оружие → hotbar; ресурсы и deployables → bag
ItemsConfig.StarterKit = {
	{ id = "building_plan", amount = 1, to = "hotbar" },
	{ id = "hammer", amount = 1, to = "hotbar" },
	{ id = "spear", amount = 1, to = "hotbar" },
	{ id = "rock", amount = 1, to = "hotbar" },
	{ id = "wood", amount = 2000, to = "bag" },
	{ id = "stone", amount = 1000, to = "bag" },
	{ id = "metal_frag", amount = 500, to = "bag" },
	-- deployables сразу в сумку (как в Rust крафтят и носят)
	{ id = "furnace", amount = 1, to = "bag" },
	{ id = "workbench_1", amount = 1, to = "bag" },
	{ id = "crate", amount = 2, to = "bag" },
	{ id = "wall_ladder", amount = 4, to = "bag" },
	{ id = "floor_hatch", amount = 2, to = "bag" },
}

ItemsConfig.HotbarSize = 6
ItemsConfig.BagSize = 24

return ItemsConfig
