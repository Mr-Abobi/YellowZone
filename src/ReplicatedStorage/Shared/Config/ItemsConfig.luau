--!strict
--[[
	ItemsConfig — стаки, имена, категории, стартовый набор.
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
}

ItemsConfig.StarterKit = {
	{ id = "building_plan", amount = 1 },
	{ id = "hammer", amount = 1 },
	{ id = "spear", amount = 1 },
	{ id = "rock", amount = 1 },
	{ id = "wood", amount = 2000 },
	{ id = "stone", amount = 1000 },
	{ id = "metal_frag", amount = 500 },
}

ItemsConfig.HotbarSize = 6
ItemsConfig.BagSize = 24

return ItemsConfig
