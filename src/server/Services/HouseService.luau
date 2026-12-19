--[[
	HouseService: 집 단계(HouseStage)에 맞춰 건물을 짓고, 표지판에서 확장을 판매.

	- 0단계: 공터 + 개집
	- 1단계~: 벽 + 지붕 + 앞쪽(마트 방향)에 문 구멍
	- 집 앞 표지판에서 E키 꾹 → 다음 단계로 확장 (집주인만 보임)
	- 단계·가격·경비 종류는 src/shared/HouseStages.luau
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)

local HouseService = {}

local DOOR_WIDTH = 8
local DOOR_HEIGHT = 7.5
local WALL_THICKNESS = 1
local HOUSE_OFFSET_Z = 4 -- 집 건물을 집터 중앙보다 살짝 뒤로 (앞마당)

local notify: (player: Player, message: string, kind: string?) -> () = function() end
local stageChangedHandlers: { (plot: PlotService.Plot, stage: number) -> () } = {}

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	return part
end

local function buildDogHouse(parent: Instance, base: CFrame)
	local model = Instance.new("Model")
	model.Name = "DogHouse"
	makePart({
		Name = "Body",
		Size = Vector3.new(6, 5, 6),
		CFrame = base * CFrame.new(0, 2.5, 0),
		Color = Color3.fromRGB(150, 100, 60),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "Roof",
		Size = Vector3.new(7.5, 1, 7.5),
		CFrame = base * CFrame.new(0, 5.5, 0),
		Color = Color3.fromRGB(170, 50, 50),
		Parent = model,
	})
	makePart({
		Name = "Door",
		Size = Vector3.new(2.5, 3, 0.2),
		CFrame = base * CFrame.new(0, 1.5, -3),
		Color = Color3.fromRGB(20, 20, 20),
		CanCollide = false,
		Parent = model,
	})
	model.Parent = parent
end

local function wall(parent: Instance, houseCf: CFrame, stage: HouseStages.Stage, size: Vector3, offset: Vector3)
	makePart({
		Name = "Wall",
		Size = size,
		CFrame = houseCf * CFrame.new(offset),
		Color = stage.wallColor,
		Material = stage.wallMaterial,
		Parent = parent,
	})
end

local function window(parent: Instance, houseCf: CFrame, size: Vector3, offset: Vector3)
	makePart({
		Name = "Window",
		Size = size,
		CFrame = houseCf * CFrame.new(offset),
		Color = Color3.fromRGB(170, 210, 240),
		Material = Enum.Material.Glass,
		Transparency = 0.3,
		CanCollide = false,
		Parent = parent,
	})
end

local function buildBuilding(parent: Instance, plot: PlotService.Plot, stageNumber: number)
	local stage = HouseStages.get(stageNumber)
	local w, d, h = stage.width, stage.depth, stage.height
	local houseCf = plot.cframe * CFrame.new(0, 0, HOUSE_OFFSET_Z)
	local t = WALL_THICKNESS

	-- 바닥
	makePart({
		Name = "HouseFloor",
		Size = Vector3.new(w, 0.1, d),
		CFrame = houseCf * CFrame.new(0, 0.05, 0),
		Color = Color3.fromRGB(205, 170, 125),
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = parent,
	})

	-- 뒤, 왼쪽, 오른쪽 벽
	wall(parent, houseCf, stage, Vector3.new(w, h, t), Vector3.new(0, h / 2, d / 2))
	wall(parent, houseCf, stage, Vector3.new(t, h, d), Vector3.new(-w / 2, h / 2, 0))
	wall(parent, houseCf, stage, Vector3.new(t, h, d), Vector3.new(w / 2, h / 2, 0))

	-- 앞 벽 (가운데 문 구멍)
	local sideWidth = (w - DOOR_WIDTH) / 2
	wall(parent, houseCf, stage, Vector3.new(sideWidth, h, t), Vector3.new(-(DOOR_WIDTH / 2 + sideWidth / 2), h / 2, -d / 2))
	wall(parent, houseCf, stage, Vector3.new(sideWidth, h, t), Vector3.new(DOOR_WIDTH / 2 + sideWidth / 2, h / 2, -d / 2))
	wall(parent, houseCf, stage, Vector3.new(DOOR_WIDTH, h - DOOR_HEIGHT, t), Vector3.new(0, DOOR_HEIGHT + (h - DOOR_HEIGHT) / 2, -d / 2))

	-- 지붕
	makePart({
		Name = "Roof",
		Size = Vector3.new(w + 2, 1, d + 2),
		CFrame = houseCf * CFrame.new(0, h + 0.5, 0),
		Color = stage.roofColor,
		Parent = parent,
	})

	-- 창문 (원룸부터). 2층 이상은 위아래 두 줄
	if stageNumber >= 2 then
		local rows = if h >= 16 then { h * 0.3, h * 0.75 } else { h * 0.55 }
		for _, y in ipairs(rows) do
			window(parent, houseCf, Vector3.new(0.3, 3, 5), Vector3.new(-w / 2 - 0.4, y, 0))
			window(parent, houseCf, Vector3.new(0.3, 3, 5), Vector3.new(w / 2 + 0.4, y, 0))
			window(parent, houseCf, Vector3.new(5, 3, 0.3), Vector3.new(-w / 4, y, -d / 2 - 0.4))
			window(parent, houseCf, Vector3.new(5, 3, 0.3), Vector3.new(w / 4, y, -d / 2 - 0.4))
		end
	end

	-- 2층 주택: 가운데 띠 (2층처럼 보이게)
	if stageNumber == 3 then
		makePart({
			Name = "FloorBand",
			Size = Vector3.new(w + 0.6, 0.8, d + 0.6),
			CFrame = houseCf * CFrame.new(0, h / 2, 0),
			Color = stage.roofColor,
			CanCollide = false,
			Parent = parent,
		})
	end

	-- 저택: 현관 기둥
	if stageNumber >= 4 then
		for _, x in ipairs({ -DOOR_WIDTH / 2 - 1.5, DOOR_WIDTH / 2 + 1.5 }) do
			makePart({
				Name = "Pillar",
				Size = Vector3.new(1.6, h, 1.6),
				CFrame = houseCf * CFrame.new(x, h / 2, -d / 2 - 2),
				Color = Color3.fromRGB(250, 250, 245),
				Material = Enum.Material.Marble,
				Parent = parent,
			})
		end
		makePart({
			Name = "Porch",
			Size = Vector3.new(DOOR_WIDTH + 6, 1, 5),
			CFrame = houseCf * CFrame.new(0, h + 0.5, -d / 2 - 2),
			Color = stage.roofColor,
			Parent = parent,
		})
	end
end

local function getStage(plot: PlotService.Plot): number
	local owner = plot.owner
	local data = owner and DataService.get(owner)
	return if data then math.clamp(data.HouseStage or 0, 0, HouseStages.MAX) else 0
end

local function updateSign(plot: PlotService.Plot)
	local stageNumber = getStage(plot)
	local stage = HouseStages.get(stageNumber)
	local label = plot.model:FindFirstChild("OwnerLabel", true) :: TextLabel?
	if label and plot.owner then
		label.Text = string.format("%s의 %s", plot.owner.DisplayName, stage.name)
	end

	local sign = plot.model:FindFirstChild("Sign")
	local prompt = sign and sign:FindFirstChild("UpgradePrompt") :: ProximityPrompt?
	if prompt then
		if stageNumber >= HouseStages.MAX then
			prompt.ObjectText = "최대 단계예요"
			plot.model:SetAttribute("MaxStage", true)
		else
			local nextStage = HouseStages.get(stageNumber + 1)
			prompt.ObjectText = string.format("→ %s · %s %s", nextStage.name, Util.formatNumber(nextStage.price), Config.CURRENCY_NAME)
			plot.model:SetAttribute("MaxStage", nil)
		end
	end
	plot.model:SetAttribute("HouseStage", stageNumber)
end

-- 집터의 건물을 현재 단계에 맞게 다시 지음
function HouseService.build(plot: PlotService.Plot)
	local old = plot.model:FindFirstChild("House")
	if old then
		old:Destroy()
	end
	if not plot.owner then
		updateSign(plot)
		return
	end

	local stageNumber = getStage(plot)
	local folder = Instance.new("Model")
	folder.Name = "House"
	if stageNumber == 0 then
		local half = Config.PLOT_SIZE / 2
		buildDogHouse(folder, plot.cframe * CFrame.new(half - 10, 0, half - 10))
	else
		buildBuilding(folder, plot, stageNumber)
	end
	folder.Parent = plot.model

	updateSign(plot)
	for _, handler in ipairs(stageChangedHandlers) do
		task.spawn(handler, plot, stageNumber)
	end
end

function HouseService.clear(plot: PlotService.Plot)
	local old = plot.model:FindFirstChild("House")
	if old then
		old:Destroy()
	end
	plot.model:SetAttribute("HouseStage", nil)
	plot.model:SetAttribute("MaxStage", nil)
	for _, handler in ipairs(stageChangedHandlers) do
		task.spawn(handler, plot, -1)
	end
end

function HouseService.getStage(plot: PlotService.Plot): number
	return getStage(plot)
end

-- 집 단계가 바뀔 때 (지어질 때 / 치워질 때 = -1)
function HouseService.onStageChanged(handler: (plot: PlotService.Plot, stage: number) -> ())
	table.insert(stageChangedHandlers, handler)
end

local function upgrade(player: Player, plot: PlotService.Plot)
	if plot.owner ~= player then
		return
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	local current = getStage(plot)
	if current >= HouseStages.MAX then
		notify(player, "이미 최고 단계 집이에요!", "info")
		return
	end
	local nextNumber = current + 1
	local nextStage = HouseStages.get(nextNumber)
	if not DataService.trySpend(player, nextStage.price) then
		local money = player:GetAttribute("Money") or 0
		notify(player, string.format("%s이(가) %s 부족해요", Config.CURRENCY_NAME, Util.formatNumber(nextStage.price - money)), "fail")
		return
	end

	data.HouseStage = nextNumber
	player:SetAttribute("HouseStage", nextNumber)
	HouseService.build(plot)
	local xp = Config.upgradeXp(nextStage.price)
	local levels = DataService.addXp(player, xp)
	notify(player, string.format("🏠 %s(으)로 확장했어요! (+%s XP)", nextStage.name, Util.formatNumber(xp)), "level")
	if levels > 0 then
		notify(player, "레벨 업! Lv." .. tostring(player:GetAttribute("Level")), "level")
	end

	-- 새로 생긴 경비 안내
	local before = HouseStages.get(current).security
	for _, security in ipairs(nextStage.security) do
		if not table.find(before, security) then
			notify(player, HouseStages.SECURITY_NAMES[security] .. " 설치됨!", "success")
		end
	end
end

function HouseService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn

	for _, plot in ipairs(PlotService.getAll()) do
		local sign = plot.model:FindFirstChild("Sign")
		if sign then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "UpgradePrompt"
			prompt.ActionText = "집 확장"
			prompt.ObjectText = ""
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.HoldDuration = 1
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt:SetAttribute("Role", "upgrade")
			prompt.Parent = sign
			prompt.Triggered:Connect(function(player)
				upgrade(player, plot)
			end)
		end
	end
end

return HouseService
