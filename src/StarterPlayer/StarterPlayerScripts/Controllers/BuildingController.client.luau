--!strict
--[[
	BuildingController v0.2
	B — build mode
	R — cycle piece
	Q / E — rotate 90° (угол запоминается)
	LMB — place (build mode) / upgrade (hammer) / melee (spear)
	F — demolish (hammer, наведён на piece)
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)

local player = Players.LocalPlayer
local mouse = player:GetMouse()
local camera = Workspace.CurrentCamera

local BuildingController = {}

local currentPieceId = "foundation"
local pieceCycle = { "foundation", "wall", "wall_doorway", "wall_window", "floor", "stairs" }
local cycleIndex = 1
local ghost: Part? = nil
local buildMode = false
local rotationY = 0 -- degrees, 0/90/180/270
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
		Equip = folder:FindFirstChild("EquipHotbar") :: RemoteEvent?,
	}
end

local remotes = nil

local function ensureGhost()
	if ghost and ghost.Parent then
		local def = BuildingConfig.Pieces[currentPieceId]
		if def then
			ghost.Size = def.size
		end
		return
	end
	if ghost then
		ghost:Destroy()
	end
	local def = BuildingConfig.Pieces[currentPieceId]
	if not def then return end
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

-- Стабильный ghost: raycast вниз раз на cell, Y фиксируется, не дёргается от mouse.Hit каждый кадр
local function updateGhost()
	if not ghost or not buildMode then return end

	local unitRay = camera:ScreenPointToRay(mouse.X, mouse.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = { ghost, player.Character }
	params.FilterDescendantsInstances = exclude

	local result = Workspace:Raycast(unitRay.Origin, unitRay.Direction * 200, params)
	local hitPos = result and result.Position or (unitRay.Origin + unitRay.Direction * 40)

	local cell = BuildingConfig.Rules.CellSize
	local snapX = math.floor(hitPos.X / cell + 0.5) * cell
	local snapZ = math.floor(hitPos.Z / cell + 0.5) * cell

	-- Y: от поверхности + половина высоты куска (стабильно)
	local groundY = hitPos.Y
	-- дополнительный ray вниз для ровной высоты
	local down = Workspace:Raycast(Vector3.new(snapX, hitPos.Y + 50, snapZ), Vector3.new(0, -120, 0), params)
	if down then
		groundY = down.Position.Y
	end

	local def = BuildingConfig.Pieces[currentPieceId]
	local halfY = def and (def.size.Y / 2) or 1
	local snapY = groundY + halfY

	local snapped = Vector3.new(snapX, snapY, snapZ)

	-- не обновлять CFrame если snap-позиция та же (убирает микро-дрожь)
	if lastSnapPos and (lastSnapPos - snapped).Magnitude < 0.05 then
		-- только ротацию можно обновить
		ghost.CFrame = CFrame.new(snapped) * CFrame.Angles(0, math.rad(rotationY), 0)
		return
	end
	lastSnapPos = snapped
	ghost.CFrame = CFrame.new(snapped) * CFrame.Angles(0, math.rad(rotationY), 0)
end

function BuildingController:SetBuildMode(enabled: boolean)
	buildMode = enabled
	lastSnapPos = nil
	if enabled then
		ensureGhost()
	elseif ghost then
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
	if not buildMode or not ghost then return end
	if not remotes then remotes = getRemotes() end
	if not remotes then
		warn("[Build] Remotes not ready")
		return
	end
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
end

function BuildingController:Init()
	task.spawn(function()
		remotes = getRemotes()
	end)

	-- слушаем экипировку из инвентаря
	local equipBind = ReplicatedStorage:FindFirstChild("EquippedItemChanged")
	if not equipBind then
		equipBind = Instance.new("BindableEvent")
		equipBind.Name = "EquippedItemChanged"
		equipBind.Parent = ReplicatedStorage
	end
	equipBind.Event:Connect(function(itemId: string?)
		equippedItemId = itemId
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end

		if input.KeyCode == Enum.KeyCode.B then
			self:SetBuildMode(not buildMode)
			print("[Build] Mode:", buildMode)
		elseif input.KeyCode == Enum.KeyCode.R and buildMode then
			self:CyclePiece()
		elseif input.KeyCode == Enum.KeyCode.Q and buildMode then
			self:Rotate(-1)
		elseif input.KeyCode == Enum.KeyCode.E and buildMode then
			self:Rotate(1)
		elseif input.KeyCode == Enum.KeyCode.F then
			-- demolish если hammer (или всегда в build-тесте)
			self:TryDemolish()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			if buildMode then
				self:TryPlace()
			elseif equippedItemId == "hammer" then
				self:TryUpgrade()
			elseif equippedItemId == "spear" then
				self:TryMelee()
			else
				-- fallback: если не знаем экип — попробуем melee/upgrade по контексту
				local id = getLookedPieceId()
				if id and equippedItemId == nil then
					-- ничего
				end
			end
		end
	end)

	-- throttle ghost update ~30fps вместо каждого RenderStepped кадра с full recalc
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		if not buildMode then return end
		acc += dt
		if acc < 0.03 then return end
		acc = 0
		updateGhost()
	end)

	print("[BuildingController] v0.2 — B build | R piece | Q/E rotate | LMB place/upgrade/spear | F demolish")
end

BuildingController:Init()

return BuildingController
