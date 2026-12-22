--[[
	집 확장 20단계 (코드 번호 0 ~ 19, 화면에는 1 ~ 20단계). 가격·크기·재질·층수·경비 시스템을 여기서 조정.
	서버(HouseService: 건물 짓기, IntrusionService: 집 안인지 판정)와 클라이언트가 같이 씀.

	- 처음엔 사람이 들어갈 수 있는 작은 나무집(0단계)으로 시작
	- 올라갈수록 나무 → 벽돌 → 모던 → 2층 → 대저택(10단계) → 3층(15단계) → 성·궁전, 단계마다 가로·세로도 조금씩 커짐
	- 제일 큰 집(54×38)도 집터(60×60) 앞쪽 약 19칸은 앞마당으로 남음
	- level: 집 확장만으로 도달하는 대략적인 레벨. 확장 경험치는 여기에 맞춰 자동 계산 (upgradeXp)
	- 방 나누기는 HouseRooms.luau
	- 현질로 코인을 사도 금방 끝나지 않게 가격이 가파르게 오름

	경비 종류:
	- doorbell : 🔔 현관 알림벨 — 누가 집에 들어오면 집주인에게 알림
	- cctv     : 📹 CCTV — 도둑 위치(숨은 가구 포함)를 집주인 화면에 잠깐 표시
	- dog      : 🐕 경비견 — 짖으면서 집주인에게 알리고, 도둑을 쫓아가서 잡음
]]

export type Stage = {
	name: string,
	price: number,
	level: number, -- 이 집까지 확장하면 대략 되는 레벨 (확장 경험치만으로)
	width: number, -- 건물 가로
	depth: number, -- 건물 세로
	floors: number, -- 1 ~ 3
	floorHeight: number, -- 한 층 높이
	wallColor: Color3,
	wallMaterial: Enum.Material,
	trimColor: Color3, -- 문틀·모서리 기둥·띠 색
	roofColor: Color3,
	roofStyle: string, -- "gable" (뾰족 지붕) | "flat" (평평한 지붕)
	windows: string, -- "small" | "big" (모던 통유리)
	extras: { string }, -- "chimney" | "balcony" | "pillars" | "towers" | "lights"
	security: { string },
}

local Config = require(script.Parent.Config)

local RGB = Color3.fromRGB
local M = Enum.Material

local stages: { Stage } = {
	{ -- 0
		name = "작은 나무집",
		price = 0,
		level = 1,
		width = 14,
		depth = 12,
		floors = 1,
		floorHeight = 9,
		wallColor = RGB(165, 120, 75),
		wallMaterial = M.WoodPlanks,
		trimColor = RGB(110, 75, 45),
		roofColor = RGB(150, 60, 45),
		roofStyle = "gable",
		windows = "small",
		extras = {},
		security = {},
	},
	{ -- 1
		name = "통나무 오두막",
		price = 5000,
		level = 5,
		width = 18,
		depth = 14,
		floors = 1,
		floorHeight = 9,
		wallColor = RGB(130, 85, 50),
		wallMaterial = M.Wood,
		trimColor = RGB(85, 55, 35),
		roofColor = RGB(90, 60, 40),
		roofStyle = "gable",
		windows = "small",
		extras = { "chimney" },
		security = {},
	},
	{ -- 2
		name = "벽돌집",
		price = 20000,
		level = 10,
		width = 22,
		depth = 16,
		floors = 1,
		floorHeight = 10,
		wallColor = RGB(175, 85, 65),
		wallMaterial = M.Brick,
		trimColor = RGB(235, 230, 220),
		roofColor = RGB(70, 70, 80),
		roofStyle = "gable",
		windows = "small",
		extras = {},
		security = { "doorbell" },
	},
	{ -- 3
		name = "큰 벽돌집",
		price = 50000,
		level = 17,
		width = 26,
		depth = 18,
		floors = 1,
		floorHeight = 10,
		wallColor = RGB(150, 70, 55),
		wallMaterial = M.Brick,
		trimColor = RGB(240, 235, 225),
		roofColor = RGB(55, 60, 70),
		roofStyle = "gable",
		windows = "small",
		extras = { "chimney" },
		security = { "doorbell" },
	},
	{ -- 4
		name = "타운하우스",
		price = 120000,
		level = 26,
		width = 28,
		depth = 20,
		floors = 1,
		floorHeight = 11,
		wallColor = RGB(235, 220, 190),
		wallMaterial = M.Plaster,
		trimColor = RGB(90, 110, 140),
		roofColor = RGB(60, 90, 130),
		roofStyle = "gable",
		windows = "small",
		extras = { "lights" },
		security = { "doorbell", "cctv" },
	},
	{ -- 5
		name = "모던 하우스",
		price = 250000,
		level = 36,
		width = 31,
		depth = 22,
		floors = 1,
		floorHeight = 11,
		wallColor = RGB(240, 240, 238),
		wallMaterial = M.Concrete,
		trimColor = RGB(45, 45, 50),
		roofColor = RGB(45, 45, 50),
		roofStyle = "flat",
		windows = "big",
		extras = { "lights" },
		security = { "doorbell", "cctv" },
	},
	{ -- 6
		name = "2층 주택",
		price = 450000,
		level = 48,
		width = 33,
		depth = 23,
		floors = 2,
		floorHeight = 10,
		wallColor = RGB(250, 245, 230),
		wallMaterial = M.Plaster,
		trimColor = RGB(120, 80, 55),
		roofColor = RGB(140, 55, 45),
		roofStyle = "gable",
		windows = "small",
		extras = { "chimney", "lights" },
		security = { "doorbell", "cctv" },
	},
	{ -- 7
		name = "2층 모던 하우스",
		price = 800000,
		level = 63,
		width = 36,
		depth = 24,
		floors = 2,
		floorHeight = 10,
		wallColor = RGB(60, 62, 68),
		wallMaterial = M.Concrete,
		trimColor = RGB(200, 160, 110),
		roofColor = RGB(35, 35, 40),
		roofStyle = "flat",
		windows = "big",
		extras = { "balcony", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 8
		name = "고급 주택",
		price = 1500000,
		level = 80,
		width = 38,
		depth = 26,
		floors = 2,
		floorHeight = 11,
		wallColor = RGB(225, 215, 195),
		wallMaterial = M.Limestone,
		trimColor = RGB(250, 250, 245),
		roofColor = RGB(40, 50, 70),
		roofStyle = "gable",
		windows = "big",
		extras = { "pillars", "balcony", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 9
		name = "대저택",
		price = 3000000,
		level = 100,
		width = 42,
		depth = 28,
		floors = 2,
		floorHeight = 12,
		wallColor = RGB(248, 246, 240),
		wallMaterial = M.Marble,
		trimColor = RGB(230, 185, 70),
		roofColor = RGB(30, 30, 40),
		roofStyle = "gable",
		windows = "big",
		extras = { "pillars", "balcony", "chimney", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 10
		name = "정원 저택",
		price = 5000000,
		level = 118,
		width = 43,
		depth = 29,
		floors = 2,
		floorHeight = 12,
		wallColor = RGB(238, 232, 210),
		wallMaterial = M.Limestone,
		trimColor = RGB(75, 120, 80),
		roofColor = RGB(60, 95, 70),
		roofStyle = "gable",
		windows = "big",
		extras = { "pillars", "balcony", "chimney", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 11
		name = "호숫가 빌라",
		price = 8000000,
		level = 136,
		width = 44,
		depth = 30,
		floors = 2,
		floorHeight = 12,
		wallColor = RGB(245, 245, 242),
		wallMaterial = M.Concrete,
		trimColor = RGB(170, 115, 70),
		roofColor = RGB(70, 60, 55),
		roofStyle = "flat",
		windows = "big",
		extras = { "balcony", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 12
		name = "벽돌 대저택",
		price = 12000000,
		level = 154,
		width = 46,
		depth = 31,
		floors = 2,
		floorHeight = 12,
		wallColor = RGB(125, 50, 45),
		wallMaterial = M.Brick,
		trimColor = RGB(245, 240, 230),
		roofColor = RGB(45, 45, 55),
		roofStyle = "gable",
		windows = "big",
		extras = { "pillars", "balcony", "chimney", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 13
		name = "블랙 모던 저택",
		price = 18000000,
		level = 172,
		width = 47,
		depth = 32,
		floors = 2,
		floorHeight = 12,
		wallColor = RGB(40, 42, 48),
		wallMaterial = M.Concrete,
		trimColor = RGB(215, 175, 95),
		roofColor = RGB(25, 25, 30),
		roofStyle = "flat",
		windows = "big",
		extras = { "pillars", "balcony", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 14
		name = "3층 저택",
		price = 26000000,
		level = 192,
		width = 48,
		depth = 33,
		floors = 3,
		floorHeight = 12,
		wallColor = RGB(235, 225, 205),
		wallMaterial = M.Limestone,
		trimColor = RGB(110, 75, 50),
		roofColor = RGB(120, 55, 45),
		roofStyle = "gable",
		windows = "big",
		extras = { "pillars", "balcony", "chimney", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 15
		name = "펜트하우스 맨션",
		price = 36000000,
		level = 212,
		width = 49,
		depth = 34,
		floors = 3,
		floorHeight = 12,
		wallColor = RGB(225, 230, 235),
		wallMaterial = M.Concrete,
		trimColor = RGB(50, 60, 75),
		roofColor = RGB(50, 60, 75),
		roofStyle = "flat",
		windows = "big",
		extras = { "pillars", "balcony", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 16
		name = "돌의 성",
		price = 48000000,
		level = 233,
		width = 50,
		depth = 35,
		floors = 3,
		floorHeight = 12,
		wallColor = RGB(135, 135, 140),
		wallMaterial = M.Cobblestone,
		trimColor = RGB(85, 85, 92),
		roofColor = RGB(70, 45, 45),
		roofStyle = "flat",
		windows = "big",
		extras = { "pillars", "balcony", "towers", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 17
		name = "백작의 성",
		price = 64000000,
		level = 255,
		width = 51,
		depth = 36,
		floors = 3,
		floorHeight = 12,
		wallColor = RGB(190, 180, 200),
		wallMaterial = M.Slate,
		trimColor = RGB(95, 60, 120),
		roofColor = RGB(75, 45, 100),
		roofStyle = "gable",
		windows = "big",
		extras = { "pillars", "balcony", "towers", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 18
		name = "왕궁",
		price = 82000000,
		level = 277,
		width = 53,
		depth = 37,
		floors = 3,
		floorHeight = 12,
		wallColor = RGB(250, 250, 252),
		wallMaterial = M.Marble,
		trimColor = RGB(200, 210, 230),
		roofColor = RGB(45, 85, 165),
		roofStyle = "gable",
		windows = "big",
		extras = { "pillars", "balcony", "towers", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
	{ -- 19
		name = "황금 궁전",
		price = 100000000,
		level = 300,
		width = 54,
		depth = 38,
		floors = 3,
		floorHeight = 12,
		wallColor = RGB(255, 248, 225),
		wallMaterial = M.Marble,
		trimColor = RGB(240, 190, 60),
		roofColor = RGB(225, 170, 45),
		roofStyle = "gable",
		windows = "big",
		extras = { "pillars", "balcony", "towers", "chimney", "lights" },
		security = { "doorbell", "cctv", "dog" },
	},
}

local HouseStages = {}

HouseStages.MAX = #stages - 1
HouseStages.BACK_MARGIN = 3 -- 건물 뒤벽과 집터 뒤 경계 사이 여유 (건물은 집터 맨 뒤쪽 = 마트에서 먼 쪽)
HouseStages.SLAB = 0.6 -- 위층 바닥 두께

-- stage는 0부터 시작
function HouseStages.get(stage: number): Stage
	return stages[math.clamp(stage, 0, HouseStages.MAX) + 1]
end

function HouseStages.has(stage: number, security: string): boolean
	return table.find(HouseStages.get(stage).security, security) ~= nil
end

function HouseStages.hasExtra(stage: Stage, extra: string): boolean
	return table.find(stage.extras, extra) ~= nil
end

-- 이 단계로 확장할 때 받는 경험치 (앞 단계의 level → 이 단계의 level 만큼)
function HouseStages.upgradeXp(stageNumber: number): number
	if stageNumber <= 0 then
		return 0
	end
	return Config.totalXpForLevel(HouseStages.get(stageNumber).level) - Config.totalXpForLevel(HouseStages.get(stageNumber - 1).level)
end

function HouseStages.totalHeight(stage: Stage): number
	return stage.floors * stage.floorHeight
end

-- 건물 중심이 집터 중심에서 뒤로(+Z) 얼마나 떨어져 있는지. 앞마당을 넓게 쓰도록 집은 맨 뒤에 붙음
function HouseStages.houseOffsetZ(stageNumber: number): number
	local stage = HouseStages.get(stageNumber)
	return Config.PLOT_SIZE / 2 - HouseStages.BACK_MARGIN - stage.depth / 2
end

-- 집 건물 기준 CFrame (앞 = -Z = 도로·대문 쪽)
function HouseStages.houseCFrame(plotCFrame: CFrame, stageNumber: number): CFrame
	return plotCFrame * CFrame.new(0, 0, HouseStages.houseOffsetZ(stageNumber))
end

-- 이 위치가 건물 안인지 (침입 판정: 마당이 아니라 집 안에 들어가야 함)
function HouseStages.isInside(stageNumber: number, plotCFrame: CFrame, position: Vector3): boolean
	local stage = HouseStages.get(stageNumber)
	local localPos = HouseStages.houseCFrame(plotCFrame, stageNumber):PointToObjectSpace(position)
	return math.abs(localPos.X) <= stage.width / 2
		and math.abs(localPos.Z) <= stage.depth / 2
		and localPos.Y >= -2
		and localPos.Y <= HouseStages.totalHeight(stage) + 3
end

-- 옛날 저장 데이터(5단계 시절)의 단계 번호를 지금 단계로 바꿈
HouseStages.LEGACY_MAP = { [0] = 0, [1] = 1, [2] = 2, [3] = 6, [4] = 8 }
HouseStages.DATA_VERSION = 4 -- 3: 집이 집터 뒤쪽으로 옮겨짐, 4: 집 크기가 바뀌고 20단계가 됨 (둘 다 스티커 위치 초기화)

HouseStages.SECURITY_NAMES = {
	doorbell = "🔔 현관 알림벨",
	cctv = "📹 CCTV",
	dog = "🐕 경비견",
}

return HouseStages
