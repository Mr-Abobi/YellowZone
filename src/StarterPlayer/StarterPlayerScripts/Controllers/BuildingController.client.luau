--!strict
--[[
	BuildingController v0.5 — socket snap + stability ghost (green/red)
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
local ghost: Part? = nil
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

local function ensureGhost()
	local pieceId = resolvePieceId()
	local def = BuildingConfig.Pieces[pieceId]
	if not def then return end
	if ghost and ghost.Parent then
		ghost.Size = def.size
		return
	end
	if ghost then ghost:Destroy() end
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

	stabilityLabel = Instance.new("BillboardGui")
	stabilityLabel.Size = UDim2.fromOffset(80, 24)
	stabilityLabel.StudsOffset = Vector3.new(0, def.size.Y / 2 + 1.5, 0)
	stabilityLabel.AlwaysOnTop = true
	stabilityLabel.Parent = ghost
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

local function updateGhost()
	if not ghost then return end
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
	local candidates = SocketMath.FindCandidates(pieceId, hitPos, map, nil)
	local best, ok = SocketMath.PickBest(candidates, hitPos)

	-- Ground Y fix for foundations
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

	-- Free deploy Y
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
			-- allow Q/E flip for walls/floors
			cf = CFrame.new(cf.Position) * CFrame.Angles(0, math.rad(rotationY), 0) * (cf - cf.Position)
		end
		ghost.CFrame = cf
		canPlace = ok
		ghost.Color = if ok then Color3.fromRGB(80, 200, 120) else Color3.fromRGB(220, 60, 60)
		lastHit = best
		if stabilityLabel then
			local lab = stabilityLabel:FindFirstChild("Stab") :: TextLabel?
			if lab then
				lab.Text = string.format("%d%%", math.floor(best.stability * 100 + 0.5))
				lab.TextColor3 = if ok then Color3.fromRGB(180, 255, 180) else Color3.fromRGB(255, 120, 120)
			end
		end
	else
		ghost.CFrame = CFrame.new(hitPos + Vector3.new(0, 2, 0))
		canPlace = false
		ghost.Color = Color3.fromRGB(220, 60, 60)
		lastHit = nil
	end
end

function BuildingController:SetBuildMode(enabled: boolean)
	buildMode = enabled
	deployMode = false
	deployItemId = nil
	if enabled then
		ensureGhost()
	elseif ghost then
		ghost:Destroy()
		ghost = nil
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
	if ghost then ghost:Destroy() ghost = nil end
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
	if not ghost or not canPlace then
		print("[Build] Cannot place (red / no socket)")
		return
	end
	if not remotes then remotes = getRemotes() end
	if not remotes then return end
	if deployMode and deployItemId then
		if remotes.Deploy then
			remotes.Deploy:FireServer(deployItemId, ghost.CFrame)
		end
		return
	end
	if not buildMode then return end
	remotes.Place:FireServer(currentPieceId, ghost.CFrame, false)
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
		elseif input.KeyCode == Enum.KeyCode.R and buildMode then
			self:CyclePiece()
		elseif input.KeyCode == Enum.KeyCode.Q and (buildMode or deployMode) then
			self:Rotate(-1)
		elseif input.KeyCode == Enum.KeyCode.E and (buildMode or deployMode) then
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

	print("[BuildingController] v0.5 sockets+stability")
end

BuildingController:Init()
return BuildingController
