--[[
	집 꾸미기 스킨: 벽·지붕·바닥 색/재질 + 벽에 붙이는 스티커.

	- pass 가 없는 옵션은 무료. pass 가 있으면 그 게임패스(Monetization.PASSES)를 사야 사용 가능
	- 스티커는 이모지라서 이미지 업로드 없이 바로 사용 가능
	- 꾸미기는 오두막(1단계) 이상부터. 집을 확장하면 스티커는 떼어짐 (벽 위치가 바뀌어서)
]]

local Monetization = require(script.Parent.Monetization)

export type ColorOption = {
	id: string,
	name: string,
	color: Color3,
	material: Enum.Material?,
	pass: string?, -- 필요한 게임패스 key (없으면 무료)
}

export type Sticker = {
	id: string,
	emoji: string,
	pass: string?,
}

local RGB = Color3.fromRGB
local M = Enum.Material

local HouseSkins = {}

HouseSkins.MAX_STICKERS = 30
HouseSkins.MIN_STAGE = 1 -- 오두막부터 꾸미기 가능

-- id = "" 는 "기본" (집 단계 원래 색)
HouseSkins.WALLS = {
	{ id = "", name = "기본", color = RGB(200, 200, 200) },
	{ id = "white", name = "흰색", color = RGB(245, 245, 240), material = M.SmoothPlastic },
	{ id = "beige", name = "베이지", color = RGB(230, 210, 175), material = M.Plaster },
	{ id = "sky", name = "하늘", color = RGB(150, 200, 240), material = M.SmoothPlastic },
	{ id = "pink", name = "분홍", color = RGB(250, 180, 200), material = M.SmoothPlastic },
	{ id = "mint", name = "민트", color = RGB(160, 225, 200), material = M.SmoothPlastic },
	{ id = "yellow", name = "노랑", color = RGB(250, 225, 120), material = M.SmoothPlastic },
	{ id = "brick", name = "빨간 벽돌", color = RGB(170, 80, 60), material = M.Brick },
	{ id = "wood", name = "통나무", color = RGB(140, 95, 60), material = M.WoodPlanks },
	{ id = "marble", name = "✨ 대리석", color = RGB(240, 238, 232), material = M.Marble, pass = "PremiumSkins" },
	{ id = "gold", name = "✨ 황금", color = RGB(255, 200, 60), material = M.Foil, pass = "PremiumSkins" },
	{ id = "neon", name = "✨ 네온 핑크", color = RGB(255, 80, 200), material = M.Neon, pass = "PremiumSkins" },
	{ id = "glass", name = "✨ 유리", color = RGB(170, 220, 255), material = M.Glass, pass = "PremiumSkins" },
} :: { ColorOption }

HouseSkins.ROOFS = {
	{ id = "", name = "기본", color = RGB(120, 120, 120) },
	{ id = "red", name = "빨강", color = RGB(190, 60, 50) },
	{ id = "blue", name = "파랑", color = RGB(60, 100, 170) },
	{ id = "green", name = "초록", color = RGB(70, 140, 80) },
	{ id = "black", name = "검정", color = RGB(40, 40, 45) },
	{ id = "orange", name = "주황", color = RGB(230, 130, 50) },
	{ id = "purple", name = "보라", color = RGB(130, 80, 170) },
	{ id = "rainbow", name = "✨ 무지개 네온", color = RGB(120, 255, 200), material = M.Neon, pass = "PremiumSkins" },
	{ id = "goldroof", name = "✨ 황금", color = RGB(255, 200, 60), material = M.Foil, pass = "PremiumSkins" },
} :: { ColorOption }

HouseSkins.FLOORS = {
	{ id = "", name = "기본", color = RGB(205, 170, 125) },
	{ id = "darkwood", name = "짙은 나무", color = RGB(110, 75, 45), material = M.WoodPlanks },
	{ id = "tile", name = "흰 타일", color = RGB(235, 235, 235), material = M.Slate },
	{ id = "carpet", name = "빨간 카펫", color = RGB(170, 40, 50), material = M.Fabric },
	{ id = "bluecarpet", name = "파란 카펫", color = RGB(50, 80, 160), material = M.Fabric },
	{ id = "grass", name = "잔디", color = RGB(90, 160, 70), material = M.Grass },
	{ id = "marblefloor", name = "✨ 대리석", color = RGB(240, 238, 232), material = M.Marble, pass = "PremiumSkins" },
	{ id = "goldfloor", name = "✨ 황금", color = RGB(255, 200, 60), material = M.Foil, pass = "PremiumSkins" },
} :: { ColorOption }

HouseSkins.STICKERS = {
	-- 무료
	{ id = "smile", emoji = "😀" },
	{ id = "thumb", emoji = "👍" },
	{ id = "house", emoji = "🏠" },
	{ id = "star", emoji = "⭐" },
	-- 🎀 귀여운 스티커팩
	{ id = "heart", emoji = "❤️", pass = "StickerCute" },
	{ id = "rainbow", emoji = "🌈", pass = "StickerCute" },
	{ id = "cat", emoji = "🐱", pass = "StickerCute" },
	{ id = "dog", emoji = "🐶", pass = "StickerCute" },
	{ id = "flower", emoji = "🌸", pass = "StickerCute" },
	{ id = "bear", emoji = "🧸", pass = "StickerCute" },
	-- 🎮 게이머 스티커팩
	{ id = "game", emoji = "🎮", pass = "StickerGamer" },
	{ id = "alien", emoji = "👾", pass = "StickerGamer" },
	{ id = "trophy", emoji = "🏆", pass = "StickerGamer" },
	{ id = "fire", emoji = "🔥", pass = "StickerGamer" },
	{ id = "bolt", emoji = "⚡", pass = "StickerGamer" },
	{ id = "gem", emoji = "💎", pass = "StickerGamer" },
} :: { Sticker }

-- category: "wall" | "roof" | "floor"
function HouseSkins.options(category: string): { ColorOption }?
	if category == "wall" then
		return HouseSkins.WALLS
	elseif category == "roof" then
		return HouseSkins.ROOFS
	elseif category == "floor" then
		return HouseSkins.FLOORS
	end
	return nil
end

function HouseSkins.findOption(category: string, id: string): ColorOption?
	local list = HouseSkins.options(category)
	if not list then
		return nil
	end
	for _, option in ipairs(list) do
		if option.id == id then
			return option
		end
	end
	return nil
end

function HouseSkins.findSticker(id: string): Sticker?
	for _, sticker in ipairs(HouseSkins.STICKERS) do
		if sticker.id == id then
			return sticker
		end
	end
	return nil
end

function HouseSkins.canUse(player: Player, pass: string?): boolean
	return pass == nil or Monetization.hasPass(player, pass)
end

return HouseSkins
