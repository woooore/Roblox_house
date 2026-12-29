--[[
	FreeGlow: 🎁 내 집 앞 무료 뽑기 기계에서 올라오는 오로라. 멀리서도 바로 보이게 함.
	- 내 화면에서만 만들고, 내 집 기계에만 생김 (남의 기계는 내가 못 쓰니까)
	- 오늘 아직 안 뽑았으면: 밝은 오로라 + 반짝이 + 불빛 + 멀리서도 보이는 글씨
	- 이미 뽑았으면: 은은한 오로라만 남음. 다음 날이 되면 저절로 다시 밝아짐
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local Rewards = require(ReplicatedStorage.Shared.Rewards)

local player = Players.LocalPlayer

local FreeGlow = {}

local RGB = Color3.fromRGB
local HEIGHT = 34 -- 지붕 너머로도 보이는 높이
local RADIUS = 3.2
local GREEN, CYAN, PURPLE, PINK = RGB(90, 255, 170), RGB(70, 215, 255), RGB(165, 110, 255), RGB(255, 120, 215)
-- 아래 → 위 색. 띠마다 번갈아 씀
local RIBBONS = {
	{ GREEN, CYAN, PURPLE },
	{ CYAN, PURPLE, PINK },
	{ GREEN, GREEN, CYAN },
	{ PINK, PURPLE, CYAN },
	{ GREEN, CYAN, PINK },
	{ CYAN, GREEN, PURPLE },
}

type Ribbon = { beam: Beam, bottom: Attachment, top: Attachment, angle: number }
type Glow = { model: Model, ribbons: { Ribbon }, extras: { any }, ready: boolean? }

local function fade(strongest: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, math.min(1, strongest + 0.25)),
		NumberSequenceKeypoint.new(0.2, strongest),
		NumberSequenceKeypoint.new(0.6, strongest + (1 - strongest) * 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local BRIGHT, FAINT = fade(0.2), fade(0.8)

local function build(plotIndex: number): Glow
	local model = Instance.new("Model")
	model.Name = "FreeGlow"
	local anchor = Instance.new("Part")
	anchor.Name = "Anchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(6, 0.2, 6)
	anchor.CFrame = MapLayout.plotCFrame(MapLayout.PLOTS[plotIndex]) * CFrame.new(Rewards.MACHINE_OFFSET) * CFrame.new(0, 0.2, 0)
	anchor.Parent = model

	local ribbons: { Ribbon } = {}
	for index, colors in ipairs(RIBBONS) do
		local bottom, top = Instance.new("Attachment"), Instance.new("Attachment")
		bottom.Parent, top.Parent = anchor, anchor
		local beam = Instance.new("Beam")
		beam.Attachment0 = bottom
		beam.Attachment1 = top
		beam.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, colors[1]),
			ColorSequenceKeypoint.new(0.5, colors[2]),
			ColorSequenceKeypoint.new(1, colors[3]),
		})
		beam.Width0 = 2
		beam.Width1 = 6
		beam.Segments = 20
		beam.FaceCamera = true
		beam.LightEmission = 0.7 -- 낮에도 색이 보이고 밤에는 빛나게
		beam.LightInfluence = 0
		beam.Parent = anchor
		table.insert(ribbons, { beam = beam, bottom = bottom, top = top, angle = index / #RIBBONS * math.pi * 2 })
	end

	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(GREEN, PINK)
	sparkle.LightEmission = 1
	sparkle.LightInfluence = 0
	sparkle.Rate = 14
	sparkle.Lifetime = NumberRange.new(2, 3.5)
	sparkle.Speed = NumberRange.new(3, 6)
	sparkle.SpreadAngle = Vector2.new(12, 12)
	sparkle.EmissionDirection = Enum.NormalId.Top
	sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	sparkle.Parent = anchor

	local lightAt = Instance.new("Attachment")
	lightAt.Position = Vector3.new(0, 5, 0)
	lightAt.Parent = anchor
	local light = Instance.new("PointLight")
	light.Color = CYAN
	light.Range = 22
	light.Brightness = 2
	light.Parent = lightAt

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(170, 40)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 14, 0) -- 확률 간판 바로 위
	gui.AlwaysOnTop = true
	gui.MaxDistance = 260
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = RGB(200, 255, 225)
	label.TextStrokeColor3 = RGB(50, 25, 95)
	label.TextStrokeTransparency = 0
	label.Text = "🎁 무료 뽑기!"
	label.Parent = gui

	model.Parent = Workspace
	return { model = model, ribbons = ribbons, extras = { sparkle, light, gui }, ready = nil }
end

local function setReady(glow: Glow, ready: boolean)
	if glow.ready == ready then
		return
	end
	glow.ready = ready
	for _, ribbon in ipairs(glow.ribbons) do
		ribbon.beam.Transparency = if ready then BRIGHT else FAINT
	end
	for _, extra in ipairs(glow.extras) do
		extra.Enabled = ready
	end
end

-- 띠가 천천히 돌면서 커튼처럼 흔들림
local function animate(glow: Glow, now: number)
	for index, ribbon in ipairs(glow.ribbons) do
		local angle = ribbon.angle + now * 0.15
		local wave = math.sin(now * 0.7 + index * 1.7)
		local turn = CFrame.Angles(0, angle, 0)
		ribbon.bottom.CFrame = turn * CFrame.new(RADIUS, 0, 0)
		ribbon.top.CFrame = turn * CFrame.new(RADIUS + 2 + wave * 2, HEIGHT + wave * 3, math.cos(now * 0.5 + index) * 3)
		ribbon.beam.CurveSize0 = wave * 5
		ribbon.beam.CurveSize1 = math.cos(now * 0.6 + index * 2.3) * 6
	end
end

function FreeGlow.start()
	local glow: Glow? = nil
	local builtIndex: number? = nil
	RunService.RenderStepped:Connect(function()
		if glow then
			animate(glow, os.clock())
		end
	end)
	while true do
		local index = player:GetAttribute("PlotIndex")
		if index ~= builtIndex then
			if glow then
				glow.model:Destroy()
			end
			glow = if index then build(index) else nil
			builtIndex = index
		end
		if glow then
			local lastDay = player:GetAttribute("LastGiftDay") -- 데이터를 불러오기 전에는 nil
			setReady(glow, lastDay ~= nil and lastDay < Rewards.dayNumber(Workspace:GetServerTimeNow()))
		end
		task.wait(0.5)
	end
end

return FreeGlow
