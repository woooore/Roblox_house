--[[
	EventScene: 🎉 이벤트가 열려 있는 동안 마을을 이벤트처럼 꾸밈 (내 화면에서만 만들어서 서버가 안 무거워짐).

	- 시작 10초 전부터 화면에 숫자를 세고, 시작하면 커다란 안내와 짧은 효과음
	- 네 길 가운데 풍선 아치 + 이벤트 이름 현수막, 길가 풍선, 하늘을 도는 조명, 흩날리는 종이·반짝이
	- 이벤트마다 색과 볼거리가 다름 (THEMES)
	  · 👑 crown    : 금색·빨강, 왕관 자리에 빨간 카펫, 왕관이 있는 곳에 하늘까지 닿는 금빛 기둥
	  · 🌟 golden   : 황금빛 마을, 마트 위에서 도는 커다란 금화
	  · 🛸 ufo      : 초록·보라, 마을 위를 도는 UFO 들
	  · 🌙 blackout : 밤하늘에 불 켜진 등불 풍선, 떠다니는 빛
	- 이벤트가 끝나면 전부 치움. 일정은 src/shared/Events.luau
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Events = require(ReplicatedStorage.Shared.Events)
local FurnitureBuilder = require(ReplicatedStorage.Shared.FurnitureBuilder)
local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local SeasonClient = require(script.Parent.SeasonClient)

local player = Players.LocalPlayer

local EventScene = {}

local RGB = Color3.fromRGB
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- 원기둥 세우기
local COUNTDOWN = 10
local INTRO_SECONDS = 5
local CONFETTI = "rbxasset://textures/particles/SquareParticle.png"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SOFT_DOT = "rbxasset://textures/particles/smoke_main.dds"

type Theme = {
	colors: { Color3 }, -- 풍선·종이 색
	banner: Color3, -- 현수막과 화면 안내의 바탕색
	tint: Color3, -- 화면 색감
	saturation: number,
	texture: string,
	size: number,
	rate: number,
	glow: boolean, -- 풍선이 등불처럼 빛남
}

local THEMES: { [string]: Theme } = {
	crown = {
		colors = { RGB(255, 205, 60), RGB(220, 50, 60), RGB(255, 245, 220) },
		banner = RGB(150, 25, 40),
		tint = RGB(255, 246, 226),
		saturation = 0.12,
		texture = CONFETTI,
		size = 0.35,
		rate = 45,
		glow = false,
	},
	golden = {
		colors = { RGB(255, 215, 70), RGB(255, 170, 40), RGB(255, 245, 180) },
		banner = RGB(170, 105, 10),
		tint = RGB(255, 238, 195),
		saturation = 0.18,
		texture = SPARKLE,
		size = 0.8,
		rate = 45,
		glow = false,
	},
	ufo = {
		colors = { RGB(110, 255, 140), RGB(170, 90, 240), RGB(80, 220, 230) },
		banner = RGB(50, 25, 95),
		tint = RGB(222, 255, 230),
		saturation = 0.05,
		texture = SPARKLE,
		size = 0.7,
		rate = 25,
		glow = false,
	},
	blackout = {
		colors = { RGB(255, 170, 70), RGB(150, 110, 255), RGB(110, 170, 255) },
		banner = RGB(25, 25, 70),
		tint = RGB(226, 220, 255),
		saturation = 0.05,
		texture = SOFT_DOT,
		size = 0.4,
		rate = 20,
		glow = true,
	},
}

local folder: Folder? = nil
local updates: { (now: number) -> () } = {} -- 매 프레임 움직이는 것들
local confetti: ParticleEmitter? = nil

----------------------------------------------------------------
-- 마을 꾸미기
----------------------------------------------------------------

-- 장식은 전부 안 부딪히고, 다른 기능(레이캐스트)에도 안 걸림
local function part(parent: Instance, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = shape or Enum.PartType.Block
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function balloon(parent: Instance, theme: Theme, index: number, position: Vector3, diameter: number): Part
	local color = theme.colors[index % #theme.colors + 1]
	return part(parent, Vector3.one * diameter, CFrame.new(position), color, Enum.PartType.Ball, if theme.glow then Enum.Material.Neon else Enum.Material.SmoothPlastic)
end

local function bannerFace(board: Part, face: Enum.NormalId, text: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.CanvasSize = Vector2.new(900, 200)
	gui.LightInfluence = 0
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.94, 0.8)
	label.Position = UDim2.fromScale(0.03, 0.1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.Parent = gui
end

-- 길을 가로지르는 풍선 아치
local function buildArch(parent: Instance, theme: Theme, base: CFrame, text: string)
	local half = MapLayout.ROAD_WIDTH / 2 + 2
	for _, x in ipairs({ -half, half }) do
		part(parent, Vector3.new(0.7, 9, 0.7), base * CFrame.new(x, 4.5, 0), Color3.new(1, 1, 1))
	end
	local count = 18
	for i = 0, count do
		local angle = math.pi * i / count
		balloon(parent, theme, i, (base * CFrame.new(math.cos(angle) * half, 9 + math.sin(angle) * 8, 0)).Position, 2.6)
	end
	local board = part(parent, Vector3.new(18, 4, 0.4), base * CFrame.new(0, 12, 0), theme.banner)
	bannerFace(board, Enum.NormalId.Front, text)
	bannerFace(board, Enum.NormalId.Back, text)
end

-- 길가에 떠서 살랑거리는 풍선
local function buildBalloons(parent: Instance, theme: Theme)
	local balls: { BasePart } = {}
	local homes: { Vector3 } = {}
	local side = MapLayout.ROAD_WIDTH / 2 + 3
	for r = 1, 2 do -- 북쪽·남쪽 길
		local road = MapLayout.ROADS[r]
		for _, x in ipairs({ -100, -65, -30, 28, 75, 110 }) do -- 가로등과 게시판을 피한 곳
			for _, s in ipairs({ -1, 1 }) do
				local position = Vector3.new(road.x + x, 9, road.z + s * side)
				part(parent, Vector3.new(0.08, 8, 0.08), CFrame.new(position - Vector3.new(0, 5, 0)), Color3.new(1, 1, 1))
				local ball = balloon(parent, theme, #balls, position, 3)
				if theme.glow then
					local light = Instance.new("PointLight")
					light.Color = ball.Color
					light.Range = 14
					light.Brightness = 0.8
					light.Parent = ball
				end
				table.insert(balls, ball)
				table.insert(homes, position)
			end
		end
	end
	local cframes: { CFrame } = table.create(#balls, CFrame.identity)
	table.insert(updates, function(now)
		for i, home in ipairs(homes) do
			cframes[i] = CFrame.new(home + Vector3.new(math.sin(now * 0.9 + i) * 0.5, math.sin(now * 1.3 + i * 2) * 0.5, math.cos(now * 0.8 + i) * 0.5))
		end
		Workspace:BulkMoveTo(balls, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

-- 마트 네 귀퉁이에서 하늘을 훑는 조명
local function buildSearchlights(parent: Instance, theme: Theme)
	local mart = MapLayout.MARTS[1]
	local length = 160
	for i, corner in ipairs({ { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } }) do
		local origin = CFrame.new(mart.x + corner[1] * mart.sizeX / 2, 16, mart.z + corner[2] * mart.sizeZ / 2)
		local beam = part(parent, Vector3.new(length, 4, 4), origin, theme.colors[i % #theme.colors + 1], Enum.PartType.Cylinder, Enum.Material.Neon)
		beam.Transparency = 0.86
		table.insert(updates, function(now)
			local turn = now * 0.5 + i * math.pi / 2
			beam.CFrame = origin * CFrame.Angles(math.sin(turn) * 0.45, 0, math.cos(turn) * 0.45) * CFrame.new(0, length / 2, 0) * UPRIGHT
		end)
	end
end

local function buildConfetti(parent: Instance, theme: Theme)
	local holder = part(parent, Vector3.new(90, 1, 90), CFrame.new(), Color3.new(1, 1, 1))
	holder.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = theme.texture
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Rate = theme.rate
	emitter.Lifetime = NumberRange.new(5, 7)
	emitter.Speed = NumberRange.new(4, 7)
	emitter.SpreadAngle = Vector2.new(25, 25)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-160, 160)
	emitter.Size = NumberSequence.new(theme.size)
	emitter.LightEmission = if theme.texture == CONFETTI then 0 else 0.8
	emitter.LightInfluence = 0
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, theme.colors[1]),
		ColorSequenceKeypoint.new(0.5, theme.colors[2]),
		ColorSequenceKeypoint.new(1, theme.colors[3]),
	})
	emitter.Enabled = false -- 지붕 밑이 아닐 때만 켬 (start 의 반복문)
	emitter.Parent = holder
	confetti = emitter
	table.insert(updates, function()
		local camera = Workspace.CurrentCamera
		if camera then
			holder.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 24, 0))
		end
	end)
end

-- 이벤트마다 다른 볼거리
local SPECIAL: { [string]: (parent: Instance, theme: Theme) -> () } = {
	crown = function(parent)
		local road = MapLayout.ROADS[2] -- 왕관이 처음 놓이는 곳 (CrownEvent)
		local center = Vector3.new(road.x, 0, road.z)
		part(parent, Vector3.new(30, 0.1, 8), CFrame.new(center + Vector3.new(0, 0.28, 0)), RGB(190, 30, 45), nil, Enum.Material.Fabric)
		part(parent, Vector3.new(0.6, 7, 7), CFrame.new(center + Vector3.new(0, 0.55, 0)) * UPRIGHT, RGB(255, 205, 60), Enum.PartType.Cylinder, Enum.Material.Foil)
		-- 왕관이 어디 있는지 멀리서도 보이는 금빛 기둥 (내가 쓰고 있을 때는 앞이 가려서 끔)
		local pillar = part(parent, Vector3.new(300, 4, 4), CFrame.new(0, -500, 0), RGB(255, 215, 90), Enum.PartType.Cylinder, Enum.Material.Neon)
		pillar.Transparency = 0.7
		table.insert(updates, function()
			local crown = Workspace:FindFirstChild("EventCrown")
			local base = crown and crown:FindFirstChild("Base")
			if base and base:IsA("BasePart") and Workspace:GetAttribute("CrownHolderId") ~= player.UserId then
				pillar.CFrame = CFrame.new(base.Position + Vector3.new(0, 153, 0)) * UPRIGHT
			else
				pillar.CFrame = CFrame.new(0, -500, 0)
			end
		end)
	end,

	golden = function(parent)
		local mart = MapLayout.MARTS[1]
		for i, x in ipairs({ -50, 50 }) do
			local home = CFrame.new(mart.x + x, 34, mart.z)
			local coin = part(parent, Vector3.new(1.6, 14, 14), home, RGB(255, 205, 60), Enum.PartType.Cylinder, Enum.Material.Foil)
			local inner = part(parent, Vector3.new(1.9, 10, 10), home, RGB(255, 230, 120), Enum.PartType.Cylinder, Enum.Material.Neon)
			table.insert(updates, function(now)
				local cf = home * CFrame.new(0, math.sin(now * 1.5 + i) * 1.5, 0) * CFrame.Angles(0, now * 1.6 + i, 0)
				coin.CFrame = cf
				inner.CFrame = cf
			end)
		end
	end,

	ufo = function(parent)
		local def = FurnitureCatalog.get("ufo")
		if not def then
			return
		end
		for i = 1, 3 do
			local model = FurnitureBuilder.build(def)
			for _, p in ipairs(model:GetDescendants()) do
				if p:IsA("BasePart") then
					p.Anchored = true
					p.CanCollide = false
					p.CanQuery = false
					p.CanTouch = false
				end
			end
			model:ScaleTo(1.8)
			model.Parent = parent
			table.insert(updates, function(now)
				local turn = now * 0.22 + i * math.pi * 2 / 3
				model:PivotTo(CFrame.new(math.cos(turn) * 130, 58 + math.sin(now * 1.2 + i) * 4, math.sin(turn) * 85) * CFrame.Angles(math.sin(now + i) * 0.15, now, 0))
			end)
		end
	end,

	-- 어둠 속 등불은 풍선(glow)이 대신함
	blackout = function() end,
}

local function clear()
	table.clear(updates)
	confetti = nil
	if folder then
		folder:Destroy()
		folder = nil
	end
	local look = Lighting:FindFirstChild("EventLook")
	if look then
		look:Destroy()
	end
end

local function decorate(event: Events.Event, theme: Theme)
	clear()
	local parent = Instance.new("Folder")
	parent.Name = "EventDecor"
	folder = parent
	for _, road in ipairs(MapLayout.ROADS) do
		local position = Vector3.new(road.x, 0, road.z)
		local along = if road.sizeX > road.sizeZ then Vector3.xAxis else Vector3.zAxis
		buildArch(parent, theme, CFrame.lookAt(position, position + along), event.name)
	end
	buildBalloons(parent, theme)
	buildSearchlights(parent, theme)
	buildConfetti(parent, theme)
	SPECIAL[event.id](parent, theme)
	parent.Parent = Workspace

	local look = Instance.new("ColorCorrectionEffect")
	look.Name = "EventLook"
	look.TintColor = Color3.new(1, 1, 1)
	look.Parent = Lighting
	TweenService:Create(look, TweenInfo.new(2), { TintColor = theme.tint, Saturation = theme.saturation }):Play()
end

----------------------------------------------------------------
-- 화면 안내
----------------------------------------------------------------

local function makeLabel(parent: Instance, position: UDim2, size: UDim2, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.5
	label.Text = ""
	label.Parent = parent
	return label
end

local function playFanfare()
	for _, pitch in ipairs({ 0.8, 1, 1.2, 1.6 }) do
		local sound = Instance.new("Sound")
		sound.SoundId = "rbxasset://sounds/electronicpingshort.wav" -- 로블록스 기본 내장음
		sound.Volume = 0.35
		sound.PlaybackSpeed = pitch
		sound.PlayOnRemove = false
		sound.Parent = SoundService
		sound:Play()
		task.delay(3, sound.Destroy, sound)
		task.wait(0.14)
	end
end

local function showIntro(gui: ScreenGui, event: Events.Event, theme: Theme)
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.3)
	frame.Size = UDim2.fromScale(0.7, 0.24)
	frame.BackgroundColor3 = theme.banner
	frame.BackgroundTransparency = 0.1
	frame.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(620, 150)
	limit.Parent = frame
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = theme.colors[1]
	stroke.Parent = frame
	makeLabel(frame, UDim2.fromScale(0.05, 0.1), UDim2.fromScale(0.9, 0.5), theme.colors[1]).Text = event.name
	makeLabel(frame, UDim2.fromScale(0.05, 0.64), UDim2.fromScale(0.9, 0.22), Color3.new(1, 1, 1)).Text = event.description

	local scale = Instance.new("UIScale")
	scale.Scale = 0.1
	scale.Parent = frame
	TweenService:Create(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()
	task.spawn(playFanfare)
	task.wait(INTRO_SECONDS)
	local out = TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 })
	out:Play()
	out.Completed:Wait()
	frame:Destroy()
end

function EventScene.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "EventIntro"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 20
	gui.Parent = player:WaitForChild("PlayerGui")
	local counter = makeLabel(gui, UDim2.fromScale(0.4, 0.2), UDim2.fromScale(0.2, 0.2), RGB(255, 214, 102))

	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		for _, update in ipairs(updates) do
			update(now)
		end
	end)

	local shown = ""
	while true do
		local now = Workspace:GetServerTimeNow()
		local event = Events.current(now)
		local id = if event then event.id else ""
		if id ~= shown then
			shown = id
			local theme = THEMES[id]
			if event and theme then
				decorate(event, theme)
				task.spawn(showIntro, gui, event, theme)
			else
				clear()
			end
		end

		-- 시작 직전 숫자 세기
		local text = ""
		if not event then
			local _, startsAt = Events.next(now)
			local left = math.ceil(startsAt - now)
			if left <= COUNTDOWN then
				text = tostring(left)
			end
		end
		counter.Text = text

		-- 지붕 밑에서는 종이가 안 날리게
		if confetti then
			local camera = Workspace.CurrentCamera
			local covered = camera ~= nil and SeasonClient.isCovered(camera.CFrame.Position)
			if covered and confetti.Enabled then
				confetti:Clear()
			end
			confetti.Enabled = not covered
		end
		task.wait(0.2)
	end
end

return EventScene
