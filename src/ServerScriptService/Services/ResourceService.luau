--!strict
--[[
	ResourceService — добыча дерева / камня / руды как в Rust.
	
	- Нода имеет HP
	- Удар инструментом: урон по HP + выдача ресурса (yieldMult)
	- Hotspot = x1.5 урон по HP
	- Полное выбивание → finish bonus +20%
	- Respawn по таймеру
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local ResourceConfig = require(ReplicatedStorage.Shared.Config.ResourceConfig)

local ResourceService = {}
ResourceService.__index = ResourceService

local nodes: { [string]: any } = {}
local TAG_NODE = "ResourceNode"

local function newId(): string
	return HttpService:GenerateGUID(false)
end

-- Заглушка выдачи в инвентарь
local function giveResource(player: Player, resourceId: string, amount: number)
	-- TODO: InventoryService:AddItem(player, resourceId, amount)
	print(string.format("[Gather] %s +%d %s", player.Name, amount, resourceId))
end

function ResourceService:RegisterNode(kind: string, position: Vector3, model: Model?): string
	local def = ResourceConfig.Nodes[kind]
	if not def then
		error("Unknown node kind: " .. tostring(kind))
	end

	local id = newId()
	local state = {
		id = id,
		kind = kind,
		currentHp = def.maxHp,
		maxHp = def.maxHp,
		position = position,
		respawnAt = nil,
		hotspotIndex = 1,
		model = model,
	}
	nodes[id] = state

	if model then
		model:SetAttribute("NodeId", id)
		model:SetAttribute("NodeKind", kind)
		model:SetAttribute("HP", def.maxHp)
		model:SetAttribute("MaxHP", def.maxHp)
		CollectionService:AddTag(model, TAG_NODE)
	end

	return id
end

function ResourceService:HitNode(
	player: Player,
	nodeId: string,
	toolId: string,
	isHotspot: boolean
): (boolean, string?, number?)
	local state = nodes[nodeId]
	if not state then
		return false, "Node not found", nil
	end
	if state.currentHp <= 0 then
		return false, "Depleted", nil
	end

	local tool = ResourceConfig.Tools[toolId]
	local def = ResourceConfig.Nodes[state.kind]
	if not tool or not def then
		return false, "Bad tool/node", nil
	end

	-- дистанция
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then
		return false, "No character", nil
	end
	if (hrp.Position - state.position).Magnitude > 15 then
		return false, "Too far", nil
	end

	local baseDmg = tool.damage[state.kind] or 5
	local dmg = baseDmg
	if isHotspot then
		dmg = dmg * ResourceConfig.HotspotDamageMult
	end

	local yield = ResourceConfig.ComputeHitYield(state.kind, toolId, dmg, isHotspot)
	state.currentHp = math.max(0, state.currentHp - dmg)

	-- обновить атрибуты модели
	if state.model then
		state.model:SetAttribute("HP", state.currentHp)
	end

	giveResource(player, def.resourceId, yield)

	-- finish bonus
	if state.currentHp <= 0 then
		local bonus = ResourceConfig.ComputeFinishBonus(state.kind, toolId)
		if bonus > 0 then
			giveResource(player, def.resourceId, bonus)
		end
		-- скрыть / пометить depleted
		if state.model then
			state.model:SetAttribute("Depleted", true)
			-- можно Transparency = 1 или заменить на пень
			for _, part in state.model:GetDescendants() do
				if part:IsA("BasePart") then
					part.Transparency = 0.85
					part.CanCollide = false
				end
			end
		end
		state.respawnAt = os.clock() + def.respawnSeconds
		task.delay(def.respawnSeconds, function()
			self:RespawnNode(nodeId)
		end)
	else
		-- сдвинуть hotspot (как в Rust)
		state.hotspotIndex = (state.hotspotIndex % 4) + 1
	end

	return true, nil, yield
end

function ResourceService:RespawnNode(nodeId: string)
	local state = nodes[nodeId]
	if not state then
		return
	end
	local def = ResourceConfig.Nodes[state.kind]
	state.currentHp = def.maxHp
	state.respawnAt = nil
	state.hotspotIndex = 1
	if state.model then
		state.model:SetAttribute("HP", def.maxHp)
		state.model:SetAttribute("Depleted", false)
		for _, part in state.model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Transparency = 0
				part.CanCollide = true
			end
		end
	end
end

-- Создать тестовые ноды на карте (заглушки)
function ResourceService:SpawnDebugNodes()
	local kinds = { "Tree", "Tree", "StoneNode", "MetalNode", "SulfurNode" }
	for i, kind in kinds do
		local model = Instance.new("Model")
		model.Name = kind .. "_Debug_" .. i
		local part = Instance.new("Part")
		part.Name = "Primary"
		part.Anchored = true
		part.Size = kind == "Tree" and Vector3.new(3, 12, 3) or Vector3.new(6, 5, 6)
		part.Position = Vector3.new(i * 20, part.Size.Y / 2, 0)
		part.Color = kind == "Tree" and Color3.fromRGB(60, 100, 40)
			or kind == "StoneNode" and Color3.fromRGB(130, 130, 130)
			or kind == "MetalNode" and Color3.fromRGB(140, 100, 70)
			or Color3.fromRGB(200, 200, 80)
		part.Parent = model
		model.PrimaryPart = part
		model.Parent = workspace
		self:RegisterNode(kind, part.Position, model)
	end
	print("[ResourceService] Spawned debug nodes")
end

function ResourceService:Init()
	print("[ResourceService] Ready (Rust-style gather)")
	-- self:SpawnDebugNodes() -- раскомментировать для теста
end

return ResourceService
