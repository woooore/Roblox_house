--[[
	GiftService: 집 앞마다 있는 🎁 무료 뽑기 기계.

	- 자기 집 기계에서만, 계정당 하루 한 번. 확률표는 기계 위 간판에 그대로 적혀 있음
	- 결과는 서버가 정하고 바로 기록함. 화면의 캡슐 여는 연출은 src/client/UI/Gift.luau
	- 많이 뽑으면 서버 전체에 알림, 대박이면 기계에서 꽃가루
	- 확률·금액은 src/shared/Rewards.luau
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rewards = require(ReplicatedStorage.Shared.Rewards)
local Util = require(ReplicatedStorage.Shared.Util)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)

local GiftService = {}

local notify: (player: Player, message: string, kind: string?) -> () = function() end
local giftRemote: RemoteEvent
local random = Random.new()

local GOLD = Color3.fromRGB(255, 214, 102)
local CAPSULE_COLORS = {
	Color3.fromRGB(255, 99, 110),
	Color3.fromRGB(255, 190, 70),
	Color3.fromRGB(110, 200, 120),
	Color3.fromRGB(90, 170, 255),
	Color3.fromRGB(190, 130, 255),
}

local function makePart(parent: Instance, props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Material = Enum.Material.SmoothPlastic
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

local function addText(parent: Instance, text: string, y: number, height: number, color: Color3, align: Enum.TextXAlignment?)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromScale(0.07, y)
	label.Size = UDim2.fromScale(0.86, height)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = color
	label.TextXAlignment = align or Enum.TextXAlignment.Center
	label.Text = text
	label.Parent = parent
end

-- 간판 한쪽 면: 제목 + 확률표
local function addBoardFace(board: Part, face: Enum.NormalId)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.CanvasSize = Vector2.new(420, 360)
	gui.LightInfluence = 0.2
	gui.Parent = board
	addText(gui, "🎁 매일 무료 뽑기", 0.03, 0.17, GOLD)
	local rowHeight = 0.62 / #Rewards.GIFTS
	for index, gift in ipairs(Rewards.GIFTS) do
		local y = 0.22 + (index - 1) * rowHeight
		local color = if gift.coins >= Rewards.JACKPOT then GOLD else Color3.new(1, 1, 1)
		addText(gui, "💰 " .. Util.formatNumber(gift.coins), y, rowHeight * 0.92, color, Enum.TextXAlignment.Left)
		addText(gui, string.format("%d%%", gift.percent), y, rowHeight * 0.92, color, Enum.TextXAlignment.Right)
	end
	addText(gui, "집주인만 · 하루에 1번", 0.86, 0.11, Color3.fromRGB(190, 200, 220))
end

local function buildMachine(plot: PlotService.Plot): (Part, ParticleEmitter)
	-- Model 이 아니라 Folder: 프롬프트가 집터 모델의 주인 정보를 읽어야 함 (PromptFilter)
	local folder = Instance.new("Folder")
	folder.Name = "GiftMachine"
	local base = plot.cframe * CFrame.new(Rewards.MACHINE_OFFSET)

	local body = makePart(folder, {
		Name = "Body",
		Size = Vector3.new(3.4, 3, 2.4),
		CFrame = base * CFrame.new(0, 1.5, 0),
		Color = Color3.fromRGB(226, 60, 70),
	})
	makePart(folder, {
		Name = "Slot",
		Size = Vector3.new(1.4, 1, 0.2),
		CFrame = base * CFrame.new(0, 0.9, -1.25),
		Color = Color3.fromRGB(60, 25, 30),
		CanCollide = false,
	})
	makePart(folder, {
		Name = "Knob",
		Size = Vector3.new(0.9, 0.9, 0.3),
		CFrame = base * CFrame.new(0, 2.2, -1.3),
		Color = GOLD,
		CanCollide = false,
	})
	makePart(folder, {
		Name = "Glass",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(3, 3, 3),
		CFrame = base * CFrame.new(0, 4.3, 0),
		Color = Color3.fromRGB(210, 235, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.6,
		CanCollide = false,
	})
	for index, color in ipairs(CAPSULE_COLORS) do
		local angle = index / #CAPSULE_COLORS * math.pi * 2
		makePart(folder, {
			Name = "Capsule",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.9, 0.9, 0.9),
			CFrame = base * CFrame.new(math.cos(angle) * 0.7, 3.8 + (index % 2) * 0.5, math.sin(angle) * 0.7),
			Color = color,
			CanCollide = false,
			CastShadow = false,
		})
	end
	makePart(folder, {
		Name = "Pole",
		Size = Vector3.new(0.4, 6.5, 0.4),
		CFrame = base * CFrame.new(0, 3.25, 1.4),
		Color = Color3.fromRGB(70, 70, 85),
		CanCollide = false,
	})
	local board = makePart(folder, {
		Name = "Board",
		Size = Vector3.new(5.6, 4.8, 0.3),
		CFrame = base * CFrame.new(0, 8.5, 1.2),
		Color = Color3.fromRGB(38, 40, 58),
		CanCollide = false,
	})
	addBoardFace(board, Enum.NormalId.Front)
	addBoardFace(board, Enum.NormalId.Back)

	local confetti = Instance.new("ParticleEmitter")
	confetti.Name = "Confetti"
	confetti.Enabled = false
	confetti.Rate = 80
	confetti.Lifetime = NumberRange.new(1.5, 2.5)
	confetti.Speed = NumberRange.new(14, 22)
	confetti.SpreadAngle = Vector2.new(35, 35)
	confetti.Acceleration = Vector3.new(0, -18, 0)
	confetti.Size = NumberSequence.new(0.5)
	confetti.Color = ColorSequence.new(GOLD, Color3.fromRGB(255, 120, 180))
	confetti.EmissionDirection = Enum.NormalId.Top
	confetti.Parent = board

	folder.Parent = plot.model
	return body, confetti
end

local function open(player: Player, plot: PlotService.Plot, confetti: ParticleEmitter)
	if plot.owner ~= player then
		return
	end
	local coins = DataService.claimGift(player, random:NextNumber())
	if not coins then
		local left = Rewards.secondsUntilTomorrow(os.time())
		notify(player, string.format("오늘은 이미 뽑았어요! %d시간 %d분 뒤에 또 뽑을 수 있어요", left // 3600, left % 3600 // 60), "info")
		return
	end
	giftRemote:FireClient(player, "result", coins)

	-- 캡슐이 열린 뒤에 코인 표시를 올리고 알림 (코인은 이미 기록됐으니 그 사이에 나가도 안 사라짐)
	task.delay(Rewards.REVEAL_SECONDS, function()
		DataService.refresh(player)
		if coins >= Rewards.ANNOUNCE_MIN then
			for _, other in ipairs(Players:GetPlayers()) do
				giftRemote:FireClient(other, "announce", player.DisplayName, coins)
			end
		end
		if coins >= Rewards.JACKPOT then
			confetti.Enabled = true
			task.wait(4)
			confetti.Enabled = false
		end
	end)
end

function GiftService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), remote: RemoteEvent)
	notify = notifyFn
	giftRemote = remote
	for _, plot in ipairs(PlotService.getAll()) do
		local body, confetti = buildMachine(plot)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "GiftPrompt"
		prompt.ActionText = "무료 뽑기"
		prompt.ObjectText = "🎁 하루에 1번"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0.4
		prompt.MaxActivationDistance = 9
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("Role", "gift")
		prompt.Parent = body
		prompt.Triggered:Connect(function(player)
			open(player, plot, confetti)
		end)
	end
end

return GiftService
