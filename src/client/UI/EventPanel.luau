--[[
	EventPanel: 미니맵 아래 🎉 토요일 이벤트 안내.
	- 이벤트 중: 이름 + 남은 시간, 할 일 (왕관 뺏기는 지금 누가 쓰고 있는지)
	- 평소: 다음 이벤트 이름 + 시작까지 남은 시간
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Events = require(ReplicatedStorage.Shared.Events)

local player = Players.LocalPlayer

local EventPanel = {}

local GOLD = Color3.fromRGB(255, 214, 102)
local ACTIVE = Color3.fromRGB(120, 40, 130)
local IDLE = Color3.fromRGB(25, 25, 30)

local function waitText(left: number): string
	local days, hours, minutes = left // 86400, left % 86400 // 3600, left % 3600 // 60
	if days > 0 then
		return string.format("⏰ %d일 %d시간 뒤 시작", days, hours)
	end
	return string.format("⏰ %d시간 %d분 뒤 시작", hours, minutes)
end

local function hintFor(event: Events.Event): string
	if event.id ~= "crown" then
		return event.description
	end
	if Workspace:GetAttribute("CrownHolderId") == player.UserId then
		return string.format("👑 내가 왕! %d초째 · 도망치세요!", player:GetAttribute("CrownSeconds") or 0)
	end
	local holder = Workspace:GetAttribute("CrownHolder")
	return if holder then string.format("👑 %s님이 왕! 부딪혀서 뺏으세요", holder) else event.description
end

function EventPanel.start()
	-- 미니맵에 붙여서 휴대폰에서도 같이 작아지게
	local holder = player:WaitForChild("PlayerGui"):WaitForChild("Minimap"):WaitForChild("Holder")
	local frame = Instance.new("Frame")
	frame.Name = "EventPanel"
	frame.Position = UDim2.new(0, 0, 1, 6)
	frame.Size = UDim2.new(1, 0, 0, 46)
	frame.BackgroundTransparency = 0.2
	frame.Parent = holder
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = frame

	local function line(y: number, height: number, color: Color3): TextLabel
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(8, y)
		label.Size = UDim2.new(1, -16, 0, height)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = color
		label.Text = ""
		label.Parent = frame
		return label
	end
	local title = line(4, 20, GOLD)
	local hint = line(25, 17, Color3.new(1, 1, 1))

	while true do
		local now = Workspace:GetServerTimeNow()
		local event, endsAt = Events.current(now)
		if event then
			local left = math.max(0, math.floor(endsAt - now))
			frame.BackgroundColor3 = ACTIVE
			title.Text = string.format("%s · %d:%02d 남음", event.name, left // 60, left % 60)
			hint.Text = hintFor(event)
		else
			local upcoming, startsAt = Events.next(now)
			frame.BackgroundColor3 = IDLE
			title.Text = string.format("다음 이벤트: %s", upcoming.name)
			hint.Text = waitText(math.floor(startsAt - now))
		end
		task.wait(1)
	end
end

return EventPanel
