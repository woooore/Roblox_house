--[[
	HouseService: 집 단계(HouseStage)에 맞춰 건물을 짓고, 표지판에서 확장을 판매.

	- 0단계: 공터 + 개집
	- 1단계~: 벽 + 지붕 + 앞쪽(마트 방향)에 문 구멍
	- 집 앞 표지판에서 E키 꾹 → 다음 단계로 확장 (집주인만 보임)
	- 단계·가격·경비 종류는 src/shared/HouseStages.luau
	- 집 꾸미기(스킨): 벽·지붕·바닥 색 + 벽 스티커 (src/shared/HouseSkins.luau)
	  클라이언트 🎨 꾸미기 화면 → Decorate 리모트 → 서버가 권한(게임패스) 확인 후 저장·적용
	  집을 확장하면 벽 위치가 바뀌니까 스티커는 떼어짐 (색은 유지)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)
local HouseSkins = require(ReplicatedStorage.Shared.HouseSkins)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)

local HouseService = {}

local DOOR_WIDTH = 8
local DOOR_HEIGHT = 7.5
local WALL_THICKNESS = 1
local HOUSE_OFFSET_Z = 4 -- 집 건물을 집터 중앙보다 살짝 뒤로 (앞마당)

local notify: (player: Player, message: string, kind: string?) -> () = function() end
local applyLook: (folder: Instance, plot: PlotService.Plot) -> ()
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

local function getLook(player: Player): { [string]: any }?
	local data = DataService.get(player)
	if not data then
		return nil
	end
	if type(data.HouseLook) ~= "table" then
		data.HouseLook = { wall = "", roof = "", floor = "", stickers = {} }
	end
	data.HouseLook.stickers = data.HouseLook.stickers or {}
	return data.HouseLook
end

local function paint(part: BasePart, option: HouseSkins.ColorOption?)
	if option and option.id ~= "" then
		part.Color = option.color
		if option.material then
			part.Material = option.material
		end
	end
end

-- 스티커 하나: 벽에 붙은 얇은 투명 판 + 이모지
local function buildSticker(parent: Instance, plot: PlotService.Plot, entry: { [string]: any })
	local sticker = HouseSkins.findSticker(entry.id)
	if not sticker or type(entry.p) ~= "table" or type(entry.n) ~= "table" then
		return
	end
	local localPos = Vector3.new(entry.p[1], entry.p[2], entry.p[3])
	local localNormal = Vector3.new(entry.n[1], entry.n[2], entry.n[3])
	if localNormal.Magnitude < 0.5 then
		return
	end
	local position = plot.cframe:PointToWorldSpace(localPos)
	local normal = plot.cframe:VectorToWorldSpace(localNormal).Unit
	local up = if math.abs(normal.Y) > 0.9 then Vector3.new(0, 0, 1) else Vector3.new(0, 1, 0)

	local part = makePart({
		Name = "Sticker",
		Size = Vector3.new(4, 4, 0.05),
		-- 앞면(-Z 로컬)이 벽 바깥(normal)을 보도록
		CFrame = CFrame.lookAt(position + normal * 0.06, position + normal * 2, up),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(100, 100)
	gui.LightInfluence = 0.3
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = sticker.emoji
	label.Parent = gui
end

-- 저장된 꾸미기(색·스티커)를 지어진 건물에 입힘
applyLook = function(folder: Instance, plot: PlotService.Plot)
	local look = plot.owner and getLook(plot.owner)
	if not look then
		return
	end
	local wallOption = HouseSkins.findOption("wall", look.wall or "")
	local roofOption = HouseSkins.findOption("roof", look.roof or "")
	local floorOption = HouseSkins.findOption("floor", look.floor or "")
	for _, part in ipairs(folder:GetChildren()) do
		if part:IsA("BasePart") then
			if part.Name == "Wall" then
				paint(part, wallOption)
			elseif part.Name == "Roof" or part.Name == "Porch" or part.Name == "FloorBand" then
				paint(part, roofOption)
			elseif part.Name == "HouseFloor" then
				paint(part, floorOption)
			end
		end
	end
	for _, entry in ipairs(look.stickers) do
		buildSticker(folder, plot, entry)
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
		applyLook(folder, plot)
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
	local look = getLook(player)
	local hadStickers = look ~= nil and #look.stickers > 0
	if look then
		look.stickers = {} -- 벽 위치가 바뀌어서 스티커는 떼어냄
	end
	HouseService.build(plot)
	if hadStickers then
		notify(player, "집이 커져서 스티커가 떼어졌어요. 🎨 꾸미기에서 다시 붙여주세요", "info")
	end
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

local function onDecorate(player: Player, action: any, a: any, b: any, c: any)
	local plot = PlotService.getPlotOf(player)
	local look = getLook(player)
	if not plot or not look or type(action) ~= "string" then
		return
	end
	if getStage(plot) < HouseSkins.MIN_STAGE then
		notify(player, "꾸미기는 오두막부터 할 수 있어요. 먼저 집을 확장하세요!", "fail")
		return
	end

	if action == "color" then
		-- a = "wall" | "roof" | "floor", b = 옵션 id
		if type(a) ~= "string" or type(b) ~= "string" then
			return
		end
		local option = HouseSkins.findOption(a, b)
		if not option then
			return
		end
		if not HouseSkins.canUse(player, option.pass) then
			notify(player, "🔒 게임패스가 필요한 스킨이에요 (🛒 상점)", "fail")
			return
		end
		look[a] = b
		HouseService.build(plot)
	elseif action == "sticker" then
		-- a = 스티커 id, b = 붙일 벽 파트, c = { 위치, 바깥 방향 }
		if type(a) ~= "string" or typeof(b) ~= "Instance" or type(c) ~= "table" then
			return
		end
		local sticker = HouseSkins.findSticker(a)
		local position, normal = c[1], c[2]
		if not sticker or typeof(position) ~= "Vector3" or typeof(normal) ~= "Vector3" then
			return
		end
		if not HouseSkins.canUse(player, sticker.pass) then
			notify(player, "🔒 게임패스가 필요한 스티커예요 (🛒 상점)", "fail")
			return
		end
		local house = plot.model:FindFirstChild("House")
		if not house or not b:IsA("BasePart") or b.Name ~= "Wall" or not b:IsDescendantOf(house) then
			notify(player, "내 집 벽에만 붙일 수 있어요", "fail")
			return
		end
		-- 그 벽 근처가 맞는지 (조작 방지)
		local localHit = b.CFrame:PointToObjectSpace(position)
		local halfSize = b.Size / 2 + Vector3.new(1, 1, 1)
		if math.abs(localHit.X) > halfSize.X or math.abs(localHit.Y) > halfSize.Y or math.abs(localHit.Z) > halfSize.Z then
			return
		end
		if #look.stickers >= HouseSkins.MAX_STICKERS then
			notify(player, string.format("스티커는 %d개까지 붙일 수 있어요", HouseSkins.MAX_STICKERS), "fail")
			return
		end
		local p = plot.cframe:PointToObjectSpace(position)
		local n = plot.cframe:VectorToObjectSpace(normal.Unit)
		local round = function(v: number): number
			return math.floor(v * 100 + 0.5) / 100
		end
		table.insert(look.stickers, {
			id = a,
			p = { round(p.X), round(p.Y), round(p.Z) },
			n = { round(n.X), round(n.Y), round(n.Z) },
		})
		HouseService.build(plot)
	elseif action == "undoSticker" then
		if #look.stickers > 0 then
			table.remove(look.stickers)
			HouseService.build(plot)
		end
	elseif action == "clearStickers" then
		look.stickers = {}
		HouseService.build(plot)
	end
end

function HouseService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), decorateRemote: RemoteEvent)
	notify = notifyFn
	decorateRemote.OnServerEvent:Connect(onDecorate)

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
