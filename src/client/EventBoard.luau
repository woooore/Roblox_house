--[[
	EventBoard: 📢 마트 앞 이벤트 게시판 (남쪽·북쪽 길가에 하나씩).
	- 지금 또는 다음 이벤트와 열리는 시각, 그 뒤 3주 일정을 미리 보여줌
	- 시각은 보는 사람의 휴대폰·컴퓨터 시간대로 바꿔서 보여줌 → 그래서 내 화면에서만 만듦
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Events = require(ReplicatedStorage.Shared.Events)

local EventBoard = {}

local WEEK = 7 * 86400
local LATER_WEEKS = 3
local GOLD = Color3.fromRGB(255, 214, 102)
local WHITE = Color3.new(1, 1, 1)
-- 마트와 길 사이, 가로등을 피한 곳. 앞면이 길을 봄
local SPOTS = {
	CFrame.lookAt(Vector3.new(40, 0, 53), Vector3.new(40, 0, 60)),
	CFrame.lookAt(Vector3.new(40, 0, -53), Vector3.new(40, 0, -60)),
}

local function timeText(at: number): string
	local t = os.date("*t", at)
	return string.format("%d월 %d일 %d:%02d %s", t.month, t.day, (t.hour + 11) % 12 + 1, t.min, if t.hour < 12 then "AM" else "PM")
end

local function buildFace(board: Part, normal: Enum.NormalId): { TextLabel }
	local gui = Instance.new("SurfaceGui")
	gui.Face = normal
	gui.CanvasSize = Vector2.new(700, 450)
	gui.LightInfluence = 0.2
	gui.Parent = board
	local labels = {}
	local function line(y: number, height: number, color: Color3)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.04, y)
		label.Size = UDim2.fromScale(0.92, height)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextColor3 = color
		label.Text = ""
		label.Parent = gui
		table.insert(labels, label)
	end
	line(0.03, 0.12, WHITE) -- 제목
	line(0.17, 0.16, GOLD) -- 이벤트 이름
	line(0.34, 0.09, Color3.fromRGB(170, 235, 180)) -- 설명
	line(0.45, 0.09, WHITE) -- 시각 1
	line(0.55, 0.09, WHITE) -- 시각 2
	for i = 1, LATER_WEEKS do
		line(0.68 + (i - 1) * 0.1, 0.08, Color3.fromRGB(190, 200, 220))
	end
	return labels
end

local function build(base: CFrame): { { TextLabel } }
	local model = Instance.new("Model")
	model.Name = "EventBoard"
	local function part(size: Vector3, offset: Vector3, color: Color3): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.Size = size
		p.CFrame = base * CFrame.new(offset)
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Parent = model
		return p
	end
	part(Vector3.new(0.6, 4, 0.6), Vector3.new(-5, 2, 0), Color3.fromRGB(110, 75, 45))
	part(Vector3.new(0.6, 4, 0.6), Vector3.new(5, 2, 0), Color3.fromRGB(110, 75, 45))
	part(Vector3.new(14.6, 9.6, 0.3), Vector3.new(0, 8, 0), GOLD)
	local board = part(Vector3.new(14, 9, 0.5), Vector3.new(0, 8, 0), Color3.fromRGB(60, 30, 80))
	model.Parent = Workspace
	return { buildFace(board, Enum.NormalId.Front), buildFace(board, Enum.NormalId.Back) }
end

function EventBoard.start()
	local faces = {}
	for _, spot in ipairs(SPOTS) do
		for _, labels in ipairs(build(spot)) do
			table.insert(faces, labels)
		end
	end

	local shown = ""
	while true do
		local now = Workspace:GetServerTimeNow()
		local active = Events.current(now)
		local upcoming, startsAt = Events.next(now)
		-- 내용이 바뀔 때만 다시 씀
		local key = string.format("%s/%d", if active then active.id else "", startsAt)
		if key ~= shown then
			shown = key
			local event = active or upcoming
			local lines = {
				if active then "🔴 지금 이벤트 진행 중!" else "📢 다음 토요일 이벤트",
				event.name,
				event.description,
			}
			-- 진행 중이면 다음 일정 하나, 아니면 이번 토요일에 남은 시각 전부
			local times = {}
			if active then
				table.insert(times, string.format("다음: %s", timeText(startsAt)))
			else
				for _, start in ipairs(Events.sessionsOf(startsAt)) do
					if start >= startsAt then
						table.insert(times, timeText(start))
					end
				end
			end
			lines[4] = times[1] or ""
			lines[5] = times[2] or ""
			for i = 1, LATER_WEEKS do
				local later = Events.sessionsOf((if active then now else startsAt) + i * WEEK)[1]
				local t = os.date("*t", later)
				lines[5 + i] = string.format("%d월 %d일 · %s", t.month, t.day, Events.ofWeek(later).name)
			end
			for _, labels in ipairs(faces) do
				for index, label in ipairs(labels) do
					label.Text = lines[index]
				end
			end
		end
		task.wait(2)
	end
end

return EventBoard
