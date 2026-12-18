--!strict
--[[
	BuildingController (клиент) — preview ghost, выбор куска, отправка Intent на сервер.
	
	Управление (черновое):
	- Building Plan в руках → R цикл piece, LMB place
	- Hammer в руках → навести на piece, LMB upgrade
	- E на двери → toggle
	- E на замке → ввод кода (UI позже)
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local BuildingConfig = require(ReplicatedStorage.Shared.Config.BuildingConfig)

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local BuildingController = {}

local currentPieceId = "foundation"
local pieceCycle = { "foundation", "wall", "wall_doorway", "wall_window", "floor", "stairs" }
local cycleIndex = 1
local ghost: Part? = nil
local buildMode = false

local function ensureGhost()
	if ghost then
		ghost:Destroy()
	end
	local def = BuildingConfig.Pieces[currentPieceId]
	if not def then
		return
	end
	ghost = Instance.new("Part")
	ghost.Name = "BuildGhost"
	ghost.Size = def.size
	ghost.Anchored = true
	ghost.CanCollide = false
	ghost.Transparency = 0.5
	ghost.Color = Color3.fromRGB(80, 180, 255)
	ghost.Material = Enum.Material.ForceField
	ghost.Parent = workspace
end

local function updateGhost()
	if not ghost or not buildMode then
		return
	end
	local hit = mouse.Hit
	if not hit then
		return
	end
	-- простой snap по сетке
	local cell = BuildingConfig.Rules.CellSize
	local pos = hit.Position
	local snapped = Vector3.new(
		math.floor(pos.X / cell + 0.5) * cell,
		pos.Y + ghost.Size.Y / 2,
		math.floor(pos.Z / cell + 0.5) * cell
	)
	ghost.CFrame = CFrame.new(snapped)
end

function BuildingController:SetBuildMode(enabled: boolean)
	buildMode = enabled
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
	ensureGhost()
	print("[Build] Selected:", currentPieceId)
end

function BuildingController:TryPlace()
	if not buildMode or not ghost then
		return
	end
	-- TODO: RemoteEvent BuildingService.PlacePiece
	-- пока локальный print — сервер примет через Remote
	print("[Build] Place intent:", currentPieceId, ghost.CFrame)
	-- пример:
	-- BuildingRemotes.Place:FireServer(currentPieceId, ghost.CFrame, false)
end

function BuildingController:Init()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.B then
			self:SetBuildMode(not buildMode)
			print("[Build] Mode:", buildMode)
		elseif input.KeyCode == Enum.KeyCode.R and buildMode then
			self:CyclePiece()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 and buildMode then
			self:TryPlace()
		end
	end)

	RunService.RenderStepped:Connect(function()
		updateGhost()
	end)

	print("[BuildingController] Ready — B toggle build, R cycle piece, LMB place")
end

BuildingController:Init()

return BuildingController
