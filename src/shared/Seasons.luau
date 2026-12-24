--[[
	Seasons: 🌸 봄 · 🌻 여름 · 🍁 가을 · ⛄ 겨울 · 🎄 크리스마스(12월) 의 날짜와 색.

	- 한국 시간 날짜로 자동으로 정해짐: 3~5월 봄, 6~8월 여름, 9~11월 가을, 12월 크리스마스, 1~2월 겨울
	- 서버가 지금 계절을 Workspace 의 "Season" Attribute 에 넣고, 나머지는 전부 그걸 읽음
	- 미리 보기: Config.SEASON_TEST (Studio 에서만 적용)
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(script.Parent.Config)

export type Season = {
	icon: string,
	ground: Color3, -- 마을 땅
	yard: Color3, -- 집 마당
	groundMaterial: Enum.Material,
	leaves: { Color3 }, -- 나뭇잎 색 (나무마다 하나씩 고름)
	tint: Color3, -- 화면 전체 색감
	saturation: number,
	brightness: number,
	snow: boolean, -- 눈이 쌓이고 내리는지
	falling: { Color3 }?, -- 흩날리는 꽃잎/낙엽 색
	fireflies: boolean, -- 밤에 반딧불이
}

local RGB = Color3.fromRGB
local M = Enum.Material

local winter: Season = {
	icon = "⛄",
	ground = RGB(232, 238, 248),
	yard = RGB(242, 246, 252),
	groundMaterial = M.Snow,
	leaves = { RGB(70, 110, 85), RGB(85, 125, 100), RGB(60, 100, 80) },
	tint = RGB(238, 245, 255),
	saturation = -0.05,
	brightness = 0,
	snow = true,
	falling = nil,
	fireflies = false,
}

local christmas = table.clone(winter)
christmas.icon = "🎄"
christmas.leaves = { RGB(35, 100, 60), RGB(45, 115, 65), RGB(30, 90, 55) }

local Seasons = {}

Seasons.LIST = {
	spring = {
		icon = "🌸",
		ground = RGB(135, 190, 100),
		yard = RGB(130, 195, 95),
		groundMaterial = M.Grass,
		leaves = { RGB(255, 180, 210), RGB(255, 200, 222), RGB(250, 165, 200), RGB(140, 195, 95) },
		tint = RGB(255, 248, 250),
		saturation = 0.05,
		brightness = 0.01,
		snow = false,
		falling = { RGB(255, 190, 215), RGB(255, 210, 228), RGB(255, 235, 242) },
		fireflies = false,
	},
	summer = {
		icon = "🌻",
		ground = RGB(95, 160, 65),
		yard = RGB(95, 170, 70),
		groundMaterial = M.Grass,
		leaves = { RGB(45, 130, 50), RGB(55, 145, 55), RGB(40, 120, 60) },
		tint = RGB(255, 247, 225),
		saturation = 0.15,
		brightness = 0.03,
		snow = false,
		falling = nil,
		fireflies = true,
	},
	autumn = {
		icon = "🍁",
		ground = RGB(165, 140, 80),
		yard = RGB(160, 150, 80),
		groundMaterial = M.Grass,
		leaves = { RGB(205, 70, 40), RGB(230, 125, 40), RGB(235, 180, 55), RGB(175, 55, 45) },
		tint = RGB(255, 243, 228),
		saturation = 0.05,
		brightness = 0,
		snow = false,
		falling = { RGB(210, 75, 40), RGB(235, 135, 45), RGB(235, 185, 60) },
		fireflies = false,
	},
	winter = winter,
	christmas = christmas,
} :: { [string]: Season }

-- 실제 날짜(한국 시간) 기준 계절
function Seasons.fromDate(unixTime: number): string
	local month = (os.date("!*t", unixTime + 9 * 3600) :: any).month
	if month == 12 then
		return "christmas"
	elseif month <= 2 then
		return "winter"
	elseif month <= 5 then
		return "spring"
	elseif month <= 8 then
		return "summer"
	end
	return "autumn"
end

-- 서버가 쓸 계절 (Studio 에서는 Config.SEASON_TEST 가 우선)
function Seasons.pick(): string
	if RunService:IsStudio() and Seasons.LIST[Config.SEASON_TEST] then
		return Config.SEASON_TEST
	end
	return Seasons.fromDate(os.time())
end

-- 지금 적용된 계절
function Seasons.currentId(): string
	local id = Workspace:GetAttribute("Season")
	return if type(id) == "string" and Seasons.LIST[id] then id else "summer"
end

function Seasons.current(): Season
	return Seasons.LIST[Seasons.currentId()]
end

return Seasons
