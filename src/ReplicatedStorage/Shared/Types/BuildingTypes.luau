--!strict
--[[
	BuildingTypes — типы для стройки в стиле Rust.
	Все числа и ID согласованы с Config.
]]

export type Grade = "Twig" | "Wood" | "Stone" | "Metal" | "Armored"

export type PieceKind =
	| "Foundation"
	| "FoundationTriangle"
	| "Wall"
	| "WallDoorway"
	| "WallWindow"
	| "Floor"
	| "Stairs"
	| "Roof"
	| "Door"
	| "ToolCupboard"
	| "LockKey"
	| "LockCode"

export type GradeStats = {
	hp: number,
	upgradeCost: { [string]: number }, -- itemId -> amount
	placeCost: { [string]: number }?,   -- только для Twig (стоимость постановки)
}

export type PieceDef = {
	id: string,
	kind: PieceKind,
	displayName: string,
	-- размер в studs (квадрат ~3x3 как 3м в Rust)
	size: Vector3,
	-- куда можно ставить
	requiresSupport: boolean, -- стены/полы требуют foundation/edge
	canPlaceOnGround: boolean,
	-- сокеты, которые модель должна иметь (Attachment names)
	sockets: { string },
	-- для двери: только в WallDoorway
	requiresFrame: boolean?,
}

export type BuildingPieceState = {
	id: string,           -- unique instance id
	pieceId: string,      -- def id
	grade: Grade,
	hp: number,
	maxHp: number,
	ownerUserId: number,
	clanId: string?,
	cframe: CFrame,
	softSideOutward: boolean, -- soft side наружу = плохо (как в Rust)
	lockId: string?,      -- id замка если есть
	tcId: string?,        -- связанный Tool Cupboard
}

export type LockState = {
	id: string,
	kind: "Key" | "Code",
	ownerUserId: number,
	code: string?,           -- 4 digits for Code
	authorized: { [number]: boolean }, -- userId -> true
	guestCode: string?,
	parentPieceId: string,   -- door / box / tc
}

export type TCState = {
	id: string,
	ownerUserId: number,
	authorized: { [number]: boolean },
	upkeep: { [string]: number }, -- resources inside
	radius: number, -- studs
	cframe: CFrame,
}

return nil
