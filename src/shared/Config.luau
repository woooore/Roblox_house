--[[
	게임 밸런스/설정 값 모음.
	숫자를 바꾸고 싶으면 여기만 고치면 됨.
]]

local Config = {}

-- 화폐
Config.CURRENCY_NAME = "코인"
Config.STARTING_MONEY = 1000

-- 집(플롯)
Config.PLOT_COUNT = 12 -- 서버 최대 인원과 동일하게
Config.PLOT_SIZE = 60 -- 한 변 길이 (stud)
Config.PLOT_RING_RADIUS = 150 -- 맵 중앙에서 집까지 거리
Config.PLOT_ZONE_HEIGHT = 60 -- 이 높이 안에 있어야 "집 안"으로 판정

-- 침입
Config.INCOME_PER_LEVEL = 100 -- 침입 중 초당 수익 = 레벨 × 이 값
Config.XP_PER_SECOND = 1 -- 침입 중 1초당 쌓이는 경험치 (나가면 확정, 잡히면 집주인에게)
Config.CATCH_DISTANCE = 5 -- 집주인과 도둑이 이 거리 안이면 "닿음"
Config.CATCH_XP = 20 -- 도둑을 잡은 집주인이 받는 경험치
Config.KICK_COOLDOWN = 10 -- 쫓겨난 뒤 같은 집에 다시 못 들어가는 시간 (초)

-- 가구 들기
Config.BASE_WALKSPEED = 16
Config.BASE_JUMP_POWER = 50
Config.BASE_JUMP_HEIGHT = 7.2
Config.BASE_STRENGTH = 0 -- 힘. 나중에 레벨/게임패스로 올릴 수 있게
Config.WEIGHT_SLOWDOWN = 0.05 -- (무게 - 힘) 1당 5% 느려짐
Config.MIN_SPEED_FACTOR = 0.25 -- 아무리 무거워도 최소 25% 속도
Config.BUMP_DISTANCE = 4 -- 들고 있는 사람과 이 거리 안으로 부딪히면 떨어뜨림
Config.BUMP_IMMUNITY = 3 -- 물건을 든 직후 이 시간 동안은 부딪혀도 안 떨어뜨림
Config.REPICKUP_COOLDOWN = 2 -- 떨어뜨린 사람은 이 시간 동안 못 주움 (부딪힌 사람에게 기회)
Config.DROPPED_DESPAWN = 300 -- 길바닥에 떨어진 가구는 5분 뒤 사라짐

-- 가구 훔치기
Config.STEAL_HOLD_BASE = 0.6 -- 훔치기 키를 꾹 눌러야 하는 기본 시간 (초)
Config.STEAL_HOLD_PER_WEIGHT = 0.15 -- 무게 1당 추가 시간 → 황금 동상(18)은 3.3초
Config.STEAL_XP_PER_WEIGHT = 10 -- 훔친 가구를 내 집에 놓으면 무게 × 10 XP (최소 10)

-- 집 꾸미기 경험치 (집이 커지고 가구가 많아질수록 레벨업)
Config.PURCHASE_XP_RATE = 0.01 -- 가구 구매: 가격의 1% (최소 5) → 침대 80, 황금 동상 2000
Config.UPGRADE_XP_RATE = 0.02 -- 집 확장: 가격의 2% → 오두막 100, 원룸 600, 2층 3000, 저택 16000

-- 경비 시스템
Config.CCTV_INTERVAL = 15 -- CCTV가 도둑 위치를 집주인에게 보여주는 주기 (초)
Config.CCTV_SHOW_TIME = 3 -- 한 번 보여줄 때 표시 시간 (초)
Config.DOG_SPEED = 13 -- 경비견 속도 (플레이어 기본 16보다 느림, 무거운 걸 들면 잡힘)
Config.DOG_CATCH_DISTANCE = 3.5

-- 현질 테스트
-- true로 바꾸면 Studio에서만 모든 게임패스를 가진 것처럼 테스트 가능 (실제 서버에선 무시됨)
Config.STUDIO_GRANT_ALL_PASSES = false

-- 저장
Config.DATASTORE_NAME = "PlayerData_v1"
Config.AUTOSAVE_INTERVAL = 120 -- 초

function Config.incomePerSecond(level: number): number
	return level * Config.INCOME_PER_LEVEL
end

-- 무게/힘에 따른 이동속도 배율 (0.25 ~ 1)
function Config.speedFactor(weight: number, strength: number): number
	local factor = 1 - math.max(0, weight - strength) * Config.WEIGHT_SLOWDOWN
	return math.clamp(factor, Config.MIN_SPEED_FACTOR, 1)
end

function Config.stealHoldDuration(weight: number): number
	return Config.STEAL_HOLD_BASE + weight * Config.STEAL_HOLD_PER_WEIGHT
end

function Config.stealXp(weight: number): number
	return math.max(10, weight * Config.STEAL_XP_PER_WEIGHT)
end

function Config.purchaseXp(price: number): number
	return math.max(5, math.floor(price * Config.PURCHASE_XP_RATE))
end

function Config.upgradeXp(price: number): number
	return math.floor(price * Config.UPGRADE_XP_RATE)
end

-- 레벨 n → n+1 에 필요한 경험치: 100, 240, 580, 1380, ...
function Config.xpToNext(level: number): number
	local raw = 100 * 2.4 ^ (level - 1)
	return math.floor(raw / 10 + 0.5) * 10
end

return Config
