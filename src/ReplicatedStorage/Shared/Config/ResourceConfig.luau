--!strict
--[[
	ResourceConfig — добыча дерева / камня / металла / серы как в Rust.
	
	Ключевые идеи Rust:
	- Нода имеет HP; каждый удар снимает HP и даёт ресурс
	- Tool yieldMult: rock ~0.5, stone tools ~0.77, metal ~1.0
	- При полном выбивании +20% бонус
	- Hotspot (X на дереве / блеск на руде) — больше урона за удар (у нас упрощённо +50% dmg)
	- Деревья и ноды респавнятся после полного сбора
]]

local ResourceConfig = {}

export type NodeKind = "Tree" | "StoneNode" | "MetalNode" | "SulfurNode"
export type ToolId = "rock" | "stone_hatchet" | "hatchet" | "salvaged_axe" | "stone_pickaxe" | "pickaxe" | "salvaged_icepick"

-- ===================== TOOLS =====================
ResourceConfig.Tools = {
	rock = {
		id = "rock",
		displayName = "Камень",
		damage = {
			Tree = 10,
			StoneNode = 5,
			MetalNode = 5,
			SulfurNode = 5,
		},
		yieldMult = 0.50,
		swingTime = 1.3,
		durabilityLossPerHit = 0.33,
		maxDurability = 100,
		category = "Any",
	},
	stone_hatchet = {
		id = "stone_hatchet",
		displayName = "Каменный топор",
		damage = {
			Tree = 20,
			StoneNode = 5,
			MetalNode = 5,
			SulfurNode = 5,
		},
		yieldMult = 0.77,
		swingTime = 0.9,
		durabilityLossPerHit = 0.33,
		maxDurability = 100,
		category = "Axe",
	},
	hatchet = {
		id = "hatchet",
		displayName = "Топор",
		damage = {
			Tree = 30,
			StoneNode = 8,
			MetalNode = 8,
			SulfurNode = 8,
		},
		yieldMult = 0.83,
		swingTime = 0.9,
		durabilityLossPerHit = 0.33,
		maxDurability = 200,
		category = "Axe",
	},
	salvaged_axe = {
		id = "salvaged_axe",
		displayName = "Саваж-топор",
		damage = {
			Tree = 50,
			StoneNode = 10,
			MetalNode = 10,
			SulfurNode = 10,
		},
		yieldMult = 1.0,
		swingTime = 0.85,
		durabilityLossPerHit = 0.3,
		maxDurability = 400,
		category = "Axe",
	},
	stone_pickaxe = {
		id = "stone_pickaxe",
		displayName = "Каменная кирка",
		damage = {
			Tree = 5,
			StoneNode = 16,
			MetalNode = 16,
			SulfurNode = 16,
		},
		yieldMult = 0.77,
		swingTime = 0.9,
		durabilityLossPerHit = 0.33,
		maxDurability = 100,
		category = "Pickaxe",
	},
	pickaxe = {
		id = "pickaxe",
		displayName = "Кирка",
		damage = {
			Tree = 10,
			StoneNode = 30,
			MetalNode = 30,
			SulfurNode = 30,
		},
		yieldMult = 1.0,
		swingTime = 1.5,
		durabilityLossPerHit = 1.0,
		maxDurability = 200,
		category = "Pickaxe",
	},
	salvaged_icepick = {
		id = "salvaged_icepick",
		displayName = "Саваж-ледоруб",
		damage = {
			Tree = 10,
			StoneNode = 50,
			MetalNode = 50,
			SulfurNode = 50,
		},
		yieldMult = 1.0,
		swingTime = 1.25,
		durabilityLossPerHit = 0.33,
		maxDurability = 400,
		category = "Pickaxe",
	},
}

-- ===================== NODES =====================
-- baseYield = сколько ресурса при yieldMult = 1.0 и полном сборе (до finish bonus)
ResourceConfig.Nodes = {
	Tree = {
		kind = "Tree",
		resourceId = "wood",
		maxHp = 1000,
		baseYield = 750, -- типичное дерево
		finishBonusMult = 0.20, -- +20% при добивании
		respawnSeconds = 600,
		preferredTool = "Axe",
	},
	StoneNode = {
		kind = "StoneNode",
		resourceId = "stone",
		maxHp = 500,
		baseYield = 750,
		finishBonusMult = 0.20,
		respawnSeconds = 450,
		preferredTool = "Pickaxe",
	},
	MetalNode = {
		kind = "MetalNode",
		resourceId = "metal_ore",
		maxHp = 500,
		baseYield = 500,
		finishBonusMult = 0.20,
		respawnSeconds = 500,
		preferredTool = "Pickaxe",
	},
	SulfurNode = {
		kind = "SulfurNode",
		resourceId = "sulfur_ore",
		maxHp = 300,
		baseYield = 300,
		finishBonusMult = 0.20,
		respawnSeconds = 500,
		preferredTool = "Pickaxe",
	},
}

-- Hotspot: удар по «сладкой точке» даёт x1.5 урона по HP ноды (быстрее ломает, не больше ресурсов)
ResourceConfig.HotspotDamageMult = 1.5

-- Расчёт выхода за один удар
-- fractionOfNode = damage / maxHp
-- raw = baseYield * fraction * yieldMult
ResourceConfig.ComputeHitYield = function(nodeKind: NodeKind, toolId: ToolId, damageDealt: number, isHotspot: boolean): number
	local node = ResourceConfig.Nodes[nodeKind]
	local tool = ResourceConfig.Tools[toolId]
	if not node or not tool then
		return 0
	end
	local dmg = damageDealt
	if isHotspot then
		dmg = dmg * ResourceConfig.HotspotDamageMult
	end
	local fraction = math.clamp(dmg / node.maxHp, 0, 1)
	local amount = node.baseYield * fraction * tool.yieldMult
	return math.max(1, math.floor(amount + 0.5))
end

ResourceConfig.ComputeFinishBonus = function(nodeKind: NodeKind, toolId: ToolId): number
	local node = ResourceConfig.Nodes[nodeKind]
	local tool = ResourceConfig.Tools[toolId]
	if not node or not tool then
		return 0
	end
	return math.floor(node.baseYield * node.finishBonusMult * tool.yieldMult + 0.5)
end

return ResourceConfig
