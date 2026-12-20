--[[
	회전초밥식 가구 컨베이어 벨트 (마을 가운데 마트).

	- 벨트는 마트 안의 직사각형 고리. 가구들이 일정한 속도로 계속 돌아감
	- 위치는 "서버 시간"만으로 계산 → 서버와 모든 클라이언트가 같은 위치를 봄
	  (그래서 움직이는 모델은 각자 화면(클라이언트)에서만 그림 = 부드럽고 서버 부담 없음)
	- 구매 요청이 오면 서버가 지금 그 칸이 플레이어 근처에 있는지 다시 계산해서 확인
]]

local FurnitureCatalog = require(script.Parent.FurnitureCatalog)
local MapLayout = require(script.Parent.MapLayout)

local Conveyor = {}

local mart = MapLayout.MARTS[1]

Conveyor.CENTER = Vector3.new(mart.x, 0, mart.z)
Conveyor.HALF_X = 55 -- 벨트 고리 가로 반
Conveyor.HALF_Z = 24 -- 벨트 고리 세로 반
Conveyor.BELT_WIDTH = 9
Conveyor.BELT_TOP = 1.4 -- 벨트 윗면 높이 (가구가 이 위에 올라감)
Conveyor.SPEED = 4 -- 초당 이동 거리 (stud)
Conveyor.BUY_DISTANCE = 16 -- 이 거리 안에 있어야 구매 가능 (서버 확인용, 지연 여유 포함)

Conveyor.PERIMETER = 4 * (Conveyor.HALF_X + Conveyor.HALF_Z)

-- 벨트에 올라가는 가구 순서: 카탈로그 전체를 두 바퀴 (싼 것/비싼 것이 섞여서 지나감)
local slots: { string } = {}
for _ = 1, 2 do
	for _, def in ipairs(FurnitureCatalog.list) do
		table.insert(slots, def.id)
	end
end
Conveyor.SLOTS = slots

-- 벨트 위 거리(0 ~ 둘레) → 위치, 바깥쪽 방향
local function pointAt(distance: number): (Vector3, Vector3)
	local hx, hz = Conveyor.HALF_X, Conveyor.HALF_Z
	local d = distance % Conveyor.PERIMETER
	local top = 2 * hx
	local right = 2 * hz
	-- 북쪽 변: 서 → 동
	if d < top then
		return Vector3.new(-hx + d, 0, -hz), Vector3.new(0, 0, -1)
	end
	d -= top
	-- 동쪽 변: 북 → 남
	if d < right then
		return Vector3.new(hx, 0, -hz + d), Vector3.new(1, 0, 0)
	end
	d -= right
	-- 남쪽 변: 동 → 서
	if d < top then
		return Vector3.new(hx - d, 0, hz), Vector3.new(0, 0, 1)
	end
	d -= top
	-- 서쪽 변: 남 → 북
	return Vector3.new(-hx, 0, hz - d), Vector3.new(-1, 0, 0)
end

-- slotIndex 번 가구의 지금(serverTime) 위치. 가구 앞면(-Z)이 벨트 바깥(손님 쪽)을 봄
function Conveyor.slotCFrame(slotIndex: number, serverTime: number): CFrame
	local def = FurnitureCatalog.get(Conveyor.SLOTS[slotIndex])
	local height = if def then def.size.Y / 2 else 1
	local spacing = Conveyor.PERIMETER / #Conveyor.SLOTS
	local distance = (slotIndex - 1) * spacing + serverTime * Conveyor.SPEED
	local offset, outward = pointAt(distance)
	local position = Conveyor.CENTER + offset + Vector3.new(0, Conveyor.BELT_TOP + height, 0)
	return CFrame.lookAt(position, position + outward)
end

-- 벨트 네 변 (서버가 벨트 모양 만들 때 사용): 중심, 크기
function Conveyor.beltSegments(): { { center: Vector3, size: Vector3 } }
	local hx, hz, w = Conveyor.HALF_X, Conveyor.HALF_Z, Conveyor.BELT_WIDTH
	local c = Conveyor.CENTER
	local h = Conveyor.BELT_TOP
	return {
		{ center = c + Vector3.new(0, h / 2, -hz), size = Vector3.new(2 * hx + w, h, w) },
		{ center = c + Vector3.new(0, h / 2, hz), size = Vector3.new(2 * hx + w, h, w) },
		{ center = c + Vector3.new(-hx, h / 2, 0), size = Vector3.new(w, h, 2 * hz - w) },
		{ center = c + Vector3.new(hx, h / 2, 0), size = Vector3.new(w, h, 2 * hz - w) },
	}
end

return Conveyor
