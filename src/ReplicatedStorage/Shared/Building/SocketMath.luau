--!strict
--[[
	SocketMath — snap points + stability.
	Floor snaps to wall TOP or adjacent floor EDGE.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)

local SocketMath = {}

local CELL = BuildingConfig.Rules.CellSize
local MIN_STABILITY = BuildingConfig.Rules.MinStability

export type SocketHit = {
	cframe: CFrame,
	stability: number,
	parentId: string?,
	socketKind: string,
	occupiedKey: string?,
}

local function quantize(n: number, step: number): number
	return math.floor(n / step + 0.5) * step
end

function SocketMath.CellKey(pos: Vector3): string
	return string.format("%d_%d_%d", quantize(pos.X, CELL), quantize(pos.Y, 1), quantize(pos.Z, CELL))
end

function SocketMath.EdgeKey(center: Vector3, edgeDir: string, yLevel: number): string
	return string.format(
		"E_%d_%d_%d_%s",
		quantize(center.X, CELL),
		quantize(yLevel, 0.5),
		quantize(center.Z, CELL),
		edgeDir
	)
end

local EDGES = {
	{ name = "N", offset = Vector3.new(0, 0, CELL / 2), rotY = 0 },
	{ name = "S", offset = Vector3.new(0, 0, -CELL / 2), rotY = 180 },
	{ name = "E", offset = Vector3.new(CELL / 2, 0, 0), rotY = 90 },
	{ name = "W", offset = Vector3.new(-CELL / 2, 0, 0), rotY = 270 },
}

function SocketMath.ComputeStability(parentStability: number, linkType: string): number
	local rules = BuildingConfig.Rules
	if linkType == "ground" or linkType == "foundation_adj" then
		return 1.0
	elseif linkType == "wall_vertical" or linkType == "wall_on_foundation" then
		return parentStability
	elseif linkType == "floor_on_wall" then
		return parentStability * (rules.FloorFromWallMult or 0.9)
	elseif linkType == "floor_from_floor" then
		return parentStability * (rules.FloorFromFloorMult or 0.75)
	elseif linkType == "doorway" or linkType == "wall_face" then
		return parentStability
	end
	return parentStability * 0.8
end

function SocketMath.IsPlaceable(stability: number): boolean
	return stability >= MIN_STABILITY
end

function SocketMath.FindCandidates(
	pieceType: string,
	hitPos: Vector3,
	piecesMap: { [string]: any },
	occupiedEdges: { [string]: boolean }?
): { SocketHit }
	local def = BuildingConfig.Pieces[pieceType]
	if not def then
		return {}
	end
	local kind = def.kind
	local results: { SocketHit } = {}
	local occupied = occupiedEdges or {}

	local function add(hit: SocketHit)
		if hit.occupiedKey and occupied[hit.occupiedKey] then
			return
		end
		table.insert(results, hit)
	end

	if kind == "Foundation" then
		local snapX = quantize(hitPos.X, CELL)
		local snapZ = quantize(hitPos.Z, CELL)
		add({
			cframe = CFrame.new(snapX, hitPos.Y + def.size.Y / 2, snapZ),
			stability = 1.0,
			parentId = nil,
			socketKind = "ground",
			occupiedKey = SocketMath.CellKey(Vector3.new(snapX, 0, snapZ)) .. "_found",
		})
		for id, p in piecesMap do
			local pdef = BuildingConfig.Pieces[p.pieceId]
			if pdef and pdef.kind == "Foundation" then
				for _, edge in EDGES do
					local center = p.cframe.Position + edge.offset * 2
					add({
						cframe = CFrame.new(center.X, p.cframe.Position.Y, center.Z),
						stability = 1.0,
						parentId = id,
						socketKind = "foundation_adj",
						occupiedKey = SocketMath.CellKey(Vector3.new(center.X, 0, center.Z)) .. "_found",
					})
				end
			end
		end
	end

	if kind == "Wall" or kind == "WallDoorway" or kind == "WallWindow" or kind == "WallFrame" then
		for id, p in piecesMap do
			local pdef = BuildingConfig.Pieces[p.pieceId]
			if pdef then
				if pdef.kind == "Foundation" or pdef.kind == "Floor" then
					local topY = p.cframe.Position.Y + pdef.size.Y / 2
					for _, edge in EDGES do
						local thick = def.size.Z
						local dir = if edge.offset.Magnitude > 0.01 then edge.offset.Unit else Vector3.new(0, 0, 1)
						local inward = -dir * (thick / 2)
						local edgePos = p.cframe.Position + edge.offset + inward
						local wallCenter = Vector3.new(edgePos.X, topY + def.size.Y / 2, edgePos.Z)
						local key = SocketMath.EdgeKey(p.cframe.Position, edge.name, topY) .. "_wall"
						add({
							cframe = CFrame.new(wallCenter) * CFrame.Angles(0, math.rad(edge.rotY), 0),
							stability = SocketMath.ComputeStability(p.stability or 1, "wall_on_foundation"),
							parentId = id,
							socketKind = "wall_base",
							occupiedKey = key,
						})
					end
				end
				if pdef.kind == "Wall" or pdef.kind == "WallDoorway" or pdef.kind == "WallWindow" or pdef.kind == "WallFrame" then
					local topY = p.cframe.Position.Y + pdef.size.Y / 2
					local wallCenter = Vector3.new(p.cframe.Position.X, topY + def.size.Y / 2, p.cframe.Position.Z)
					local rotOnly = p.cframe - p.cframe.Position
					local key = SocketMath.EdgeKey(p.cframe.Position, "UP", topY) .. "_wallstack"
					add({
						cframe = CFrame.new(wallCenter) * rotOnly,
						stability = SocketMath.ComputeStability(p.stability or 1, "wall_vertical"),
						parentId = id,
						socketKind = "wall_base",
						occupiedKey = key,
					})
				end
			end
		end
	end

	if kind == "Floor" then
		for id, p in piecesMap do
			local pdef = BuildingConfig.Pieces[p.pieceId]
			if pdef then
				if pdef.kind == "Wall" or pdef.kind == "WallDoorway" or pdef.kind == "WallWindow" or pdef.kind == "WallFrame" then
					local topY = p.cframe.Position.Y + pdef.size.Y / 2
					local look = p.cframe.LookVector
					for _, side in { 1, -1 } do
						local inward = -look * side * (CELL / 2)
						local cx = quantize(p.cframe.Position.X + inward.X, CELL)
						local cz = quantize(p.cframe.Position.Z + inward.Z, CELL)
						local floorCenter = Vector3.new(cx, topY + def.size.Y / 2, cz)
						local key = SocketMath.CellKey(Vector3.new(cx, topY, cz)) .. "_floor"
						add({
							cframe = CFrame.new(floorCenter),
							stability = SocketMath.ComputeStability(p.stability or 1, "floor_on_wall"),
							parentId = id,
							socketKind = "wall_top",
							occupiedKey = key,
						})
					end
				end
				if pdef.kind == "Floor" then
					for _, edge in EDGES do
						local neighbor = p.cframe.Position + Vector3.new(edge.offset.X * 2, 0, edge.offset.Z * 2)
						local floorCenter = Vector3.new(neighbor.X, p.cframe.Position.Y, neighbor.Z)
						local key = SocketMath.CellKey(Vector3.new(neighbor.X, p.cframe.Position.Y, neighbor.Z)) .. "_floor"
						add({
							cframe = CFrame.new(floorCenter),
							stability = SocketMath.ComputeStability(p.stability or 1, "floor_from_floor"),
							parentId = id,
							socketKind = "floor_edge",
							occupiedKey = key,
						})
					end
				end
			end
		end
	end

	if kind == "Stairs" then
		for id, p in piecesMap do
			local pdef = BuildingConfig.Pieces[p.pieceId]
			if pdef and (pdef.kind == "Floor" or pdef.kind == "Foundation") then
				local topY = p.cframe.Position.Y + pdef.size.Y / 2
				local c = Vector3.new(p.cframe.Position.X, topY + def.size.Y / 2, p.cframe.Position.Z)
				add({
					cframe = CFrame.new(c),
					stability = p.stability or 1,
					parentId = id,
					socketKind = "wall_top",
					occupiedKey = SocketMath.CellKey(c) .. "_stairs",
				})
			end
		end
	end

	if kind == "Door" then
		for id, p in piecesMap do
			if p.pieceId == "wall_doorway" then
				add({
					cframe = p.cframe * CFrame.new(0, -1.5, 0),
					stability = p.stability or 1,
					parentId = id,
					socketKind = "doorway",
					occupiedKey = id .. "_door",
				})
			end
		end
	end

	if kind == "WallLadder" then
		-- Both faces of the wall; ladder rungs face outward (away from wall core).
		-- Base visual has rungs offset on +local Z; we orient so +Z points away from wall.
		for id, p in piecesMap do
			local pdef = BuildingConfig.Pieces[p.pieceId]
			if pdef and (pdef.kind == "Wall" or pdef.kind == "WallDoorway" or pdef.kind == "WallWindow" or pdef.kind == "WallFrame") then
				local look = p.cframe.LookVector
				local halfT = (pdef.size.Z / 2) + 0.4
				for _, side in { 1, -1 } do
					local outward = look * side
					local pos = p.cframe.Position + outward * halfT
					-- Face outward: LookVector of ladder points away from wall
					local cf = CFrame.lookAt(pos, pos + outward, Vector3.yAxis)
					-- Extra 180 so climb face (rungs on +Z in model) matches outward
					cf = cf * CFrame.Angles(0, math.rad(180), 0)
					add({
						cframe = cf,
						stability = p.stability or 1,
						parentId = id,
						socketKind = "wall_face",
						occupiedKey = id .. "_ladder_" .. tostring(side),
					})
				end
			end
		end
	end

	if kind == "FloorHatch" then
		for id, p in piecesMap do
			local pdef = BuildingConfig.Pieces[p.pieceId]
			if pdef and pdef.kind == "Floor" then
				local topY = p.cframe.Position.Y + pdef.size.Y / 2
				local c = Vector3.new(p.cframe.Position.X, topY + def.size.Y / 2, p.cframe.Position.Z)
				add({
					cframe = CFrame.new(c),
					stability = p.stability or 1,
					parentId = id,
					socketKind = "wall_top",
					occupiedKey = SocketMath.CellKey(c) .. "_hatch",
				})
			end
		end
	end

	if def.snapMode == "free" then
		add({
			cframe = CFrame.new(quantize(hitPos.X, 2), hitPos.Y + def.size.Y / 2, quantize(hitPos.Z, 2)),
			stability = 1.0,
			parentId = nil,
			socketKind = "ground",
			occupiedKey = nil,
		})
	end

	return results
end

function SocketMath.PickBest(candidates: { SocketHit }, hitPos: Vector3, maxDist: number?): (SocketHit?, boolean)
	local limit = maxDist or (CELL * 2.2)
	local bestOk: SocketHit? = nil
	local bestOkDist = limit
	local bestAny: SocketHit? = nil
	local bestAnyDist = limit
	for _, c in candidates do
		local d = (c.cframe.Position - hitPos).Magnitude
		if d < bestAnyDist then
			bestAnyDist = d
			bestAny = c
		end
		if SocketMath.IsPlaceable(c.stability) and d < bestOkDist then
			bestOkDist = d
			bestOk = c
		end
	end
	if bestOk then
		return bestOk, true
	end
	return bestAny, false
end

return SocketMath
