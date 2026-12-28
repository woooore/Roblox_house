--[[
	회전초밥식 가구 컨베이어 벨트 (마을 가운데 마트).

	- 벨트 위 24칸. 가격대 4개(싼 것 ~ 비싼 것)가 칸마다 번갈아 → 골고루 섞여서 지나감
	- 5분마다 3칸씩 새 가구로 교체 (전체 약 100종이 돌아가면서 나옴)
	  · 새로 들어온 가구엔 🆕 표시, 그중 하나는 20% 할인 🔥
	- 가끔 🌟 골든 / 🌈 레인보우 가구가 섞임. 골든 러시 이벤트 때는 훨씬 많이
	- 위치·진열 상품·가격은 전부 "서버 시간"만으로 계산 → 서버와 모든 클라이언트가 같은 걸 봄
	- 구매 요청이 오면 서버가 지금 그 칸에 그 가구가 있는지, 플레이어 근처인지 다시 계산해서 확인
]]

local FurnitureCatalog = require(script.Parent.FurnitureCatalog)
local MapLayout = require(script.Parent.MapLayout)
local Events = require(script.Parent.Events)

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

Conveyor.SLOT_COUNT = 24
Conveyor.ROTATE_SECONDS = 300 -- 5분마다
Conveyor.REPLACE_COUNT = 3 -- 3개씩 교체
Conveyor.LIMITED_SLOTS = 2 -- 대정전 이벤트 때 한정 가구가 차지하는 칸 수
Conveyor.SALE_DISCOUNT = 0.2 -- 할인 상품 20% 할인. 판매소(70%)보다 싸지면 사서 되파는 것만으로 이득이라 0.3 미만으로

-- 가격대별 가구 순서 (고정 시드로 섞음 → 서버·클라 모두 같은 순서)
local tierOrder: { { string } } = {}
do
	local random = Random.new(20261221)
	for tier = 1, 4 do
		local ids = {}
		for _, def in ipairs(FurnitureCatalog.byTier[tier]) do
			table.insert(ids, def.id)
		end
		for i = #ids, 2, -1 do
			local j = random:NextInteger(1, i)
			ids[i], ids[j] = ids[j], ids[i]
		end
		tierOrder[tier] = ids
	end
end

-- 지금까지 몇 번째로 교체된 가구가 이 칸에 있는지 (교체 번호 g)
-- 교체는 g = 0, 1, 2, ... 순서로 일어나고, g 번째 교체는 (g % 24 + 1) 번 칸에 들어감
local function replacementNumber(slotIndex: number, serverTime: number): (number, number)
	local epoch = math.floor(serverTime / Conveyor.ROTATE_SECONDS)
	local latest = epoch * Conveyor.REPLACE_COUNT + Conveyor.REPLACE_COUNT - 1
	local g = latest - ((latest - (slotIndex - 1)) % Conveyor.SLOT_COUNT)
	return g, epoch
end

-- 이 칸에 지금 있는 가구 id
function Conveyor.itemAt(slotIndex: number, serverTime: number): string
	if slotIndex <= Conveyor.LIMITED_SLOTS and Events.isActive("blackout", serverTime) then
		return "moon_lamp" -- 🌙 대정전 한정 가구
	end
	local g = replacementNumber(slotIndex, serverTime)
	local tier = g % 4 + 1 -- 칸마다 가격대가 번갈아
	local list = tierOrder[tier]
	return list[math.floor(g / 4) % #list + 1]
end

-- 이 칸의 가구가 특별 가구인지 ("gold" | "rainbow" | nil). 시드가 같아서 서버·클라 결과가 같음
function Conveyor.variantAt(slotIndex: number, serverTime: number): string?
	local g, epoch = replacementNumber(slotIndex, serverTime)
	local rush = Events.isActive("golden", serverTime)
	-- 골든 러시 때는 5분마다 24칸을 전부 다시 뽑음
	local seed = if rush then epoch * Conveyor.SLOT_COUNT + slotIndex else g
	local roll = Random.new(seed % 1000000007):NextNumber()
	for _, variant in ipairs({ "rainbow", "gold" }) do
		local info = FurnitureCatalog.VARIANTS[variant]
		local chance = if rush then info.eventChance else info.chance
		if roll < chance then
			return variant
		end
		roll -= chance
	end
	return nil
end

-- 이 칸에 지금 있는 가구 (특별 가구면 이름·가격이 바뀐 것)
function Conveyor.defAt(slotIndex: number, serverTime: number): FurnitureCatalog.ItemDef?
	return FurnitureCatalog.get(Conveyor.itemAt(slotIndex, serverTime), Conveyor.variantAt(slotIndex, serverTime))
end

-- 🆕 이번 5분에 새로 들어온 가구인지 / 🔥 할인 중인지
function Conveyor.isNew(slotIndex: number, serverTime: number): boolean
	local g, epoch = replacementNumber(slotIndex, serverTime)
	return g >= epoch * Conveyor.REPLACE_COUNT
end

function Conveyor.isSale(slotIndex: number, serverTime: number): boolean
	local g, epoch = replacementNumber(slotIndex, serverTime)
	return g == epoch * Conveyor.REPLACE_COUNT + Conveyor.REPLACE_COUNT - 1
end

function Conveyor.priceAt(slotIndex: number, serverTime: number): number
	local def = Conveyor.defAt(slotIndex, serverTime)
	if not def then
		return math.huge
	end
	if Conveyor.isSale(slotIndex, serverTime) then
		return math.floor(def.price * (1 - Conveyor.SALE_DISCOUNT))
	end
	return def.price
end

-- 다음 교체까지 남은 초
function Conveyor.secondsToNextRotation(serverTime: number): number
	return Conveyor.ROTATE_SECONDS - (serverTime % Conveyor.ROTATE_SECONDS)
end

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
	local def = FurnitureCatalog.get(Conveyor.itemAt(slotIndex, serverTime))
	local height = if def then def.size.Y / 2 else 1
	local spacing = Conveyor.PERIMETER / Conveyor.SLOT_COUNT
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
