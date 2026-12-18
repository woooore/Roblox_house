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
Config.XP_PER_SECOND = 1 -- 침입 성공 시 머문 1초당 경험치
Config.CATCH_DISTANCE = 5 -- 집주인과 도둑이 이 거리 안이면 "닿음"
Config.CATCH_XP = 20 -- 도둑을 잡은 집주인이 받는 경험치
Config.KICK_COOLDOWN = 10 -- 쫓겨난 뒤 같은 집에 다시 못 들어가는 시간 (초)

-- 저장
Config.DATASTORE_NAME = "PlayerData_v1"
Config.AUTOSAVE_INTERVAL = 120 -- 초

function Config.incomePerSecond(level: number): number
	return level * Config.INCOME_PER_LEVEL
end

-- 레벨 n → n+1 에 필요한 경험치: 100, 240, 580, 1380, ...
function Config.xpToNext(level: number): number
	local raw = 100 * 2.4 ^ (level - 1)
	return math.floor(raw / 10 + 0.5) * 10
end

return Config
