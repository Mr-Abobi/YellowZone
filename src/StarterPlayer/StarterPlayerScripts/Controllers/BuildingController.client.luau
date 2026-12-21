--!strict
--[[
	BuildingController v0.4
	B build | R cycle | Q/E rotate | LMB place/upgrade/spear | F demolish(hammer)
	Edge walls sit on foundation top; ladders both faces; doors into doorway
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)
local ItemsConfig = require(ReplicatedStorage.Shared.Config.ItemsConfig)

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local camera = Workspace.CurrentCamera

local BuildingController = {}

local currentPieceId = "foundation"
local pieceCycle = {
	"foundation",
	"foundation_triangle",
	"wall",
	"wall_half",
	"wall_doorway",
	"wall_window",
	"wall_frame",
	"floor",
	"floor_triangle",
	"stairs",
	"floor_hatch",
	"wall_ladder",
}
local cycleIndex = 1
local ghost: Part? = nil
local buildMode = false
local deployMode = false
local deployItemId: string? = nil
local rotationY = 0
local lastSnapKey: string? = nil
local equippedItemId: string? = nil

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

local remotes = nil

local function resolvePieceId(): string
	if deployMode and deployItemId then
		local idef = ItemsConfig.Items[deployItemId]
		return (idef and idef.deployPiece) or deployItemId
	end
	return currentPieceId
end

local function ensureGhost()
	local pieceId = resolvePieceId()
	local def = BuildingConfig.Pieces[pieceId]
	if not def then return end
	if ghost and ghost.Parent then
		ghost.Size = def.size
		return
	end
	if ghost then
		ghost:Destroy()
	end
	ghost = Instance.new("Part")
	ghost.Name = "BuildGhost"
	ghost.Size = def.size
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.CastShadow = false
	ghost.Transparency = 0.45
	ghost.Color = Color3.fromRGB(80, 180, 255)
	ghost.Material = Enum.Material.ForceField
	ghost.Parent = workspace
end

local function foundationTopAt(snapX: number, snapZ: number, cell: number): number?
	local bestY: number? = nil
	for _, model in CollectionService:GetTagged("BuildingPiece") do
		local pt = model:GetAttribute("PieceType")
		if pt == "foundation" or pt == "foundation_triangle" or pt == "floor" or pt == "floor_triangle" then
			local prim = model.PrimaryPart
			if prim then
				local d = (Vector3.new(prim.Position.X, 0, prim.Position.Z) - Vector3.new(snapX, 0, snapZ)).Magnitude
				if d < cell * 0.72 then
					local top = prim.Position.Y + prim.Size.Y / 2
					if not bestY or top > bestY then
						bestY = top
					end
				end
			end
		end
	end
	return bestY
end

--[[
	Walls: center on cell edge, Y = foundation top + halfHeight (fully on floor surface).
	Thickness sits mostly inward: offset by thickness/2 toward cell center.
]]
local function computeSnapCFrame(pieceId: string, hitPos: Vector3, rotY: number): CFrame
	local cell = BuildingConfig.Rules.CellSize
	local def = BuildingConfig.Pieces[pieceId]
	local snapMode = (def and def.snapMode) or "center"
	local size = def and def.size or Vector3.new(cell, 2, cell)

	local snapX = math.floor(hitPos.X / cell + 0.5) * cell
	local snapZ = math.floor(hitPos.Z / cell + 0.5) * cell

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ghost, player.Character }
	local down = Workspace:Raycast(Vector3.new(snapX, hitPos.Y + 80, snapZ), Vector3.new(0, -200, 0), params)
	local groundY = down and down.Position.Y or hitPos.Y

	local halfY = size.Y / 2
	local rot = CFrame.Angles(0, math.rad(rotY), 0)

	if snapMode == "edge" then
		local localX = hitPos.X - snapX
		local localZ = hitPos.Z - snapZ
		local thick = size.Z
		-- wall center on the edge line, thickness mostly inside the cell
		local edgeDist = cell / 2 - thick / 2
		local ox, oz = 0, 0
		local edgeRot = 0

		if math.abs(localX) > math.abs(localZ) then
			if localX >= 0 then
				ox = edgeDist
				edgeRot = 90
			else
				ox = -edgeDist
				edgeRot = 270
			end
		else
			if localZ >= 0 then
				oz = edgeDist
				edgeRot = 0
			else
				oz = -edgeDist
				edgeRot = 180
			end
		end

		local flip = (math.floor(rotY / 90 + 0.5) % 2) * 180
		local finalRot = (edgeRot + flip) % 360

		-- Y from foundation/floor top under this cell
		local top = foundationTopAt(snapX, snapZ, cell)
		local snapY
		if top then
			snapY = top + halfY
		else
			snapY = groundY + halfY
		end

		return CFrame.new(snapX + ox, snapY, snapZ + oz) * CFrame.Angles(0, math.rad(finalRot), 0)
	elseif snapMode == "wall_face" then
		-- both faces of nearest wall
		local bestCf: CFrame? = nil
		local bestDist = cell * 1.3
		for _, model in CollectionService:GetTagged("BuildingPiece") do
			local pt = model:GetAttribute("PieceType")
			if pt == "wall" or pt == "wall_doorway" or pt == "wall_window" or pt == "wall_half" or pt == "wall_frame" then
				local prim = model.PrimaryPart
				if prim then
					local look = prim.CFrame.LookVector
					local halfT = prim.Size.Z / 2 + 0.35
					local candA = prim.Position + look * halfT
					local candB = prim.Position - look * halfT
					local dA = (candA - hitPos).Magnitude
					local dB = (candB - hitPos).Magnitude
					if dA < bestDist then
						bestDist = dA
						bestCf = CFrame.new(candA) * (prim.CFrame - prim.CFrame.Position)
					end
					if dB < bestDist then
						bestDist = dB
						-- flip to face outward from this side
						bestCf = CFrame.new(candB) * (prim.CFrame - prim.CFrame.Position) * CFrame.Angles(0, math.rad(180), 0)
					end
				end
			end
		end
		if bestCf then
			return bestCf
		end
		return CFrame.new(snapX, groundY + halfY, snapZ) * rot
	elseif snapMode == "doorway" then
		-- snap to nearest doorway center
		local bestCf: CFrame? = nil
		local bestDist = 6
		for _, model in CollectionService:GetTagged("BuildingPiece") do
			if model:GetAttribute("PieceType") == "wall_doorway" then
				local prim = model.PrimaryPart
				if prim then
					-- use model pivot approx
					local pos = model:GetPivot().Position
					local d = (pos - hitPos).Magnitude
					if d < bestDist then
						bestDist = d
						bestCf = model:GetPivot() * CFrame.new(0, -1.5, 0)
					end
				end
			end
		end
		if bestCf then
			return bestCf
		end
		return CFrame.new(snapX, groundY + halfY, snapZ) * rot
	elseif snapMode == "free" then
		local fx = math.floor(hitPos.X / 2 + 0.5) * 2
		local fz = math.floor(hitPos.Z / 2 + 0.5) * 2
		local top = foundationTopAt(fx, fz, cell)
		local fy = (top or groundY) + halfY
		return CFrame.new(fx, fy, fz) * rot
	else
		-- center: foundation / floor / stairs
		local top = foundationTopAt(snapX, snapZ, cell)
		local snapY
		if pieceId == "foundation" or pieceId == "foundation_triangle" then
			snapY = groundY + halfY
		elseif top then
			if pieceId == "floor" or pieceId == "floor_triangle" or pieceId == "floor_hatch" then
				-- ceiling on top of walls
				local wallTop: number? = nil
				for _, model in CollectionService:GetTagged("BuildingPiece") do
					local pt = model:GetAttribute("PieceType")
					if pt == "wall" or pt == "wall_doorway" or pt == "wall_window" then
						local prim = model.PrimaryPart
						if prim then
							local d = (Vector3.new(prim.Position.X, 0, prim.Position.Z) - Vector3.new(snapX, 0, snapZ)).Magnitude
							if d < cell * 0.85 then
								local t = prim.Position.Y + prim.Size.Y / 2
								if not wallTop or t > wallTop then
									wallTop = t
								end
							end
						end
					end
				end
				snapY = (wallTop or top) + halfY
			else
				snapY = top + halfY
			end
		else
			snapY = groundY + halfY
		end
		return CFrame.new(snapX, snapY, snapZ) * rot
	end
end

local function updateGhost()
	if not ghost then return end
	if not buildMode and not deployMode then return end

	local unitRay = camera:ScreenPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ghost, player.Character }
	local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 200, params)
	local hitPos = result and result.Position or (unitRay.Origin + unitRay.Direction * 40)

	local pieceId = resolvePieceId()
	local cf = computeSnapCFrame(pieceId, hitPos, rotationY)
	local key = string.format("%.1f_%.1f_%.1f_%d", cf.X, cf.Y, cf.Z, rotationY)
	if lastSnapKey == key then
		ghost.CFrame = cf
		return
	end
	lastSnapKey = key
	ghost.CFrame = cf
end

function BuildingController:SetBuildMode(enabled: boolean)
	buildMode = enabled
	deployMode = false
	deployItemId = nil
	lastSnapKey = nil
	if enabled then
		ensureGhost()
	elseif ghost then
		ghost:Destroy()
		ghost = nil
	end
end

function BuildingController:StartDeploy(itemId: string)
	local idef = ItemsConfig.Items[itemId]
	if not idef or not idef.deployPiece then
		warn("[Build] not deployable", itemId)
		return
	end
	deployMode = true
	deployItemId = itemId
	buildMode = false
	lastSnapKey = nil
	currentPieceId = idef.deployPiece
	ensureGhost()
	print("[Build] Deploy mode:", itemId)
end

function BuildingController:CancelDeploy()
	deployMode = false
	deployItemId = nil
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
end

function BuildingController:CyclePiece()
	cycleIndex = cycleIndex % #pieceCycle + 1
	currentPieceId = pieceCycle[cycleIndex]
	lastSnapKey = nil
	ensureGhost()
	print("[Build] Selected:", currentPieceId, "rot:", rotationY)
end

function BuildingController:Rotate(dir: number)
	rotationY = (rotationY + dir * 90) % 360
	lastSnapKey = nil
	print("[Build] Rotation:", rotationY)
end

function BuildingController:TryPlace()
	if not ghost then return end
	if not remotes then remotes = getRemotes() end
	if not remotes then return end
	if deployMode and deployItemId then
		if remotes.Deploy then
			remotes.Deploy:FireServer(deployItemId, ghost.CFrame)
			print("[Build] Deploy:", deployItemId)
		end
		return
	end
	if not buildMode then return end
	remotes.Place:FireServer(currentPieceId, ghost.CFrame, false)
	print("[Build] Place:", currentPieceId)
end

local function getLookedModel(): Model?
	local unitRay = camera:ScreenPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 30, params)
	if not result or not result.Instance then return nil end
	local model = result.Instance:FindFirstAncestorOfClass("Model")
	if model and CollectionService:HasTag(model, "BuildingPiece") then
		return model
	end
	return nil
end

local function getLookedPieceId(): string?
	local m = getLookedModel()
	return m and m:GetAttribute("PieceId") or nil
end

function BuildingController:TryUpgrade()
	if not remotes then remotes = getRemotes() end
	if not remotes then return end
	local id = getLookedPieceId()
	if id then
		remotes.Upgrade:FireServer(id)
	end
end

function BuildingController:TryDemolish()
	if equippedItemId ~= "hammer" then
		print("[Build] Demolish blocked — equip hammer")
		return
	end
	if not remotes then remotes = getRemotes() end
	if not remotes then return end
	local id = getLookedPieceId()
	if id then
		remotes.Demolish:FireServer(id)
	end
end

function BuildingController:TryMelee()
	if not remotes then remotes = getRemotes() end
	if not remotes then return end
	remotes.Melee:FireServer(getLookedPieceId())
end

function BuildingController:TryToggleDoor()
	if not remotes then remotes = getRemotes() end
	if not remotes or not remotes.ToggleDoor then return end
	local m = getLookedModel()
	if not m then return end
	if m:GetAttribute("PieceType") == "door_wood" or m:GetAttribute("PieceType") == "door_metal" then
		remotes.ToggleDoor:FireServer(m:GetAttribute("PieceId"))
	end
end

function BuildingController:Init()
	task.spawn(function()
		remotes = getRemotes()
	end)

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
		elseif input.KeyCode == Enum.KeyCode.R and (buildMode or deployMode) then
			if buildMode then
				self:CyclePiece()
			end
		elseif input.KeyCode == Enum.KeyCode.Q and (buildMode or deployMode) then
			self:Rotate(-1)
		elseif input.KeyCode == Enum.KeyCode.E and (buildMode or deployMode) then
			self:Rotate(1)
		elseif input.KeyCode == Enum.KeyCode.F then
			self:TryDemolish()
		elseif input.KeyCode == Enum.KeyCode.Escape then
			if deployMode then
				self:CancelDeploy()
			elseif buildMode then
				self:SetBuildMode(false)
			end
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			if buildMode or deployMode then
				self:TryPlace()
			elseif equippedItemId == "hammer" then
				self:TryUpgrade()
			elseif equippedItemId == "spear" then
				self:TryMelee()
			else
				self:TryToggleDoor()
			end
		end
	end)

	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		if not buildMode and not deployMode then return end
		acc += dt
		if acc < 0.03 then return end
		acc = 0
		updateGhost()
	end)

	print("[BuildingController] v0.4 ready")
end

BuildingController:Init()

return BuildingController
