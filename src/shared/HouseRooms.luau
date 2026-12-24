--[[
	HouseRooms: 집 안을 방으로 나누는 칸막이벽 배치 계산 (문짝은 없고 뚫린 통로만 있음).
	건물 크기에 맞춰 자동으로 정해지고, 실제로 짓는 건 HouseService.

	좌표는 집 건물 기준: X = 가로(왼쪽 -), Z = 세로(현관 쪽 -, 뒤쪽 +)

	- 1층: 현관 = 거실, 뒤쪽 = 방들. 가로 36 이상이면 현관 양옆에도 방
	- 2층 이상: 계단에서 올라온 쪽 복도 → 앞방 / 뒷방 (넓으면 방 4개)
	- 계단: 1→2층은 왼쪽 벽, 2→3층은 오른쪽 벽. 앞에서 뒤로 올라감
]]

local HouseStages = require(script.Parent.HouseStages)

export type Door = { center: number, width: number }
export type Wall = {
	axis: string, -- "x" = X가 일정한 벽(앞뒤로 뻗음), "z" = Z가 일정한 벽(좌우로 뻗음)
	at: number,
	from: number,
	to: number,
	doors: { Door },
}

local HouseRooms = {}

HouseRooms.THICKNESS = 0.6 -- 칸막이벽 두께
HouseRooms.STAIR_WIDTH = 5
HouseRooms.STAIR_RISE = 1 -- 계단 한 칸 높이
HouseRooms.STAIR_RUN = 1.4 -- 계단 한 칸 깊이

local OUTER = 1 -- 바깥벽 두께
local DOOR_WIDTH = 7 -- 탈것을 타고도 지나갈 수 있는 너비
local HALL_HALF = 7.5 -- 현관 거실 너비의 절반
local CORRIDOR = 7 -- 위층 복도 너비

-- 계단이 시작되는 (낮은 쪽) Z 위치
function HouseRooms.stairStart(stage: HouseStages.Stage): number
	local steps = math.ceil(stage.floorHeight / HouseRooms.STAIR_RISE)
	return stage.depth / 2 - OUTER / 2 - steps * HouseRooms.STAIR_RUN
end

-- from~to 사이에서, 다른 벽(avoid)에 안 걸리는 가장 넓은 구간 가운데에 통로를 냄
local function doorIn(from: number, to: number, avoid: { number }): Door
	local cuts = { from, to }
	for _, v in ipairs(avoid) do
		if v > from and v < to then
			table.insert(cuts, v)
		end
	end
	table.sort(cuts)
	local a, b = from, from
	for i = 1, #cuts - 1 do
		if cuts[i + 1] - cuts[i] > b - a then
			a, b = cuts[i], cuts[i + 1]
		end
	end
	return { center = (a + b) / 2, width = math.min(DOOR_WIDTH, b - a - 1.5) }
end

local function groundFloor(stage: HouseStages.Stage): { Wall }
	local walls: { Wall } = {}
	local ix, iz = stage.width / 2 - OUTER / 2, stage.depth / 2 - OUTER / 2
	if stage.width < 16 then
		-- 아주 작은 집: 오른쪽 뒤에 가벽으로 잠자리만 살짝 나눔
		table.insert(walls, { axis = "z", at = 1, from = 2, to = ix, doors = {} })
		return walls
	end

	local zb = stage.depth * 0.05 -- 거실과 뒷방을 나누는 위치
	local hall: { number } = if stage.width >= 36 then { -HALL_HALF, HALL_HALF } else {}
	local backLeft = -ix
	if stage.floors >= 2 then
		backLeft = -ix + HouseRooms.STAIR_WIDTH + HouseRooms.THICKNESS / 2
		table.insert(walls, { axis = "x", at = backLeft, from = zb, to = iz, doors = {} }) -- 계단 옆 벽
	end

	-- 뒷방들
	local space = ix - backLeft
	local count = if stage.width < 24 then 1 else math.max(2, math.floor(space / 14))
	local doors: { Door } = {}
	for k = 1, count do
		local a = backLeft + (k - 1) * space / count
		local b = backLeft + k * space / count
		table.insert(doors, doorIn(a, b, hall))
		if k < count then
			table.insert(walls, { axis = "x", at = b, from = zb, to = iz, doors = {} })
		end
	end
	table.insert(walls, { axis = "z", at = zb, from = backLeft, to = ix, doors = doors })

	-- 현관 양옆 방
	for _, x in ipairs(hall) do
		table.insert(walls, { axis = "x", at = x, from = -iz, to = zb, doors = { doorIn(-iz, zb, {}) } })
	end
	return walls
end

local function upperFloor(stage: HouseStages.Stage, floor: number): { Wall }
	local ix, iz = stage.width / 2 - OUTER / 2, stage.depth / 2 - OUTER / 2
	local stairsUp = floor < stage.floors
	local corridor = -ix + HouseRooms.STAIR_WIDTH + CORRIDOR
	local rightEnd = if stairsUp then ix - HouseRooms.STAIR_WIDTH - HouseRooms.THICKNESS / 2 else ix

	local walls: { Wall } = {
		{ axis = "x", at = corridor, from = -iz, to = iz, doors = { doorIn(-iz, 0, {}), doorIn(0, iz, {}) } },
		{ axis = "z", at = 0, from = corridor, to = rightEnd, doors = {} },
	}
	if ix - corridor >= 28 then
		local middle = (corridor + rightEnd) / 2
		table.insert(walls, { axis = "x", at = middle, from = -iz, to = iz, doors = { doorIn(-iz, 0, {}), doorIn(0, iz, {}) } })
	end
	if stairsUp then
		table.insert(walls, { axis = "x", at = rightEnd, from = 0, to = iz, doors = {} }) -- 올라가는 계단 옆 벽
	end

	-- 위는 "올라온 계단이 왼쪽"일 때 기준. 3층은 오른쪽으로 올라오니까 좌우를 뒤집음
	if HouseRooms.stairSide(floor - 1) > 0 then
		for _, w in ipairs(walls) do
			if w.axis == "x" then
				w.at = -w.at
			else
				w.from, w.to = -w.to, -w.from
				for _, door in ipairs(w.doors) do
					door.center = -door.center
				end
			end
		end
	end
	return walls
end

-- 2층 이상에서 앞마당 쪽으로 뚫린 출구 (집주인 전용). 안쪽 벽에 안 걸리면서 가운데에 제일 가까운 자리
function HouseRooms.upperExit(stage: HouseStages.Stage, floor: number): Door
	local ix, iz = stage.width / 2 - OUTER / 2, stage.depth / 2 - OUTER / 2
	local cuts = { -ix, ix }
	for _, w in ipairs(HouseRooms.walls(stage, floor)) do
		if w.axis == "x" and w.from <= -iz + 0.05 then
			table.insert(cuts, w.at)
		end
	end
	table.sort(cuts)
	local half = DOOR_WIDTH / 2
	local best, bestDistance = 0, math.huge
	for i = 1, #cuts - 1 do
		local low, high = cuts[i] + half + 1, cuts[i + 1] - half - 1
		if low <= high then
			local center = math.clamp(0, low, high)
			if math.abs(center) < bestDistance then
				best, bestDistance = center, math.abs(center)
			end
		end
	end
	return { center = best, width = DOOR_WIDTH }
end

-- floor층에서 위로 올라가는 계단이 어느 쪽 벽에 있는지 (-1 = 왼쪽, 1 = 오른쪽)
function HouseRooms.stairSide(floor: number): number
	return if floor % 2 == 1 then -1 else 1
end

function HouseRooms.walls(stage: HouseStages.Stage, floor: number): { Wall }
	return if floor == 1 then groundFloor(stage) else upperFloor(stage, floor)
end

return HouseRooms
