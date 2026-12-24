--!strict
--[[
	ItemsConfig v0.6 — grid sizes, descriptions for inspector
]]

local ItemsConfig = {}

ItemsConfig.Items = {
	wood = { id = "wood", displayName = "Дерево", stack = 5000, category = "Resource", desc = "Основной ресурс для строительства.", weight = 0.1 },
	stone = { id = "stone", displayName = "Камень", stack = 5000, category = "Resource", desc = "Камень для апгрейда и крафта.", weight = 0.2 },
	metal_ore = { id = "metal_ore", displayName = "Металлическая руда", stack = 2000, category = "Resource", desc = "Плавится в печи.", weight = 0.3 },
	sulfur_ore = { id = "sulfur_ore", displayName = "Серная руда", stack = 2000, category = "Resource", desc = "Для пороха.", weight = 0.25 },
	metal_frag = { id = "metal_frag", displayName = "Металлические фрагменты", stack = 5000, category = "Resource", desc = "Металл после плавки.", weight = 0.15 },
	charcoal = { id = "charcoal", displayName = "Уголь", stack = 2000, category = "Resource", desc = "Топливо и крафт.", weight = 0.05 },
	cloth = { id = "cloth", displayName = "Ткань", stack = 1000, category = "Resource", desc = "Ткань для бинтов и одежды.", weight = 0.05 },
	scrap = { id = "scrap", displayName = "Скрап", stack = 2000, category = "Resource", desc = "Металлолом.", weight = 0.1 },

	rock = { id = "rock", displayName = "Камень (инструмент)", stack = 1, category = "Tool", toolId = "rock", desc = "Примитивный инструмент.", weight = 1 },
	stone_hatchet = { id = "stone_hatchet", displayName = "Каменный топор", stack = 1, category = "Tool", toolId = "stone_hatchet", desc = "Рубит деревья.", weight = 2 },
	hatchet = { id = "hatchet", displayName = "Топор", stack = 1, category = "Tool", toolId = "hatchet", desc = "Металлический топор.", weight = 2.5 },
	stone_pickaxe = { id = "stone_pickaxe", displayName = "Каменная кирка", stack = 1, category = "Tool", toolId = "stone_pickaxe", desc = "Добыча камня.", weight = 2 },
	pickaxe = { id = "pickaxe", displayName = "Кирка", stack = 1, category = "Tool", toolId = "pickaxe", desc = "Металлическая кирка.", weight = 2.5 },
	building_plan = { id = "building_plan", displayName = "План строительства", stack = 1, category = "Tool", desc = "Включите режим стройки (B).", weight = 0.2 },
	hammer = { id = "hammer", displayName = "Молоток", stack = 1, category = "Tool", desc = "Апгрейд и демонтаж построек.", weight = 1.5 },
	spear = { id = "spear", displayName = "Копьё", stack = 1, category = "Weapon", damage = 25, range = 8, durability = 100, durabilityLoss = 2, desc = "Ближний бой. Урон зависит от стороны стены.", weight = 2 },

	lock_key = { id = "lock_key", displayName = "Замок с ключом", stack = 10, category = "Deployable", desc = "Замок на дверь.", weight = 0.5 },
	lock_code = { id = "lock_code", displayName = "Кодовый замок", stack = 10, category = "Deployable", desc = "Кодовый замок.", weight = 0.5 },
	door_wood = { id = "door_wood", displayName = "Деревянная дверь", stack = 5, category = "Deployable", deployPiece = "door_wood", desc = "Ставится в дверной проём.", weight = 5 },
	door_metal = { id = "door_metal", displayName = "Металлическая дверь", stack = 5, category = "Deployable", deployPiece = "door_metal", desc = "Прочная дверь в проём.", weight = 8 },
	tool_cupboard = { id = "tool_cupboard", displayName = "Шкаф инструментов", stack = 1, category = "Deployable", deployPiece = "tool_cupboard", desc = "Privilege для построек рядом.", weight = 10 },

	furnace = { id = "furnace", displayName = "Печь", stack = 3, category = "Deployable", deployPiece = "furnace", desc = "Плавит руду.", weight = 15 },
	workbench_1 = { id = "workbench_1", displayName = "Верстак 1 lvl", stack = 2, category = "Deployable", deployPiece = "workbench_1", desc = "Базовый крафт.", weight = 12 },
	workbench_2 = { id = "workbench_2", displayName = "Верстак 2 lvl", stack = 1, category = "Deployable", deployPiece = "workbench_2", desc = "Продвинутый крафт.", weight = 18 },
	crate = { id = "crate", displayName = "Ящик", stack = 5, category = "Deployable", deployPiece = "crate", desc = "Хранилище предметов.", weight = 6 },
	wall_ladder = { id = "wall_ladder", displayName = "Лестница на стену", stack = 10, category = "Deployable", deployPiece = "wall_ladder", desc = "Крепится к стене с любой стороны.", weight = 3 },
	floor_hatch = { id = "floor_hatch", displayName = "Люк / Плита", stack = 10, category = "Deployable", deployPiece = "floor_hatch", desc = "Люк в полу.", weight = 4 },

	-- example 2x2 gear (for UI)
	vest = {
		id = "vest",
		displayName = "Разгрузочный жилет",
		stack = 1,
		category = "Gear",
		gridW = 2,
		gridH = 2,
		armor = 12,
		durabilityPct = 76,
		equipSlot = "chest",
		desc = "Тактический бронежилет, класс защиты II. Занимает 2×2 — в хотбар не влезает.",
		weight = 3.4,
	},
}

ItemsConfig.StarterKit = {
	{ id = "building_plan", amount = 1, to = "hotbar" },
	{ id = "hammer", amount = 1, to = "hotbar" },
	{ id = "spear", amount = 1, to = "hotbar" },
	{ id = "rock", amount = 1, to = "hotbar" },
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
	{ id = "vest", amount = 1, to = "bag" },
}

ItemsConfig.HotbarSize = 9
ItemsConfig.BagSize = 36 -- 9 x 4
ItemsConfig.BagCols = 9
ItemsConfig.BagRows = 4

return ItemsConfig
