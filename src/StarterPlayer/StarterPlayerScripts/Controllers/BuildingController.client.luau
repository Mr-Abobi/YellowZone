--!strict
--[[
	BuildingController v0.3
	B — build mode
	R — cycle piece
	Q / E — rotate 90°
	LMB — place / upgrade (hammer) / melee (spear)
	F — demolish ONLY with hammer equipped
	Edge-snap for walls (Rust-style)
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
local pieceCycle = { "foundation", "wall", "wall_doorway", "wall_window", "floor", "stairs", "floor_hatch", "wall_ladder" }
local cycleIndex = 1
local ghost: Part? = nil
local buildMode = false
local deployMode = false -- placing item from bag
local deployItemId: string? = nil
local rotationY = 0
local lastSnapPos: Vector3? = nil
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
		Equip = folder:FindFirstChild("EquipHotbar") :: RemoteEvent?,
	}
end

local remotes = nil

local function ensureGhost()
	local pieceId = currentPieceId
	if deployMode and deployItemId then
		local idef = ItemsConfig.Items[deployItemId]
		pieceId = (idef and idef.deployPiece) or deployItemId
	end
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

--[[
	Rust-style placement:
	- foundation / floor: center of cell
	- wall / doorway / window: on the EDGE of the cell (nearest edge to cursor)
	- wall_ladder: center of nearest wall face
]]
local function computeSnapCFrame(pieceId: string, hitPos: Vector3, rotY: number): CFrame
	local cell = BuildingConfig.Rules.CellSize
	local def = BuildingConfig.Pieces[pieceId]
	local snapMode = (def and def.snapMode) or "center"

	local snapX = math.floor(hitPos.X / cell + 0.5) * cell
	local snapZ = math.floor(hitPos.Z / cell + 0.5) * cell

	-- ground Y
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { ghost, player.Character }
	local down = Workspace:Raycast(Vector3.new(snapX, hitPos.Y + 60, snapZ), Vector3.new(0, -150, 0), params)
	local groundY = down and down.Position.Y or hitPos.Y

	local halfY = def and (def.size.Y / 2) or 1
	local snapY = groundY + halfY

	local rot = CFrame.Angles(0, math.rad(rotY), 0)

	if snapMode == "edge" then
		-- nearest edge of the cell relative to cursor
		local localX = hitPos.X - snapX
		local localZ = hitPos.Z - snapZ
		local edgeOffset = cell / 2 -- wall center sits on the boundary
		local ox, oz = 0, 0
		local edgeRot = rotY

		if math.abs(localX) > math.abs(localZ) then
			-- East or West edge
			if localX >= 0 then
				ox = edgeOffset
				edgeRot = 90 -- thickness along X after rot
			else
				ox = -edgeOffset
				edgeRot = 270
			end
		else
			-- North or South
			if localZ >= 0 then
				oz = edgeOffset
				edgeRot = 0
			else
				oz = -edgeOffset
				edgeRot = 180
			end
		end
		-- allow Q/E to flip which side / orientation: combine with user rotation in 90° steps
		-- user rotationY offsets the automatic edge rotation
		local finalRot = (edgeRot + rotY) % 360
		-- after user rot, keep position on that edge; re-derive offset from final facing
		-- Simpler: lock position to edge, rotation = edgeRot + user flip (0 or 180)
		local flip = (math.floor(rotY / 90 + 0.5) % 2) * 180
		finalRot = (edgeRot + flip) % 360
		snapY = groundY + halfY
		-- if standing on existing foundation, use its top
		for _, model in CollectionService:GetTagged("BuildingPiece") do
			local pt = model:GetAttribute("PieceType")
			if pt == "foundation" or pt == "floor" then
				local prim = model.PrimaryPart
				if prim then
					local d = (Vector3.new(prim.Position.X, 0, prim.Position.Z) - Vector3.new(snapX, 0, snapZ)).Magnitude
					if d < cell * 0.6 then
						snapY = prim.Position.Y + prim.Size.Y / 2 + halfY
						break
					end
				end
			end
		end
		return CFrame.new(snapX + ox, snapY, snapZ + oz) * CFrame.Angles(0, math.rad(finalRot), 0)
	elseif snapMode == "wall_face" then
		-- find nearest wall and sit on its outward face center
		local best: Model? = nil
		local bestDist = cell * 1.2
		for _, model in CollectionService:GetTagged("BuildingPiece") do
			local pt = model:GetAttribute("PieceType")
			if pt == "wall" or pt == "wall_doorway" or pt == "wall_window" then
				local prim = model.PrimaryPart
				if prim then
					local d = (prim.Position - hitPos).Magnitude
					if d < bestDist then
						bestDist = d
						best = model
					end
				end
			end
		end
		if best and best.PrimaryPart then
			local wp = best.PrimaryPart
			-- place slightly in front of wall (soft side outward)
			local look = wp.CFrame.LookVector
			local pos = wp.Position + look * (wp.Size.Z / 2 + 0.4)
			return CFrame.new(pos) * (wp.CFrame - wp.CFrame.Position)
		end
		-- fallback center
		return CFrame.new(snapX, snapY, snapZ) * rot
	elseif snapMode == "free" then
		local fx = math.floor(hitPos.X / 2 + 0.5) * 2
		local fz = math.floor(hitPos.Z / 2 + 0.5) * 2
		local fy = groundY + halfY
		return CFrame.new(fx, fy, fz) * rot
	else
		-- center (foundation, floor, stairs, hatch)
		-- raise floor/stairs onto foundation top if present
		if pieceId == "floor" or pieceId == "stairs" or pieceId == "floor_hatch" then
			for _, model in CollectionService:GetTagged("BuildingPiece") do
				local pt = model:GetAttribute("PieceType")
				if pt == "foundation" or pt == "wall" or pt == "floor" then
					local prim = model.PrimaryPart
					if prim then
						local d = (Vector3.new(prim.Position.X, 0, prim.Position.Z) - Vector3.new(snapX, 0, snapZ)).Magnitude
						if d < cell * 0.7 then
							if pt == "foundation" then
								snapY = prim.Position.Y + prim.Size.Y / 2 + halfY
							elseif pt == "wall" then
								snapY = prim.Position.Y + prim.Size.Y / 2 + halfY
							end
						end
					end
				end
			end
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

	local pieceId = currentPieceId
	if deployMode and deployItemId then
		local idef = ItemsConfig.Items[deployItemId]
		pieceId = (idef and idef.deployPiece) or deployItemId
	end

	local cf = computeSnapCFrame(pieceId, hitPos, rotationY)
	local pos = cf.Position
	if lastSnapPos and (lastSnapPos - pos).Magnitude < 0.05 then
		ghost.CFrame = cf
		return
	end
	lastSnapPos = pos
	ghost.CFrame = cf
end

function BuildingController:SetBuildMode(enabled: boolean)
	buildMode = enabled
	deployMode = false
	deployItemId = nil
	lastSnapPos = nil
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
	lastSnapPos = nil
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
	lastSnapPos = nil
	ensureGhost()
	print("[Build] Selected:", currentPieceId, "rot:", rotationY)
end

function BuildingController:Rotate(dir: number)
	rotationY = (rotationY + dir * 90) % 360
	lastSnapPos = nil
	print("[Build] Rotation:", rotationY)
end

function BuildingController:TryPlace()
	if not ghost then return end
	if not remotes then remotes = getRemotes() end
	if not remotes then
		warn("[Build] Remotes not ready")
		return
	end
	if deployMode and deployItemId then
		if remotes.Deploy then
			remotes.Deploy:FireServer(deployItemId, ghost.CFrame)
			print("[Build] Deploy:", deployItemId)
		end
		return
	end
	if not buildMode then return end
	remotes.Place:FireServer(currentPieceId, ghost.CFrame, false)
	print("[Build] Place:", currentPieceId, "rot", rotationY)
end

local function getLookedPieceId(): string?
	local unitRay = camera:ScreenPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character }
	local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 30, params)
	if not result or not result.Instance then return nil end
	local model = result.Instance:FindFirstAncestorOfClass("Model")
	if model and CollectionService:HasTag(model, "BuildingPiece") then
		return model:GetAttribute("PieceId")
	end
	return nil
end

function BuildingController:TryUpgrade()
	if not remotes then remotes = getRemotes() end
	if not remotes then return end
	local id = getLookedPieceId()
	if id then
		remotes.Upgrade:FireServer(id)
		print("[Build] Upgrade intent", id:sub(1, 8))
	end
end

function BuildingController:TryDemolish()
	-- client-side gate: only with hammer
	if equippedItemId ~= "hammer" then
		print("[Build] Demolish blocked — equip hammer (slot 2)")
		return
	end
	if not remotes then remotes = getRemotes() end
	if not remotes then return end
	local id = getLookedPieceId()
	if id then
		remotes.Demolish:FireServer(id)
		print("[Build] Demolish intent", id:sub(1, 8))
	end
end

function BuildingController:TryMelee()
	if not remotes then remotes = getRemotes() end
	if not remotes then return end
	local id = getLookedPieceId()
	remotes.Melee:FireServer(id)
	print("[Build] Melee intent", id and id:sub(1, 8) or "none", "eq=", equippedItemId)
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

	-- deploy request from inventory UI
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

	print("[BuildingController] v0.3 — B build | R piece | Q/E rot | LMB place/upgrade/spear | F demolish(hammer) | Esc cancel")
end

BuildingController:Init()

return BuildingController
