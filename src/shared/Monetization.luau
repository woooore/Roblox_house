--[[
	현질 상품 목록 + 효과 계산.

	⚠️ id 는 Creator Dashboard(create.roblox.com)에서 상품을 만든 뒤 받은 번호로 바꿔야 함.
	   0이면 "준비 중"으로 표시되고 구매 버튼이 안 눌림.
	   robux 는 상점 화면 표시용. 실제 가격은 Creator Dashboard에서 정한 값이 적용됨.

	- 게임패스(PASSES): 한 번 사면 영구
	- 개발자 상품(PRODUCTS): 여러 번 살 수 있는 소모품
]]

local Workspace = game:GetService("Workspace")

local Config = require(script.Parent.Config)
local Events = require(script.Parent.Events)
local Rewards = require(script.Parent.Rewards)

export type Pass = {
	key: string,
	id: number,
	name: string,
	description: string,
	robux: number,
}

-- 상품을 사면 받는 것
export type Contents = {
	coins: number?, -- 코인 지급
	boostMinutes: number?, -- 경험치 2배 부스트 시간
	potion: string?, -- 물약 종류 ("invisible" | "speed")
	potionSeconds: number?, -- 물약 시간 (없으면 Config.POTION_SECONDS)
	shieldMinutes: number?, -- 🛡️ 도난 방지 시간
	partyMinutes: number?, -- 서버 전체 코인 2배 파티 시간
}

export type Bonus = Contents & {
	product: string, -- 이 상품을 사면
	text: string, -- 덤으로 받는 것 (화면 표시)
}

export type Product = Contents & {
	key: string,
	id: number,
	name: string,
	description: string,
	robux: number,
	once: boolean?, -- 계정당 한 번만 파는 상품 (상점에서 "구매 완료"로 바뀜)
}

local Monetization = {}

Monetization.PASSES = {
	{
		key = "VIP",
		id = 2134692257,
		name = "👑 VIP",
		description = "침입 수익 +20% · 10일 출석 선물 2배 · 머리 위 👑 VIP 표시",
		robux = 299,
	},
	{
		key = "PhoenixMount",
		id = 2134199941,
		name = "🔥 불사조 탈것",
		description = "로벅스 전용 최강 탈것! 속도·침입 코인·경험치 +40%",
		robux = 399,
	},
	{
		key = "IncomeX2",
		id = 2134317006,
		name = "💰 수익 2배",
		description = "남의 집에 숨어 있을 때 버는 돈이 영구 2배",
		robux = 199,
	},
	{
		key = "XpX2",
		id = 2134153891,
		name = "⭐ 경험치 2배",
		description = "모든 경험치가 영구 2배 → 레벨업이 빨라져요",
		robux = 149,
	},
	{
		key = "PremiumSkins",
		id = 2134161977,
		name = "✨ 프리미엄 인테리어",
		description = "대리석·황금·네온·유리 벽, 무지개 지붕, 황금 바닥 스킨",
		robux = 149,
	},
	{
		key = "RainbowTrail",
		id = 2134332885,
		name = "🌈 무지개 발자취",
		description = "달릴 때 뒤로 무지개가 따라와요 (숨으면 자동으로 꺼짐)",
		robux = 79,
	},
	{
		key = "StickerCute",
		id = 2134522506,
		name = "🎀 귀여운 스티커팩",
		description = "❤️🌈🐱🐶🌸🧸 스티커를 집 벽에 붙일 수 있어요",
		robux = 49,
	},
	{
		key = "StickerGamer",
		id = 2134261464,
		name = "🎮 게이머 스티커팩",
		description = "🎮👾🏆🔥⚡💎 스티커를 집 벽에 붙일 수 있어요",
		robux = 49,
	},
	{
		key = "BigHouse",
		id = 2134626362,
		name = "📦 가구 자리 +80",
		description = "내 집에 놓을 수 있는 가구가 120개 → 200개",
		robux = 99,
	},
} :: { Pass }

Monetization.PRODUCTS = {
	{
		key = "StarterPack",
		id = 3754277170,
		name = "🎁 스타터 팩 (계정당 1번)",
		description = "코인 30,000 + 경험치 2배 1시간. 처음 시작할 때 딱!",
		robux = 49,
		coins = 30000,
		boostMinutes = 60,
		once = true,
	},
	{
		key = "ServerParty10",
		id = 3754280180,
		name = "🎉 서버 코인 파티 (10분)",
		description = "이 서버의 모두가 10분간 침입 수익 2배! 내 이름이 크게 떠요",
		robux = 99,
		partyMinutes = 10,
	},
	{
		key = "Coins10k",
		id = 3754277562,
		name = "🪙 코인 10,000",
		description = "코인 10,000개 즉시 지급",
		robux = 25,
		coins = 10000,
	},
	{
		key = "Coins60k",
		id = 3754277679,
		name = "💵 코인 60,000",
		description = "코인 60,000개 즉시 지급 (20% 보너스)",
		robux = 125,
		coins = 60000,
	},
	{
		key = "Coins300k",
		id = 3754277873,
		name = "💰 코인 300,000",
		description = "코인 300,000개 즉시 지급 (50% 보너스)",
		robux = 499,
		coins = 300000,
	},
	{
		key = "Coins1M",
		id = 3754278015,
		name = "🏦 코인 1,000,000",
		description = "코인 1,000,000개 즉시 지급 (가장 큰 보너스)",
		robux = 1299,
		coins = 1000000,
	},
	{
		key = "XpBoost30",
		id = 3754278411,
		name = "⚡ 경험치 부스트 30분",
		description = "30분 동안 경험치 2배 (여러 번 사면 시간 누적)",
		robux = 49,
		boostMinutes = 30,
	},
	{
		key = "Invisible60",
		id = 3754279577,
		name = "👻 투명 물약 (1분)",
		description = "1분 동안 투명! 경비견·CCTV·알림벨에 안 걸림 (집주인 몸에 닿으면 잡혀요)",
		robux = 29,
		potion = "invisible",
	},
	{
		key = "Speed60",
		id = 3754278814,
		name = "⚡ 스피드 물약 (1분)",
		description = "1분 동안 이동속도 1.5배",
		robux = 19,
		potion = "speed",
	},
	{
		key = "Speed600",
		id = 3754279160,
		name = "🚀 스피드 물약 (10분)",
		description = "10분 동안 이동속도 1.5배 (1분짜리보다 훨씬 이득)",
		robux = 79,
		potion = "speed",
		potionSeconds = 600,
	},
	{
		key = "XpBoost120",
		id = 3754278578,
		name = "⚡ 경험치 부스트 2시간",
		description = "2시간 동안 경험치 2배 (여러 번 사면 시간 누적)",
		robux = 149,
		boostMinutes = 120,
	},
	{
		key = "Invisible300",
		id = 3754279750,
		name = "👻 투명 물약 (5분)",
		description = "5분 동안 투명! 집주인 몸에 닿으면 잡혀요",
		robux = 99,
		potion = "invisible",
		potionSeconds = 300,
	},
	{
		key = "Shield30",
		id = 3754280006,
		name = "🛡️ 도난 방지 (30분)",
		description = "30분 동안 아무도 내 집 가구를 못 훔쳐가요",
		robux = 99,
		shieldMinutes = 30,
	},
	{
		key = "GrowthPack",
		id = 3754277366,
		name = "🚀 성장 팩 (계정당 1번)",
		description = "코인 150,000 + 경험치 2배 3시간 + 도난 방지 30분",
		robux = 299,
		coins = 150000,
		boostMinutes = 180,
		shieldMinutes = 30,
		once = true,
	},
} :: { Product }

-- 🎁 요일별 보너스: 그날 그 상품을 사면 덤을 더 줌 (1 = 일요일 ~ 7 = 토요일, UTC 기준)
-- 간판·상점에 남은 시간이 표시되고 서버도 그날에만 줌 → 매일 같은 걸 "오늘만" 이라고 쓰지 않기
Monetization.DAILY_BONUS = {
	{ product = "XpBoost120", text = "⚡ 경험치 부스트 30분", boostMinutes = 30 },
	{ product = "Coins10k", text = "🪙 코인 2,000", coins = 2000 },
	{ product = "XpBoost30", text = "⚡ 경험치 부스트 15분", boostMinutes = 15 },
	{ product = "Coins60k", text = "⚡ 경험치 부스트 30분", boostMinutes = 30 },
	{ product = "Speed600", text = "👻 투명 물약 (1분)", potion = "invisible", potionSeconds = 60 },
	{ product = "Shield30", text = "🛡️ 도난 방지 15분", shieldMinutes = 15 },
	{ product = "Coins300k", text = "🎉 서버 코인 파티 (10분)", partyMinutes = 10 },
} :: { Bonus }
Monetization.BONUS_GRACE = 600 -- 자정 직전에 구매 창을 연 사람도 받도록 봐주는 시간 (초)

function Monetization.getProductByKey(key: string): Product?
	for _, product in ipairs(Monetization.PRODUCTS) do
		if product.key == key then
			return product
		end
	end
	return nil
end

-- 오늘의 보너스 상품과 덤
function Monetization.todayBonus(now: number): (Product, Bonus)
	-- 0번째 날(1970-01-01)이 목요일
	local bonus = Monetization.DAILY_BONUS[(Rewards.dayNumber(now) + 4) % 7 + 1]
	return Monetization.getProductByKey(bonus.product) :: Product, bonus
end

-- 지금 이 상품을 사면 받는 덤 (없으면 nil)
function Monetization.bonusFor(key: string, now: number): Bonus?
	local _, bonus = Monetization.todayBonus(now)
	return if bonus.product == key then bonus else nil
end

-- 낮은 가격부터 (같으면 위에 적힌 순서). 상점은 이 순서로 보여줌
function Monetization.byPrice(list: { any }): { any }
	local sorted, order = table.clone(list), {}
	for index, entry in ipairs(list) do
		order[entry] = index
	end
	table.sort(sorted, function(a, b)
		if a.robux ~= b.robux then
			return a.robux < b.robux
		end
		return order[a] < order[b]
	end)
	return sorted
end

-- 같은 내용을 가장 작은 상품으로 따로따로 샀을 때의 로벅스.
-- 상점의 할인 표시는 이 값과 비교한 "진짜" 할인만 보여줌 (없는 정가를 지어내면 안 됨)
function Monetization.worth(product: Product): number
	local function unit(key: string): number
		for _, other in ipairs(Monetization.PRODUCTS) do
			if other.key == key then
				return other.robux
			end
		end
		return 0
	end
	local total = (product.coins or 0) / 10000 * unit("Coins10k")
	total += (product.boostMinutes or 0) / 30 * unit("XpBoost30")
	total += (product.shieldMinutes or 0) / 30 * unit("Shield30")
	if product.potion then
		total += (product.potionSeconds or 60) / 60 * unit(if product.potion == "invisible" then "Invisible60" else "Speed60")
	end
	return math.floor(total + 0.5)
end

-- 할인율 (%). 5% 보다 작으면 0
function Monetization.discountPercent(product: Product): number
	local worth = Monetization.worth(product)
	local percent = if worth > product.robux then math.floor((1 - product.robux / worth) * 100) else 0
	return if percent >= 5 then percent else 0
end

Monetization.VIP_INCOME = 1.2 -- 👑 VIP 침입 수익 배수
Monetization.VIP_DAILY = 2 -- 👑 VIP 10일 출석 선물 배수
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

-- 👥 같은 서버의 친구 보너스 (FriendService)
function Monetization.friendMultiplier(player: Player): number
	return 1 + (player:GetAttribute("FriendPercent") or 0) / 100
end

-- 침입 수익 배수
function Monetization.incomeMultiplier(player: Player): number
	local multiplier = Monetization.friendMultiplier(player)
	if Events.isActive("blackout", Workspace:GetServerTimeNow()) then
		multiplier *= Config.BLACKOUT_INCOME_MULT
	end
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

-- 🛡️ 이 플레이어의 집이 도난 방지 중인지 (컴퓨터 이웃은 항상 false)
function Monetization.isShielded(player: any, now: number): boolean
	local untilTime = if typeof(player) == "Instance" then player:GetAttribute("ShieldUntil") else nil
	return type(untilTime) == "number" and untilTime > now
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
