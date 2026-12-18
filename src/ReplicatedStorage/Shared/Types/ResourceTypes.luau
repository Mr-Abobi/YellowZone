--!strict
--[[
	ResourceTypes — добыча ресурсов в стиле Rust.
]]

export type ResourceId = "wood" | "stone" | "metal_ore" | "sulfur_ore" | "metal_frag" | "charcoal" | "cloth" | "scrap"

export type ToolId = "rock" | "stone_hatchet" | "hatchet" | "salvaged_axe" | "stone_pickaxe" | "pickaxe" | "salvaged_icepick"

export type NodeKind = "Tree" | "StoneNode" | "MetalNode" | "SulfurNode"

export type ToolStats = {
	id: ToolId,
	displayName: string,
	-- урон по HP ноды за удар
	damage: { [NodeKind]: number },
	-- множитель итогового выхода (0.5 = rock, 1.0 = metal tools)
	yieldMult: number,
	-- интервал между ударами (сек)
	swingTime: number,
	durabilityLossPerHit: number,
	maxDurability: number,
}

export type NodeDef = {
	kind: NodeKind,
	resourceId: ResourceId,
	-- полное HP ноды (сколько «урона» нужно чтобы выработать)
	maxHp: number,
	-- базовый выход при 100% yieldMult (как у metal tools)
	baseYield: number,
	-- бонус при полном выбивании (~20% в Rust)
	finishBonusMult: number,
	respawnSeconds: number,
	-- требуется tool category
	preferredTool: "Axe" | "Pickaxe" | "Any",
}

export type ResourceNodeState = {
	id: string,
	kind: NodeKind,
	currentHp: number,
	maxHp: number,
	position: Vector3,
	respawnAt: number?, -- tick time when fully depleted
	hotspotIndex: number, -- для визуала «сладкой точки»
}

return nil
