--!strict
--[[
	BuildingController v0.6 — ghost soft/hard, occupied sockets, R rotate
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)
local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)
local SocketMath = require(ReplicatedStorage.Shared.Building.SocketMath)

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local camera = Workspace.CurrentCamera

local BuildingController = {}

local currentPieceId = "foundation"
local pieceCycle = {
	"foundation", "foundation_triangle", "wall", "wall_half", "wall_doorway",
	"wall_window", "wall_frame", "floor", "floor_triangle", "stairs", "floor_hatch", "wall_ladder",
}
local cycleIndex = 1
local ghost: Model? = nil
local ghostPrimary: Part? = nil
local softMarker: Part? = nil
local hardMarker: Part? = nil
local buildMode = false
local deployMode = false
local deployItemId: string? = nil
local rotationY = 0
local equippedItemId: string? = nil
local lastHit: any = nil
local canPlace = false
local stabilityLabel: BillboardGui? = nil

local remotes = nil

local function getRemotes()
	local folder = ReplicatedStorage:WaitForChild("Remotes", 10)
	if not folder then return nil end
	return {
		Place = folder:WaitForChild("PlacePiece") :: RemoteEvent,
		Upgrade = folder:WaitForChild("UpgradePiece") :: RemoteEvent,
		Demolish = folder:WaitForChild("DemolishPiece") :: RemoteEvent,
		Melee = folder:WaitForChild("MeleeAttack") :: RemoteEvent,
		Deploy = folder:FindFirstChild("DeployItem") :: RemoteEvent?,
		ToggleDoor = folder:FindFirstChild("ToggleDoor") :: RemoteEvent?,
	}
end

local function resolvePieceId(): string
	if deployMode and deployItemId then
		local idef = ItemsConfig.Items[deployItemId]
		return (idef and idef.deployPiece) or deployItemId
	end
	return currentPieceId
end

local function buildClientPiecesMap(): { [string]: any }
	local map = {}
	for _, model in CollectionService:GetTagged("BuildingPiece") do
		local id = model:GetAttribute("PieceId")
		local ptype = model:GetAttribute("PieceType")
		if typeof(id) == "string" and typeof(ptype) == "string" then
			local stab = model:GetAttribute("Stability")
			map[id] = {
				pieceId = ptype,
				cframe = model:GetPivot(),
				stability = if typeof(stab) == "number" then stab / 100 else 1,
			}
		end
	end
	return map
end

-- Reconstruct occupied keys client-side so ghost turns red on already taken sockets
local function buildOccupiedMap(piecesMap: { [string]: any }): { [string]: boolean }
	local occ: { [string]: boolean } = {}
	local CELL = BuildingConfig.Rules.CellSize
	for id, p in piecesMap do
		local pdef = BuildingConfig.Pieces[p.pieceId]
		if pdef then
			local pos = p.cframe.Position
			local kind = pdef.kind
			if kind == "Foundation" then
				occ[SocketMath.CellKey(Vector3.new(pos.X, 0, pos.Z)) .. "_found"] = true
			elseif kind == "Floor" then
				occ[SocketMath.CellKey(Vector3.new(pos.X, pos.Y, pos.Z)) .. "_floor"] = true
			elseif kind == "Wall" or kind == "WallDoorway" or kind == "WallWindow" or kind == "WallFrame" then
				local baseY = pos.Y - pdef.size.Y / 2
				local keyCenter = string.format(
					"WALL_%d_%d_%d_%d",
					math.floor(pos.X / 0.5 + 0.5),
					math.floor(baseY / 0.5 + 0.5),
					math.floor(pos.Z / 0.5 + 0.5),
					math.floor(((math.atan2(p.cframe.LookVector.X, p.cframe.LookVector.Z) * 180 / math.pi) % 360) / 90 + 0.5) % 4
				)
				occ[keyCenter] = true
				occ[SocketMath.EdgeKey(Vector3.new(pos.X, 0, pos.Z), "UP", baseY) .. "_wallstack"] = true
			elseif kind == "Stairs" then
				occ[SocketMath.CellKey(pos) .. "_stairs"] = true
			elseif kind == "Door" then
				if p.parentId then
					occ[tostring(p.parentId) .. "_door"] = true
				end
			elseif kind == "WallLadder" then
				occ[string.format("LADDER_%d_%d_%d", math.floor(pos.X), math.floor(pos.Y), math.floor(pos.Z))] = true
			end
		end
	end
	return occ
end

local function clearGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	ghostPrimary = nil
	softMarker = nil
	hardMarker = nil
	stabilityLabel = nil
end

local function ensureGhost()
	local pieceId = resolvePieceId()
	local def = BuildingConfig.Pieces[pieceId]
	if not def then return end

	clearGhost()

	ghost = Instance.new("Model")
	ghost.Name = "BuildGhost"

	ghostPrimary = Instance.new("Part")
	ghostPrimary.Name = "Primary"
	ghostPrimary.Size = def.size
	ghostPrimary.Anchored = true
	ghostPrimary.CanCollide = false
	ghostPrimary.CastShadow = false
	ghostPrimary.Transparency = 0.45
	ghostPrimary.Color = Color3.fromRGB(80, 180, 255)
	ghostPrimary.Material = Enum.Material.ForceField
	ghostPrimary.Parent = ghost
	ghost.PrimaryPart = ghostPrimary
	ghost.Parent = workspace

	-- Soft / Hard side markers for walls
	if def.hasSoftSide then
		local thick = def.size.Z
		softMarker = Instance.new("Part")
		softMarker.Name = "SoftSide"
		softMarker.Size = Vector3.new(def.size.X * 0.9, def.size.Y * 0.15, 0.15)
		softMarker.Anchored = true
		softMarker.CanCollide = false
		softMarker.Transparency = 0.25
		softMarker.Color = Color3.fromRGB(80, 200, 100) -- green = soft
		softMarker.Material = Enum.Material.Neon
		softMarker.Parent = ghost

		hardMarker = Instance.new("Part")
		hardMarker.Name = "HardSide"
		hardMarker.Size = Vector3.new(def.size.X * 0.9, def.size.Y * 0.15, 0.15)
		hardMarker.Anchored = true
		hardMarker.CanCollide = false
		hardMarker.Transparency = 0.25
		hardMarker.Color = Color3.fromRGB(220, 70, 70) -- red = hard
		hardMarker.Material = Enum.Material.Neon
		hardMarker.Parent = ghost

		-- Arrow pointing soft direction (LookVector = soft outward typically)
		local arrow = Instance.new("Part")
		arrow.Name = "SoftArrow"
		arrow.Size = Vector3.new(0.4, 0.4, 1.2)
		arrow.Anchored = true
		arrow.CanCollide = false
		arrow.Transparency = 0.2
		arrow.Color = Color3.fromRGB(100, 220, 120)
		arrow.Material = Enum.Material.Neon
		arrow.Parent = ghost
	end

	stabilityLabel = Instance.new("BillboardGui")
	stabilityLabel.Size = UDim2.fromOffset(100, 28)
	stabilityLabel.StudsOffset = Vector3.new(0, def.size.Y / 2 + 1.5, 0)
	stabilityLabel.AlwaysOnTop = true
	stabilityLabel.Parent = ghostPrimary
	local lab = Instance.new("TextLabel")
	lab.Name = "Stab"
	lab.Size = UDim2.fromScale(1, 1)
	lab.BackgroundTransparency = 1
	lab.TextColor3 = Color3.new(1, 1, 1)
	lab.Font = Enum.Font.GothamBold
	lab.TextSize = 14
	lab.Text = ""
	lab.Parent = stabilityLabel
end

local function updateSideMarkers(cf: CFrame, def: any)
	if not softMarker or not hardMarker or not ghostPrimary then return end
	local halfZ = def.size.Z / 2 + 0.08
	softMarker.CFrame = cf * CFrame.new(0, def.size.Y * 0.35, -halfZ)
	hardMarker.CFrame = cf * CFrame.new(0, def.size.Y * 0.35, halfZ)
	local arrow = ghost and ghost:FindFirstChild("SoftArrow") :: Part?
	if arrow then
		arrow.CFrame = cf * CFrame.new(0, 0, -halfZ - 0.8)
	end
end

local function updateGhost()
	if not ghost or not ghostPrimary then return end
	if not buildMode and not deployMode then return end

	local unitRay = camera:ScreenPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ghost, player.Character }
	local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 220, params)
	local hitPos = result and result.Position or (unitRay.Origin + unitRay.Direction * 40)

	local pieceId = resolvePieceId()
	local def = BuildingConfig.Pieces[pieceId]
	local map = buildClientPiecesMap()
	local occupied = buildOccupiedMap(map)
	local candidates = SocketMath.FindCandidates(pieceId, hitPos, map, occupied)
	local best, ok = SocketMath.PickBest(candidates, hitPos)

	-- Extra client check: reject if another wall center is too close with same orientation
	if best and def and (def.kind == "Wall" or def.kind == "WallDoorway" or def.kind == "WallWindow" or def.kind == "WallFrame") then
		local bpos = best.cframe.Position
		for _, p in map do
			local pd = BuildingConfig.Pieces[p.pieceId]
			if pd and (pd.kind == "Wall" or pd.kind == "WallDoorway" or pd.kind == "WallWindow" or pd.kind == "WallFrame") then
				local d = (p.cframe.Position - bpos).Magnitude
				if d < 1.5 then
					ok = false
					break
				end
			end
		end
	end

	if best and best.socketKind == "ground" then
		local down = Workspace:Raycast(Vector3.new(best.cframe.X, hitPos.Y + 80, best.cframe.Z), Vector3.new(0, -200, 0), params)
		local gy = down and down.Position.Y or hitPos.Y
		local half = def and def.size.Y / 2 or 1
		best = {
			cframe = CFrame.new(best.cframe.X, gy + half, best.cframe.Z) * (best.cframe - best.cframe.Position),
			stability = best.stability,
			parentId = best.parentId,
			socketKind = best.socketKind,
			occupiedKey = best.occupiedKey,
		}
		ok = true
	end

	if best and def and def.snapMode == "free" then
		local down = Workspace:Raycast(Vector3.new(best.cframe.X, hitPos.Y + 80, best.cframe.Z), Vector3.new(0, -200, 0), params)
		local gy = down and down.Position.Y or hitPos.Y
		local half = def.size.Y / 2
		best = {
			cframe = CFrame.new(best.cframe.X, gy + half, best.cframe.Z) * CFrame.Angles(0, math.rad(rotationY), 0),
			stability = 1,
			parentId = nil,
			socketKind = "ground",
			occupiedKey = nil,
		}
		ok = true
	end

	if best then
		local cf = best.cframe
		if rotationY ~= 0 and best.socketKind ~= "doorway" and best.socketKind ~= "wall_face" then
			cf = CFrame.new(cf.Position) * CFrame.Angles(0, math.rad(rotationY), 0) * (cf - cf.Position)
		end
		ghost:PivotTo(cf)
		canPlace = ok
		local col = if ok then Color3.fromRGB(80, 200, 120) else Color3.fromRGB(220, 60, 60)
		ghostPrimary.Color = col
		if def then
			updateSideMarkers(cf, def)
		end
		lastHit = best
		if stabilityLabel then
			local lab = stabilityLabel:FindFirstChild("Stab") :: TextLabel?
			if lab then
				local softHint = if def and def.hasSoftSide then "  S→" else ""
				lab.Text = string.format("%d%%%s", math.floor(best.stability * 100 + 0.5), softHint)
				lab.TextColor3 = if ok then Color3.fromRGB(180, 255, 180) else Color3.fromRGB(255, 120, 120)
			end
		end
	else
		ghost:PivotTo(CFrame.new(hitPos + Vector3.new(0, 2, 0)))
		canPlace = false
		ghostPrimary.Color = Color3.fromRGB(220, 60, 60)
		lastHit = nil
	end
end

function BuildingController:SetBuildMode(enabled: boolean)
	buildMode = enabled
	deployMode = false
	deployItemId = nil
	if enabled then
		ensureGhost()
	else
		clearGhost()
	end
end

function BuildingController:StartDeploy(itemId: string)
	local idef = ItemsConfig.Items[itemId]
	if not idef or not idef.deployPiece then return end
	deployMode = true
	deployItemId = itemId
	buildMode = false
	currentPieceId = idef.deployPiece
	ensureGhost()
	print("[Build] Deploy:", itemId)
end

function BuildingController:CancelDeploy()
	deployMode = false
	deployItemId = nil
	clearGhost()
end

function BuildingController:CyclePiece()
	cycleIndex = cycleIndex % #pieceCycle + 1
	currentPieceId = pieceCycle[cycleIndex]
	ensureGhost()
	print("[Build] Selected:", currentPieceId)
end

function BuildingController:Rotate(dir: number)
	rotationY = (rotationY + dir * 90) % 360
end

function BuildingController:TryPlace()
	if not ghost or not ghostPrimary or not canPlace then
		print("[Build] Cannot place (red / no socket)")
		return
	end
	if not remotes then remotes = getRemotes() end
	if not remotes then return end
	local cf = ghostPrimary.CFrame
	if deployMode and deployItemId then
		if remotes.Deploy then
			remotes.Deploy:FireServer(deployItemId, cf)
		end
		return
	end
	if not buildMode then return end
	-- softSideOutward: LookVector points soft side
	remotes.Place:FireServer(currentPieceId, cf, true)
	print("[Build] Place:", currentPieceId, "stab", lastHit and lastHit.stability)
end

local function getLookedModel(): Model?
	local unitRay = camera:ScreenPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 30, params)
	if not result then return nil end
	local model = result.Instance:FindFirstAncestorOfClass("Model")
	if model and CollectionService:HasTag(model, "BuildingPiece") then
		return model
	end
	return nil
end

function BuildingController:Init()
	task.spawn(function() remotes = getRemotes() end)

	local equipBind = ReplicatedStorage:FindFirstChild("EquippedItemChanged")
	if not equipBind then
		equipBind = Instance.new("BindableEvent")
		equipBind.Name = "EquippedItemChanged"
		equipBind.Parent = ReplicatedStorage
	end
	equipBind.Event:Connect(function(itemId: string?)
		equippedItemId = itemId
	end)

	local deployBind = ReplicatedStorage:FindFirstChild("RequestDeploy")
	if not deployBind then
		deployBind = Instance.new("BindableEvent")
		deployBind.Name = "RequestDeploy"
		deployBind.Parent = ReplicatedStorage
	end
	deployBind.Event:Connect(function(itemId: string)
		self:StartDeploy(itemId)
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.B then
			self:SetBuildMode(not buildMode)
			print("[Build] Mode:", buildMode)
		elseif input.KeyCode == Enum.KeyCode.T and (buildMode or deployMode) then
			self:CyclePiece()
		elseif input.KeyCode == Enum.KeyCode.R and (buildMode or deployMode) then
			self:Rotate(1)
		elseif input.KeyCode == Enum.KeyCode.Q and (buildMode or deployMode) then
			self:Rotate(-1)
		elseif input.KeyCode == Enum.KeyCode.E and (buildMode or deployMode) then
			-- E rotates +90 only in build; interact is handled by inventory when not building
			self:Rotate(1)
		elseif input.KeyCode == Enum.KeyCode.F then
			if equippedItemId == "hammer" then
				local m = getLookedModel()
				if m and remotes then
					remotes.Demolish:FireServer(m:GetAttribute("PieceId"))
				end
			end
		elseif input.KeyCode == Enum.KeyCode.Escape then
			if deployMode then self:CancelDeploy()
			elseif buildMode then self:SetBuildMode(false) end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			if buildMode or deployMode then
				self:TryPlace()
			elseif equippedItemId == "hammer" then
				local m = getLookedModel()
				if m and remotes then remotes.Upgrade:FireServer(m:GetAttribute("PieceId")) end
			elseif equippedItemId == "spear" then
				local m = getLookedModel()
				if remotes then remotes.Melee:FireServer(m and m:GetAttribute("PieceId")) end
			else
				local m = getLookedModel()
				if m and (m:GetAttribute("PieceType") == "door_wood" or m:GetAttribute("PieceType") == "door_metal") then
					if remotes and remotes.ToggleDoor then
						remotes.ToggleDoor:FireServer(m:GetAttribute("PieceId"))
					end
				end
			end
		end
	end)

	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		if not buildMode and not deployMode then return end
		acc += dt
		if acc < 0.04 then return end
		acc = 0
		updateGhost()
	end)

	print("[BuildingController] v0.6 ghost soft/hard · R rotate · T cycle · occupied check")
end

BuildingController:Init()
return BuildingController
