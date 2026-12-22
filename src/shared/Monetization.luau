--[[
	현질 상품 목록 + 효과 계산.

	⚠️ id 는 Creator Dashboard(create.roblox.com)에서 상품을 만든 뒤 받은 번호로 바꿔야 함.
	   0이면 "준비 중"으로 표시되고 구매 버튼이 안 눌림.
	   robux 는 상점 화면 표시용. 실제 가격은 Creator Dashboard에서 정한 값이 적용됨.

	- 게임패스(PASSES): 한 번 사면 영구
	- 개발자 상품(PRODUCTS): 여러 번 살 수 있는 소모품
]]

local Workspace = game:GetService("Workspace")

export type Pass = {
	key: string,
	id: number,
	name: string,
	description: string,
	robux: number,
}

export type Product = {
	key: string,
	id: number,
	name: string,
	description: string,
	robux: number,
	coins: number?, -- 코인 지급
	boostMinutes: number?, -- 경험치 2배 부스트 시간
	potion: string?, -- 물약 종류 ("invisible" | "speed")
	potionSeconds: number?, -- 물약 시간 (없으면 Config.POTION_SECONDS)
	partyMinutes: number?, -- 서버 전체 코인 2배 파티 시간
	once: boolean?, -- 계정당 한 번만 파는 상품 (상점에서 "구매 완료"로 바뀜)
}

local Monetization = {}

Monetization.PASSES = {
	{
		key = "VIP",
		id = 0,
		name = "👑 VIP",
		description = "침입 수익 +20% · 출석 보상 2배 · 머리 위 👑 VIP 표시",
		robux = 299,
	},
	{
		key = "PhoenixMount",
		id = 0,
		name = "🔥 불사조 탈것",
		description = "로벅스 전용 최강 탈것! 속도·침입 코인·경험치 +40%",
		robux = 399,
	},
	{
		key = "IncomeX2",
		id = 0,
		name = "💰 수익 2배",
		description = "남의 집에 숨어 있을 때 버는 돈이 영구 2배",
		robux = 199,
	},
	{
		key = "XpX2",
		id = 0,
		name = "⭐ 경험치 2배",
		description = "모든 경험치가 영구 2배 → 레벨업이 빨라져요",
		robux = 149,
	},
	{
		key = "Strong",
		id = 0,
		name = "💪 장사",
		description = "힘 +5: 훔친 무거운 가구를 들고도 덜 느려져요",
		robux = 99,
	},
	{
		key = "PremiumSkins",
		id = 0,
		name = "✨ 프리미엄 인테리어",
		description = "대리석·황금·네온·유리 벽, 무지개 지붕, 황금 바닥 스킨",
		robux = 149,
	},
	{
		key = "RainbowTrail",
		id = 0,
		name = "🌈 무지개 발자취",
		description = "달릴 때 뒤로 무지개가 따라와요 (숨으면 자동으로 꺼짐)",
		robux = 79,
	},
	{
		key = "StickerCute",
		id = 0,
		name = "🎀 귀여운 스티커팩",
		description = "❤️🌈🐱🐶🌸🧸 스티커를 집 벽에 붙일 수 있어요",
		robux = 49,
	},
	{
		key = "StickerGamer",
		id = 0,
		name = "🎮 게이머 스티커팩",
		description = "🎮👾🏆🔥⚡💎 스티커를 집 벽에 붙일 수 있어요",
		robux = 49,
	},
} :: { Pass }

Monetization.PRODUCTS = {
	{
		key = "StarterPack",
		id = 0,
		name = "🎁 스타터 팩 (계정당 1번)",
		description = "코인 30,000 + 경험치 2배 1시간. 처음 시작할 때 딱!",
		robux = 49,
		coins = 30000,
		boostMinutes = 60,
		once = true,
	},
	{
		key = "ServerParty10",
		id = 0,
		name = "🎉 서버 코인 파티 (10분)",
		description = "이 서버의 모두가 10분간 침입 수익 2배! 내 이름이 크게 떠요",
		robux = 99,
		partyMinutes = 10,
	},
	{
		key = "Coins10k",
		id = 0,
		name = "🪙 코인 10,000",
		description = "코인 10,000개 즉시 지급",
		robux = 25,
		coins = 10000,
	},
	{
		key = "Coins60k",
		id = 0,
		name = "💵 코인 60,000",
		description = "코인 60,000개 즉시 지급 (20% 보너스)",
		robux = 125,
		coins = 60000,
	},
	{
		key = "Coins300k",
		id = 0,
		name = "💰 코인 300,000",
		description = "코인 300,000개 즉시 지급 (50% 보너스)",
		robux = 499,
		coins = 300000,
	},
	{
		key = "Coins1M",
		id = 0,
		name = "🏦 코인 1,000,000",
		description = "코인 1,000,000개 즉시 지급 (가장 큰 보너스)",
		robux = 1299,
		coins = 1000000,
	},
	{
		key = "XpBoost30",
		id = 0,
		name = "⚡ 경험치 부스트 30분",
		description = "30분 동안 경험치 2배 (여러 번 사면 시간 누적)",
		robux = 49,
		boostMinutes = 30,
	},
	{
		key = "Invisible60",
		id = 0,
		name = "👻 투명 물약 (1분)",
		description = "1분 동안 투명! 경비견·CCTV·알림벨에 안 걸림 (집주인 몸에 닿으면 잡혀요)",
		robux = 29,
		potion = "invisible",
	},
	{
		key = "Speed60",
		id = 0,
		name = "⚡ 스피드 물약 (1분)",
		description = "1분 동안 이동속도 1.5배",
		robux = 19,
		potion = "speed",
	},
	{
		key = "Speed600",
		id = 0,
		name = "🚀 스피드 물약 (10분)",
		description = "10분 동안 이동속도 1.5배 (1분짜리보다 훨씬 이득)",
		robux = 79,
		potion = "speed",
		potionSeconds = 600,
	},
} :: { Product }

Monetization.STRONG_BONUS = 5 -- 장사 패스 힘 보너스
Monetization.VIP_INCOME = 1.2 -- 👑 VIP 침입 수익 배수
Monetization.VIP_DAILY = 2 -- 👑 VIP 출석 보상 배수
Monetization.PARTY_INCOME = 2 -- 🎉 서버 코인 파티 수익 배수

function Monetization.hasPass(player: Player, key: string): boolean
	return player:GetAttribute("Pass_" .. key) == true
end

-- 🎉 서버 코인 파티 남은 시간 (초). 안 열려 있으면 0
function Monetization.partyRemaining(): number
	local untilTime = Workspace:GetAttribute("PartyUntil")
	if type(untilTime) ~= "number" then
		return 0
	end
	return math.max(0, untilTime - Workspace:GetServerTimeNow())
end

function Monetization.incomeMultiplier(player: Player): number
	local multiplier = 1
	if Monetization.hasPass(player, "IncomeX2") then
		multiplier *= 2
	end
	if Monetization.hasPass(player, "VIP") then
		multiplier *= Monetization.VIP_INCOME
	end
	if Monetization.partyRemaining() > 0 then
		multiplier *= Monetization.PARTY_INCOME
	end
	return multiplier
end

-- now: 서버는 os.time(), 클라이언트는 workspace:GetServerTimeNow()
function Monetization.xpMultiplier(player: Player, now: number): number
	local multiplier = 1
	if Monetization.hasPass(player, "XpX2") then
		multiplier *= 2
	end
	local boostUntil = player:GetAttribute("XpBoostUntil")
	if type(boostUntil) == "number" and boostUntil > now then
		multiplier *= 2
	end
	return multiplier
end

function Monetization.getPassById(id: number): Pass?
	for _, pass in ipairs(Monetization.PASSES) do
		if pass.id == id and id ~= 0 then
			return pass
		end
	end
	return nil
end

function Monetization.getProductById(id: number): Product?
	for _, product in ipairs(Monetization.PRODUCTS) do
		if product.id == id and id ~= 0 then
			return product
		end
	end
	return nil
end

return Monetization
