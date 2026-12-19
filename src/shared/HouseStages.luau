--[[
	집 확장 단계. 가격·크기·경비 시스템을 여기서 조정.

	경비 종류:
	- doorbell : 🔔 현관 알림벨 — 누가 집에 들어오면 집주인에게 알림
	- cctv     : 📹 CCTV — 도둑 위치(숨은 가구 포함)를 집주인 화면에 잠깐 표시
	- dog      : 🐕 경비견 — 집 안 도둑을 쫓아가서 닿으면 잡음
]]

export type Stage = {
	name: string,
	price: number,
	width: number, -- 건물 가로 (0이면 건물 없음)
	depth: number, -- 건물 세로
	height: number,
	wallColor: Color3,
	wallMaterial: Enum.Material,
	roofColor: Color3,
	security: { string },
}

local RGB = Color3.fromRGB

local stages: { Stage } = {
	-- [1] = 0단계
	{
		name = "공터 + 개집",
		price = 0,
		width = 0,
		depth = 0,
		height = 0,
		wallColor = RGB(0, 0, 0),
		wallMaterial = Enum.Material.Plastic,
		roofColor = RGB(0, 0, 0),
		security = {},
	},
	{
		name = "작은 오두막",
		price = 5000,
		width = 20,
		depth = 18,
		height = 9,
		wallColor = RGB(150, 105, 65),
		wallMaterial = Enum.Material.WoodPlanks,
		roofColor = RGB(110, 70, 45),
		security = {},
	},
	{
		name = "원룸 주택",
		price = 30000,
		width = 30,
		depth = 24,
		height = 10,
		wallColor = RGB(190, 100, 80),
		wallMaterial = Enum.Material.Brick,
		roofColor = RGB(80, 80, 90),
		security = { "doorbell" },
	},
	{
		name = "2층 주택",
		price = 150000,
		width = 38,
		depth = 30,
		height = 18,
		wallColor = RGB(235, 235, 225),
		wallMaterial = Enum.Material.Concrete,
		roofColor = RGB(60, 90, 140),
		security = { "doorbell", "cctv" },
	},
	{
		name = "저택",
		price = 800000,
		width = 50,
		depth = 44,
		height = 20,
		wallColor = RGB(245, 240, 230),
		wallMaterial = Enum.Material.Marble,
		roofColor = RGB(40, 40, 50),
		security = { "doorbell", "cctv", "dog" },
	},
}

local HouseStages = {}

HouseStages.MAX = #stages - 1

-- stage는 0부터 시작
function HouseStages.get(stage: number): Stage
	return stages[math.clamp(stage, 0, HouseStages.MAX) + 1]
end

function HouseStages.has(stage: number, security: string): boolean
	return table.find(HouseStages.get(stage).security, security) ~= nil
end

HouseStages.SECURITY_NAMES = {
	doorbell = "🔔 현관 알림벨",
	cctv = "📹 CCTV",
	dog = "🐕 경비견",
}

return HouseStages
