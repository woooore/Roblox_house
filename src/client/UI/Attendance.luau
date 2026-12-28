--[[
	Attendance: 📅 10일 출석 달력. 하루에 처음 들어왔을 때 한 번 뜸 (코인은 서버가 이미 지급함).
	보상 숫자는 src/shared/Rewards.luau
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Rewards = require(ReplicatedStorage.Shared.Rewards)
local Util = require(ReplicatedStorage.Shared.Util)

local player = Players.LocalPlayer

local Attendance = {}

local GOLD = Color3.fromRGB(255, 214, 102)
local WHITE = Color3.new(1, 1, 1)
local COLUMNS = 5
local CELL_W, CELL_H, GAP = 96, 104, 8

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = WHITE
	for key, value in pairs(props) do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

-- days: 오늘까지 출석한 날 수, reward: 오늘 받은 코인
local function show(gui: ScreenGui, days: number, reward: number)
	gui:ClearAllChildren()
	local total = #Rewards.ATTENDANCE

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(COLUMNS * (CELL_W + GAP) - GAP + 40, 400)
	panel.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	panel.Active = true
	corner(panel, 14)

	text(panel, {
		Position = UDim2.fromOffset(20, 12),
		Size = UDim2.new(1, -40, 0, 32),
		TextSize = 26,
		Text = "📅 10일 출석 선물",
	})
	text(panel, {
		Position = UDim2.fromOffset(20, 46),
		Size = UDim2.new(1, -40, 0, 24),
		TextSize = 18,
		TextColor3 = GOLD,
		Text = string.format("오늘 %s 코인을 받았어요!", Util.formatNumber(reward)),
	})

	for day, coins in ipairs(Rewards.ATTENDANCE) do
		local column, row = (day - 1) % COLUMNS, (day - 1) // COLUMNS
		local claimed, today, last = day <= days, day == days, day == total
		local cell = Instance.new("Frame")
		cell.Name = "Day" .. day
		cell.Position = UDim2.fromOffset(20 + column * (CELL_W + GAP), 82 + row * (CELL_H + GAP))
		cell.Size = UDim2.fromOffset(CELL_W, CELL_H)
		cell.BackgroundColor3 = if today
			then Color3.fromRGB(46, 125, 50)
			elseif last then Color3.fromRGB(96, 68, 24)
			else Color3.fromRGB(45, 45, 56)
		cell.Parent = panel
		corner(cell, 10)
		if today or last then
			local stroke = Instance.new("UIStroke")
			stroke.Color = GOLD
			stroke.Thickness = if today then 3 else 1.5
			stroke.Parent = cell
		end
		text(cell, {
			Position = UDim2.fromOffset(4, 6),
			Size = UDim2.new(1, -8, 0, 18),
			TextSize = 15,
			TextColor3 = Color3.fromRGB(205, 205, 220),
			Text = string.format("%d일차", day),
		})
		text(cell, {
			Position = UDim2.fromOffset(4, 28),
			Size = UDim2.new(1, -8, 0, 40),
			TextSize = 32,
			Text = if claimed then "✅" elseif last then "🎁" else "💰",
		})
		text(cell, {
			Position = UDim2.fromOffset(4, 74),
			Size = UDim2.new(1, -8, 0, 22),
			TextSize = 18,
			TextColor3 = if last or today then GOLD else WHITE,
			Text = Util.formatNumber(coins),
		})
	end

	text(panel, {
		Position = UDim2.fromOffset(20, 306),
		Size = UDim2.new(1, -40, 0, 22),
		TextSize = 15,
		TextColor3 = Color3.fromRGB(190, 190, 205),
		Text = if days >= total
			then "10일 출석을 모두 채웠어요! 🎉"
			else string.format("다음 출석 선물은 %s 코인! 하루 빠져도 이어서 받아요", Util.formatNumber(Rewards.ATTENDANCE[days + 1])),
	})

	local ok = Instance.new("TextButton")
	ok.AnchorPoint = Vector2.new(0.5, 1)
	ok.Position = UDim2.new(0.5, 0, 1, -16)
	ok.Size = UDim2.fromOffset(180, 42)
	ok.BackgroundColor3 = Color3.fromRGB(0, 176, 111)
	ok.Font = Enum.Font.GothamBold
	ok.TextSize = 20
	ok.TextColor3 = WHITE
	ok.Text = "좋아요!"
	ok.Parent = panel
	corner(ok, 10)
	ok.Activated:Connect(function()
		panel:Destroy()
	end)

	panel.Parent = gui
end

function Attendance.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Attendance"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.Parent = player:WaitForChild("PlayerGui")

	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Attendance") :: RemoteEvent
	remote.OnClientEvent:Connect(function(days: number, reward: number)
		show(gui, days, reward)
	end)
end

return Attendance
