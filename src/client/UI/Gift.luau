--[[
	Gift: 🎁 무료 뽑기 화면 (결과는 서버가 이미 정함. 여기서는 보여주기만).
	- "result"  : 내가 뽑았을 때. 캡슐이 흔들리다가 열리면서 코인이 나옴
	- "announce": 누군가 많이 뽑았을 때 서버 전체에 뜨는 큰 알림
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Rewards = require(ReplicatedStorage.Shared.Rewards)
local Util = require(ReplicatedStorage.Shared.Util)

local player = Players.LocalPlayer

local Gift = {}

local GOLD = Color3.fromRGB(255, 214, 102)

local function box(gui: ScreenGui, name: string, size: UDim2, position: UDim2, color: Color3): Frame
	local old = gui:FindFirstChild(name)
	if old then
		old:Destroy()
	end
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = 0.08
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD
	stroke.Thickness = 2
	stroke.Parent = frame
	frame.Parent = gui
	return frame
end

local function text(parent: Instance, y: number, height: number, size: number, color: Color3, value: string): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(12, y)
	label.Size = UDim2.new(1, -24, 0, height)
	label.Font = Enum.Font.GothamBold
	label.TextSize = size
	label.TextColor3 = color
	label.Text = value
	label.Parent = parent
	return label
end

local function showResult(gui: ScreenGui, coins: number)
	local frame = box(gui, "Result", UDim2.fromOffset(320, 210), UDim2.fromScale(0.5, 0.42), Color3.fromRGB(30, 30, 38))
	local icon = text(frame, 18, 100, 80, Color3.new(1, 1, 1), "🎁")
	local caption = text(frame, 138, 46, 22, Color3.new(1, 1, 1), "두근두근...")

	-- 점점 빨리 흔들림
	local started = os.clock()
	while os.clock() - started < Rewards.REVEAL_SECONDS do
		local progress = (os.clock() - started) / Rewards.REVEAL_SECONDS
		icon.Rotation = math.sin(os.clock() * (14 + progress * 22)) * (5 + progress * 13)
		task.wait()
		if not frame.Parent then
			return
		end
	end
	icon.Rotation = 0
	icon.Text = if coins >= Rewards.JACKPOT then "🎊" else "💰"
	icon.TextSize = 40
	TweenService:Create(icon, TweenInfo.new(0.35, Enum.EasingStyle.Back), { TextSize = 80 }):Play()
	caption.TextSize = 34
	caption.TextColor3 = GOLD
	caption.Text = string.format("+%s 코인!", Util.formatNumber(coins))
	task.wait(3)
	frame:Destroy()
end

local function showAnnounce(gui: ScreenGui, name: string, coins: number)
	local jackpot = coins >= Rewards.JACKPOT
	local frame = box(
		gui,
		"Announce",
		UDim2.fromOffset(620, 60),
		UDim2.new(0.5, 0, 0, -60),
		if jackpot then Color3.fromRGB(150, 40, 110) else Color3.fromRGB(95, 45, 140)
	)
	local label = text(frame, 10, 40, 24, GOLD, "")
	label.TextScaled = true
	label.Text = string.format(
		if jackpot then "🎊 대박! %s님이 무료 뽑기에서 %s 코인을 뽑았어요!!" else "🎉 %s님이 무료 뽑기에서 %s 코인을 뽑았어요!",
		name,
		Util.formatNumber(coins)
	)
	-- 위쪽 가운데의 침입 배너 아래로 내려옴
	TweenService:Create(frame, TweenInfo.new(0.5, Enum.EasingStyle.Back), { Position = UDim2.new(0.5, 0, 0, 116) }):Play()
	task.wait(if jackpot then 7 else 5)
	frame:Destroy()
end

function Gift.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Gift"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.Parent = player:WaitForChild("PlayerGui")

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Gift") :: RemoteEvent
	remote.OnClientEvent:Connect(function(kind: string, a: any, b: any)
		if kind == "result" then
			showResult(gui, a)
		elseif kind == "announce" then
			showAnnounce(gui, a, b)
		end
	end)
end

return Gift
