--[[
	무료 보상: 📅 10일 출석 선물 + 🎁 하루 한 번 무료 뽑기. 숫자는 여기서 조정.

	- 하루는 UTC 0시(한국 시간 아침 9시)에 바뀜
	- ⚠️ 뽑기는 **무료로만**. 로벅스나 코인을 받고 더 돌리게 하면 "유료 뽑기"가 되어
	  로블록스 규칙(확률 공개, 나라별 제한)과 출시 때 답한 내용이 달라짐
	- 기계 간판의 확률표는 아래 GIFTS 로 자동으로 만들어짐 → 숫자만 바꾸면 간판도 같이 바뀜
]]

export type Gift = {
	coins: number,
	percent: number, -- 확률 (%). 전부 더해서 100
}

local Rewards = {}

local DAY = 86400

-- 출석 1일차 ~ 10일차 코인. 계정당 한 바퀴만 (하루 빠져도 이어서 받음)
Rewards.ATTENDANCE = { 1200, 2200, 3300, 4400, 5500, 6600, 7700, 8800, 9900, 20000 }

Rewards.GIFTS = {
	{ coins = 100000, percent = 1 },
	{ coins = 30000, percent = 4 },
	{ coins = 10000, percent = 10 },
	{ coins = 5000, percent = 25 },
	{ coins = 2000, percent = 60 },
} :: { Gift }

Rewards.JACKPOT = 100000 -- 이 이상이면 대박 (꽃가루)
Rewards.ANNOUNCE_MIN = 30000 -- 이 이상 뽑으면 서버 전체에 알림
Rewards.REVEAL_SECONDS = 1.8 -- 캡슐이 흔들리다가 열리는 시간

-- 기계와 🪧 상품 간판 자리 (집터 기준. 울타리와 도로 사이, 가로등을 피한 곳)
Rewards.MACHINE_OFFSET = Vector3.new(17.5, 0, -32)
Rewards.SIGN_OFFSET = Vector3.new(-17.5, 0, -32)

function Rewards.dayNumber(now: number): number
	return math.floor(now / DAY)
end

-- 다음 날까지 남은 초
function Rewards.secondsUntilTomorrow(now: number): number
	return DAY - math.floor(now) % DAY
end

-- roll: 0 이상 1 미만의 무작위 수
function Rewards.pickGift(roll: number): Gift
	local left = roll * 100
	for _, gift in ipairs(Rewards.GIFTS) do
		if left < gift.percent then
			return gift
		end
		left -= gift.percent
	end
	return Rewards.GIFTS[#Rewards.GIFTS]
end

return Rewards
