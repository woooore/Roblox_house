--[[
	게임 밸런스/설정 값 모음.
	숫자를 바꾸고 싶으면 여기만 고치면 됨.
]]

local Config = {}

-- 화폐
Config.CURRENCY_NAME = "코인"
Config.STARTING_MONEY = 3000

-- 집(플롯)
-- 집터 위치/개수는 MapLayout.luau (12곳 = 서버 최대 인원)
Config.PLOT_SIZE = 60 -- 한 변 길이 (stud)
Config.PLOT_ZONE_HEIGHT = 60 -- 이 높이 안에 있어야 "집 안"으로 판정

-- 침입
Config.INCOME_PER_LEVEL = 100 -- 침입 중 초당 수익 = 레벨 × 이 값
Config.XP_PER_SECOND = 2 -- 침입 중 1초당 쌓이는 경험치 (나가면 확정, 잡히면 집주인에게)
Config.OWNER_HOME_XP_MULT = 2 -- 집주인도 같은 집 안에 있는 동안 침입 경험치 배수 (위험한 만큼 보상)
Config.CATCH_DISTANCE = 5 -- 집주인과 도둑이 이 거리 안이면 "닿음"
Config.CATCH_XP = 40 -- 도둑을 잡은 집주인이 받는 경험치 (+ 도둑이 쌓던 경험치)
Config.KICK_COOLDOWN = 10 -- 쫓겨난 뒤 같은 집에 다시 못 들어가는 시간 (초)

-- 가구 들기
Config.BASE_WALKSPEED = 16 -- 1레벨 이동속도
Config.LEVEL_SPEED_BONUS_MAX = 20 -- 레벨이 오를수록 최대 +20(속도 36)까지 점점 빨라짐 (무한히 가까워지기만 함)
Config.LEVEL_SPEED_GROWTH = 0.975 -- 작을수록 빨리 빨라짐. 10레벨 약 20.1, 30레벨 약 26.4, 65레벨 약 32.0(1레벨의 2배), 100레벨 약 34.4
Config.BASE_JUMP_POWER = 50
Config.BASE_JUMP_HEIGHT = 7.2
Config.WEIGHT_SLOWDOWN = 0.05 -- 훔친 가구: 무게 1당 5% 느려짐 (내 가구는 안 느려짐)
Config.MIN_SPEED_FACTOR = 0.25 -- 아무리 무거워도 최소 25% 속도
Config.BUMP_DISTANCE = 4 -- 들고 있는 사람과 이 거리 안으로 부딪히면 떨어뜨림
Config.BUMP_IMMUNITY = 3 -- 물건을 든 직후 이 시간 동안은 부딪혀도 안 떨어뜨림
Config.REPICKUP_COOLDOWN = 2 -- 떨어뜨린 사람은 이 시간 동안 못 주움 (부딪힌 사람에게 기회)
Config.DROPPED_DESPAWN = 300 -- 길바닥에 떨어진 가구는 5분 뒤 사라짐

Config.EXTRA_FURNITURE = 80 -- 📦 가구 자리 게임패스가 있으면 이만큼 더
Config.MAX_FURNITURE = 120 -- 한 집에 놓을 수 있는 가구 수 (너무 많으면 휴대폰에서 느려짐)

-- 가구 훔치기
Config.STEAL_HOLD_BASE = 0.6 -- 훔치기 키를 꾹 눌러야 하는 기본 시간 (초)
Config.STEAL_HOLD_PER_WEIGHT = 0.15 -- 무게 1당 추가 시간 → 황금 동상(18)은 3.3초
Config.STEAL_XP_PER_WEIGHT = 20 -- 훔친 가구를 내 집에 놓으면 무게 × 20 XP (최소 20)

-- 집 꾸미기 경험치 (집이 커지고 가구가 많아질수록 레벨업)
Config.PURCHASE_XP_RATE = 0.02 -- 가구 구매: 가격의 2% (최소 10) → 침대 160, 황금 동상 4000
-- 집 확장 경험치는 HouseStages.luau 의 단계별 level 로 정함 (10단계 집 ≈ 100레벨, 20단계 집 ≈ 300레벨)

-- 경비 시스템
Config.CCTV_INTERVAL = 15 -- CCTV가 도둑 위치를 집주인에게 보여주는 주기 (초)
Config.CCTV_SHOW_TIME = 3 -- 한 번 보여줄 때 표시 시간 (초)
Config.DOG_SPEED = 13 -- 경비견 속도 (플레이어 기본 16보다 느림, 무거운 걸 들면 잡힘)
Config.DOG_CATCH_DISTANCE = 3.5

-- 🤖 컴퓨터 이웃 (NeighborService): 사람이 적어도 훔치고 도망칠 수 있게, 15단계 집에 두 명이 살면서 돌아다니고 도둑을 잡음
Config.NEIGHBOR = true
Config.NEIGHBOR_CHASE_RATE = 0.96 -- 쫓아올 때 속도 = 그 도둑의 레벨 속도 × 이 값 (1 보다 작아야 빈손으로 도망칠 수 있음)
Config.NEIGHBOR_SEARCH_CHANCE = 0.2 -- 집을 돌아다니다가 가구를 조사해 볼 확률
Config.NEIGHBOR_ALERT_SEARCH_CHANCE = 0.75 -- 도둑이 들었을 때 가구를 조사할 확률
Config.NEIGHBOR_GUESS_CHANCE = 0.5 -- 이웃 눈앞에서 숨으면 어디 숨었는지 바로 눈치챌 확률
Config.NEIGHBOR_HOME_MIN = 60 -- 집에 머무는 시간 (초). 이 시간이 지나면 마을로 산책을 나감
Config.NEIGHBOR_HOME_MAX = 110
Config.NEIGHBOR_RESTOCK = 300 -- 훔쳐 간 가구가 다시 생기는 시간 (초)
Config.NEIGHBOR_RESTOCK_PER_COIN = 0.01 -- 가격 1코인당 추가 시간 → 피아노(6만)는 10분 더
Config.NEIGHBOR_DOG = false -- true 면 이웃집에 🐕 경비견도 있음 (경비견을 혼자 시험해 볼 때)

-- 🏠 집에 놓은 가구가 버는 코인
Config.HOME_INCOME_SHARE = 0.25 -- 상한 = 침입 수익의 25%. 1 보다 훨씬 작아야 사람들이 남의 집에 감

-- 👥 같은 서버의 친구 1명당 코인 보너스 (%)
Config.FRIEND_PERCENT = 10
Config.FRIEND_MAX = 3

-- 🎉 토요일 이벤트 (일정은 Events.luau)
Config.CROWN_PER_LEVEL = 50 -- 👑 왕관을 쓰고 있을 때 초당 코인 = 레벨 × 이 값
Config.CROWN_SPEED = 0.88 -- 👑 왕관을 쓰면 이만큼 느려짐 (쫓는 사람이 따라잡을 수 있게)
Config.BLACKOUT_INCOME_MULT = 1.5 -- 🌙 대정전 때 침입 수익 (밤 1.5배와 곱해짐)
-- 이벤트 미리 해보기 (Studio 에서만 적용. "" 이면 실제 일정대로)
-- "crown" 왕관 뺏기 | "golden" 골든 러시 | "ufo" UFO 습격 | "blackout" 대정전 | "all" 2분마다 차례로
Config.EVENT_TEST = ""

-- 📅 출석 선물·🎁 무료 뽑기 숫자는 Rewards.luau

-- 낮/밤: 하루(24시간)가 몇 분에 지나가는지. 밤(19시~6시)엔 침입 수익 보너스
Config.DAY_LENGTH_MINUTES = 12
Config.NIGHT_INCOME_MULT = 1.5

-- 물약 (유료 상품)
Config.SELL_RATE = 0.7 -- 💵 판매소: 원래 가격의 70%
Config.EGG_REWARD = 5000 -- 🦆 이스터에그 보상 코인 (계정당 한 번)
Config.POTION_SECONDS = 60
Config.SPEED_POTION_MULT = 1.5

-- 현질 테스트: true로 바꾸면 Studio에서만 모든 게임패스를 가진 것처럼 테스트 가능 (실제 서버에선 무시됨)
Config.STUDIO_GRANT_ALL_PASSES = false
-- 다른 나라 화면 미리 보기 (Studio 에서만. "" 이면 내 로블록스 언어대로)
-- "en" 영어 | "ja" 일본어 | "es" 스페인어 | "pt" 포르투갈어 | "id" 인도네시아어 | "ko" 한국어
Config.TEST_LANGUAGE = ""
-- 계절 미리 보기 (Studio 에서만 적용. "" 이면 실제 날짜대로)
-- "spring" 봄 | "summer" 여름 | "autumn" 가을 | "winter" 겨울 | "christmas" 크리스마스
Config.SEASON_TEST = ""
-- 테스트용: Studio 에서 플레이할 때만 코인 무제한 (돈이 줄지 않음). 실제 서버에는 영향 없음
-- 돈 걱정 없이 테스트하고 싶을 때만 true (출시 확인은 false 로: 시작 코인부터 실제와 똑같이)
Config.STUDIO_UNLIMITED_MONEY = false

-- 저장
-- 저장소 이름. Studio 에서는 뒤에 "_Studio" 가 붙어서 테스트 기록이 실제 게임에 안 섞임
-- (주의) 출시한 뒤에 이 이름을 바꾸면 모든 플레이어의 기록이 처음부터 시작됨!
Config.DATASTORE_NAME = "StealHome_v1"
Config.LOCK_SECONDS = 300 -- 다른 서버가 이 시간 안에 저장한 적이 있으면 "아직 사용 중"으로 봄 (자동 저장 간격보다 길게)
Config.AUTOSAVE_INTERVAL = 120 -- 초

function Config.incomePerSecond(level: number): number
	return level * Config.INCOME_PER_LEVEL
end

-- 🏠 집 가구 수익의 상한 (초당). 같은 레벨 침입 수익보다 항상 적음
function Config.homeIncomeCap(level: number): number
	return Config.incomePerSecond(level) * Config.HOME_INCOME_SHARE
end

-- 훔친 가구 무게에 따른 이동속도 배율 (0.25 ~ 1)
function Config.speedFactor(weight: number): number
	local factor = 1 - weight * Config.WEIGHT_SLOWDOWN
	return math.clamp(factor, Config.MIN_SPEED_FACTOR, 1)
end

function Config.sellPrice(price: number): number
	return math.floor(price * Config.SELL_RATE + 0.5)
end

function Config.stealHoldDuration(weight: number): number
	return Config.STEAL_HOLD_BASE + weight * Config.STEAL_HOLD_PER_WEIGHT
end

function Config.stealXp(weight: number): number
	return math.max(20, weight * Config.STEAL_XP_PER_WEIGHT)
end

function Config.purchaseXp(price: number): number
	return math.max(10, math.floor(price * Config.PURCHASE_XP_RATE))
end

-- 레벨 n → n+1 에 필요한 경험치 (레벨 제한 없음)
-- 30, 50, 90, 130, 190, 260, 330, 420, 510, 570(10레벨) ... 1680(20레벨) ... 6890(50레벨)
function Config.xpToNext(level: number): number
	local raw = 30 + 20 * (level - 1) ^ 1.5
	return math.floor(raw / 10 + 0.5) * 10
end

-- 1레벨에서 이 레벨이 되기까지 필요한 경험치 전부
function Config.totalXpForLevel(level: number): number
	local total = 0
	for l = 1, level - 1 do
		total += Config.xpToNext(l)
	end
	return total
end

-- 밤인지 (Lighting.ClockTime 기준)
function Config.isNight(clockTime: number): boolean
	return clockTime >= 19 or clockTime < 6
end

-- 레벨별 기본 이동속도 (가구를 들면 여기에 무게 배율이 곱해짐)
function Config.levelWalkSpeed(level: number): number
	local bonus = Config.LEVEL_SPEED_BONUS_MAX * (1 - Config.LEVEL_SPEED_GROWTH ^ (level - 1))
	return Config.BASE_WALKSPEED + bonus
end

return Config
