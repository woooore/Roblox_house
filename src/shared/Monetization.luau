--[[
	현질 상품 목록 + 효과 계산.

	⚠️ id 는 Creator Dashboard(create.roblox.com)에서 상품을 만든 뒤 받은 번호로 바꿔야 함.
	   0이면 "준비 중"으로 표시되고 구매 버튼이 안 눌림.
	   robux 는 상점 화면 표시용. 실제 가격은 Creator Dashboard에서 정한 값이 적용됨.

	- 게임패스(PASSES): 한 번 사면 영구
	- 개발자 상품(PRODUCTS): 여러 번 살 수 있는 소모품
]]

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
}

local Monetization = {}

Monetization.PASSES = {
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
		description = "힘 +5: 무거운 가구를 들어도 덜 느려져요",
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
} :: { Product }

Monetization.STRONG_BONUS = 5 -- 장사 패스 힘 보너스

function Monetization.hasPass(player: Player, key: string): boolean
	return player:GetAttribute("Pass_" .. key) == true
end

function Monetization.incomeMultiplier(player: Player): number
	return if Monetization.hasPass(player, "IncomeX2") then 2 else 1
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
