--[[
	TestHouseService: 🧪 혼자서 훔치기·숨기·경비를 시험해 보는 가짜 이웃집. **Studio 에서만** 나옴.

	- 2번 집터(내 집 옆)에 "테스트 이웃"의 15단계 집을 짓고 가구를 놓아둠
	- 가짜 집주인은 진짜 Player 가 아니라 Player 처럼 생긴 표 (저장 안 됨, 몸이 없어서 직접 잡으러 오진 않음)
	- 집주인에게 가는 알림과 CCTV 화면을 테스트하는 사람에게 대신 보여줌 (init.server, SecurityService)
	- 끄기: Config.TEST_HOUSE = false
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)
local DataService = require(script.Parent.DataService)
local FurnitureService = require(script.Parent.FurnitureService)
local HouseService = require(script.Parent.HouseService)
local PlotService = require(script.Parent.PlotService)

local TestHouseService = {}

local PLOT_INDEX = 2
local STAGE = 15 -- 가구 자리가 15단계 집 크기에 맞춰져 있음

-- { 가구 id, 층, x, z, 회전(도) } — 집 건물 가운데 기준 (앞 = -z)
local INSIDE = {
	{ "wardrobe", 1, -20.5, -14, 180 },
	{ "sofa", 1, -13, -13.5, 180 },
	{ "fridge", 1, 21, -14, 180 },
	{ "table", 1, 15.5, -9, 0 },
	{ "crate", 1, 9.8, -13.5, 0 },
	{ "bed", 1, 19, 11.5, 0 },
	{ "wardrobe_white", 1, 8, 14.3, 0 },
	{ "tv", 1, 13, 14.5, 0 },
	{ "bed_king", 1, -10, 11.5, 0 },
	{ "safe", 1, 0, 14, 0 },
	{ "wardrobe", 2, -8, 14.3, 0 },
	{ "arcade", 2, 0.5, 14, 0 },
	{ "statue", 2, 15, 13.5, 0 },
	{ "piano", 2, 14, -11, 0 },
	{ "bookshelf", 2, -8.5, -14.8, 180 },
	{ "bed_canopy", 3, -16, 11.5, 0 },
	{ "wardrobe_big", 3, 0, 14.3, 0 },
	{ "throne", 3, -16, -13.5, 180 },
	{ "gold_bars", 3, 8, 13.5, 0 },
	{ "hot_tub_small", 3, -16, -5.5, 0 },
}

-- { 가구 id, x, z, 회전(도) } — 집터 가운데 기준 (앞마당: z 가 -30 ~ -6)
local YARD = {
	{ "pool", -20, -23, 0 },
	{ "kids_pool", 14, -23, 0 },
	{ "wardrobe", 18, -9, 0 },
	{ "garden_tree", -25, -12, 0 },
	{ "hedge", -17, -15, 0 },
}

local neighbor: any = nil

function TestHouseService.isNeighbor(player: any): boolean
	return neighbor ~= nil and player == neighbor
end

function TestHouseService.init()
	if not (Config.TEST_HOUSE and RunService:IsStudio()) then
		return
	end

	local attributes: { [string]: any } = {}
	neighbor = {
		UserId = -9999, -- Studio 가짜 플레이어 번호(-1, -2 …)와 안 겹치게
		Name = "TestNeighbor",
		DisplayName = "테스트 이웃",
		Parent = true,
		Character = nil,
		GetAttribute = function(_, name: string): any
			return attributes[name]
		end,
		SetAttribute = function(_, name: string, value: any)
			attributes[name] = value
		end,
	}

	local stage = HouseStages.get(STAGE - 1)
	local offsetZ = HouseStages.houseOffsetZ(STAGE - 1)
	local furniture = {}
	for _, entry in ipairs(INSIDE) do
		table.insert(furniture, { id = entry[1], x = entry[3], y = (entry[2] - 1) * stage.floorHeight, z = entry[4] + offsetZ, r = entry[5] })
	end
	for _, entry in ipairs(YARD) do
		table.insert(furniture, { id = entry[1], x = entry[2], y = 0, z = entry[3], r = entry[4] })
	end
	DataService.loadTest(neighbor, { HouseStage = STAGE - 1, Level = stage.level, Furniture = furniture })

	local plot = PlotService.assign(neighbor, PLOT_INDEX)
	if plot then
		HouseService.build(plot)
		FurnitureService.loadPlot(neighbor, plot)
	end
end

return TestHouseService
