--[[
	CrownEvent: 👑 왕관 뺏기 (EventService 가 시작·끝냄).

	- 길 한가운데 왕관이 하나 놓임. 가까이 가면 머리에 씀
	- 쓰고 있는 동안 초당 레벨 × Config.CROWN_PER_LEVEL 코인. 대신 조금 느려짐
	- 다른 사람이 몸으로 부딪히면 그 사람이 왕관을 가져감 (가져간 직후 3초는 안전)
	- 가구에 숨거나, 쓰러지거나, 나가면 그 자리에 떨어짐
	- 끝날 때 가장 오래 쓴 사람이 우승 → 한정 가구를 집 마당에 놓아 줌

	Attribute: Workspace.CrownHolder (쓰고 있는 사람 이름), CrownHolderId / player.CrownSeconds
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local DataService = require(script.Parent.DataService)
local FurnitureService = require(script.Parent.FurnitureService)
local PlotService = require(script.Parent.PlotService)

local CrownEvent = {}

local GRAB_DISTANCE = 5
local SAFE_SECONDS = 3
local RETURN_SECONDS = 40 -- 아무도 안 주우면 처음 자리로
local MIN_WIN_SECONDS = 10
local PRIZE = "champion_crown"
local GOLD = Color3.fromRGB(255, 205, 60)
local START = Vector3.new(MapLayout.ROADS[2].x, 2.5, MapLayout.ROADS[2].z) -- 남쪽 길 한가운데

local notify: (player: Player, message: string, kind: string?) -> () = function() end
local crown: Model? = nil
local holder: Player? = nil
local seconds: { [Player]: number } = {}
local lastPosition = START
local safeUntil = 0
local droppedAt = 0
local payTimer = 0

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function buildCrown(): Model
	local model = Instance.new("Model")
	model.Name = "EventCrown"
	local function part(size: Vector3, offset: Vector3, color: Color3): Part
		local p = Instance.new("Part")
		p.Size = size
		p.CFrame = CFrame.new(offset)
		p.Color = color
		p.Material = Enum.Material.Neon
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.Anchored = true
		p.Parent = model
		return p
	end
	local base = part(Vector3.new(1.9, 0.5, 1.9), Vector3.zero, GOLD)
	base.Name = "Base"
	model.PrimaryPart = base
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		local spike = part(Vector3.new(0.3, 0.9, 0.3), Vector3.new(math.cos(angle) * 0.85, 0.6, math.sin(angle) * 0.85), if i % 2 == 0 then GOLD else Color3.fromRGB(255, 70, 90))
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = base
		weld.Part1 = spike
		weld.Parent = spike
	end
	local light = Instance.new("PointLight")
	light.Color = GOLD
	light.Range = 16
	light.Brightness = 2
	light.Parent = base

	-- 멀리서도, 벽 너머로도 보이는 표시
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(44, 44)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.AlwaysOnTop = true
	gui.Parent = base
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Text = "👑"
	label.Parent = gui

	model.Parent = Workspace
	return model
end

local function setAnchored(model: Model, anchored: boolean)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = anchored
		end
	end
end

local function unweld(model: Model)
	local weld = (model.PrimaryPart :: BasePart):FindFirstChild("HeadWeld")
	if weld then
		weld:Destroy()
	end
end

local function clearHolder()
	if holder and holder.Parent then
		holder:SetAttribute("CrownSpeed", nil)
	end
	holder = nil
	Workspace:SetAttribute("CrownHolder", nil)
	Workspace:SetAttribute("CrownHolderId", nil)
end

local function placeAt(position: Vector3)
	clearHolder()
	local model = crown
	if model then
		unweld(model)
		setAnchored(model, true)
		model:PivotTo(CFrame.new(position))
		lastPosition = position
		droppedAt = os.clock()
	end
end

local function wear(player: Player)
	local model = crown
	local head = player.Character and player.Character:FindFirstChild("Head") :: BasePart?
	if not model or not head then
		return
	end
	local previous = holder
	clearHolder()
	unweld(model)
	model:PivotTo(head.CFrame * CFrame.new(0, head.Size.Y / 2 + 0.5, 0))
	local weld = Instance.new("WeldConstraint")
	weld.Name = "HeadWeld"
	weld.Part0 = head
	weld.Part1 = model.PrimaryPart
	weld.Parent = model.PrimaryPart
	setAnchored(model, false)

	holder = player
	safeUntil = os.clock() + SAFE_SECONDS
	player:SetAttribute("CrownSpeed", Config.CROWN_SPEED)
	Workspace:SetAttribute("CrownHolder", player.DisplayName)
	Workspace:SetAttribute("CrownHolderId", player.UserId)
	notify(player, "👑 왕관을 썼어요! 부딪히면 뺏기니까 도망치세요!", "level")
	if previous then
		notify(previous, string.format("👑 %s님에게 왕관을 뺏겼어요! 부딪혀서 되찾으세요!", player.DisplayName), "fail")
	end
end

local function findGrabber(position: Vector3): Player?
	local best: Player? = nil
	local bestDistance = GRAB_DISTANCE
	for _, player in ipairs(Players:GetPlayers()) do
		if player ~= holder and player:GetAttribute("DataLoaded") and not player:GetAttribute("Hidden") then
			local root = getRoot(player)
			local distance = if root then (root.Position - position).Magnitude else math.huge
			if distance <= bestDistance then
				best = player
				bestDistance = distance
			end
		end
	end
	return best
end

function CrownEvent.start()
	seconds = {}
	payTimer = 0
	for _, player in ipairs(Players:GetPlayers()) do
		player:SetAttribute("CrownSeconds", nil)
	end
	crown = buildCrown()
	placeAt(START)
end

-- 0.1초마다
function CrownEvent.step(dt: number)
	if not crown or not crown.Parent or not crown.PrimaryPart then
		clearHolder()
		crown = buildCrown() -- 맵 밖으로 떨어져서 사라졌으면 새로
		placeAt(START)
		return
	end
	local wearing = holder
	if wearing then
		local root = if wearing.Parent then getRoot(wearing) else nil
		if not root or wearing:GetAttribute("Hidden") then
			-- 바닥 높이로 (2·3층이나 공중에서 떨어져도 주울 수 있게)
			placeAt(Vector3.new(lastPosition.X, START.Y, lastPosition.Z))
			return
		end
		lastPosition = root.Position
		if os.clock() >= safeUntil then
			local thief = findGrabber(root.Position)
			if thief then
				wear(thief)
				return
			end
		end
		payTimer += dt
		if payTimer >= 1 then
			payTimer -= 1
			seconds[wearing] = (seconds[wearing] or 0) + 1
			wearing:SetAttribute("CrownSeconds", seconds[wearing])
			DataService.addMoney(wearing, (wearing:GetAttribute("Level") or 1) * Config.CROWN_PER_LEVEL)
		end
	else
		local player = findGrabber(lastPosition)
		if player then
			wear(player)
		elseif lastPosition ~= START and os.clock() - droppedAt > RETURN_SECONDS then
			placeAt(START)
		end
	end
end

function CrownEvent.stop()
	clearHolder()
	if crown then
		crown:Destroy()
		crown = nil
	end
	local winner: Player? = nil
	local best = MIN_WIN_SECONDS - 1
	for player, count in pairs(seconds) do
		if player.Parent and count > best then
			winner = player
			best = count
		end
	end
	seconds = {}
	if not winner then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		notify(player, string.format("👑 우승은 %s님! 왕관을 %d초 동안 지켰어요!", winner.DisplayName, best), "level")
	end
	local plot = PlotService.getPlotOf(winner)
	if plot and FurnitureService.spawnPlaced(winner, plot, { id = PRIZE, x = -10, z = -Config.PLOT_SIZE / 2 + 5, r = 0 }) then
		notify(winner, "🎁 한정 가구 챔피언 왕관을 앞마당에 놓아뒀어요!", "success")
	end
end

function CrownEvent.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn
end

return CrownEvent
