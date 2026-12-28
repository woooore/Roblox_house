--[[
	가구 목록 (약 100종). 마트 진열/가격/무게/모양이 전부 여기서 정해짐.

	- price: 가격 (코인). 가격대(tier)는 자동: 1 = 2천 미만, 2 = 1만 미만, 3 = 5만 미만, 4 = 그 이상
	  → 회전 마트(Conveyor)가 가격대별로 골고루 섞어서 내보냄
	- weight: 무게. 훔쳐서 들고 갈 때 무게 × 5% 만큼 느려짐 (최소 25% 속도)
	- hideSpot: 숨을 수 있는 곳 설명 (nil이면 못 숨음)
	- size: 전체 크기 (히트박스)
	- parts: 모양. offset은 가구 중심 기준. 가구의 앞쪽은 -Z
	  - tint = true : 놓은 뒤 🎨 색 바꾸기로 색이 바뀌는 부분
	  - light = true: 불빛 나는 부분 (PointLight 가 붙어서 집이 밝아짐)

	모양은 아래 "틀" 함수(의자, 침대, TV ...)에 색·크기를 넣어서 만듦.
	틀 안의 add(가로, 높이, 깊이, x, 바닥에서 높이, z, 색, 재질, 옵션)
]]

export type PartDef = {
	size: Vector3,
	offset: Vector3,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	rot: Vector3?, -- 회전 (도)
	tint: boolean?,
	light: boolean?,
	transparency: number?,
}

export type ItemDef = {
	id: string,
	name: string,
	price: number,
	weight: number,
	tier: number,
	hideSpot: string?,
	size: Vector3,
	parts: { PartDef },
	tintable: boolean,
	lightRange: number?,
	limited: boolean?, -- 🎉 이벤트에서만 나옴 (마트에 안 나옴)
	variant: string?, -- "gold" | "rainbow" (FurnitureCatalog.VARIANTS)
}

export type Tint = {
	id: string,
	name: string,
	color: Color3,
	material: Enum.Material?,
	pass: string?, -- 필요한 게임패스 (없으면 무료)
}

local V = Vector3.new
local RGB = Color3.fromRGB
local M = Enum.Material
local BALL = Enum.PartType.Ball
local CYL = Enum.PartType.Cylinder

local WOOD = RGB(160, 110, 70)
local DARK_WOOD = RGB(100, 65, 40)
local LIGHT_WOOD = RGB(200, 160, 110)
local WHITE = RGB(240, 240, 240)
local BLACK = RGB(25, 25, 28)
local METAL = RGB(60, 60, 65)
local SILVER = RGB(200, 200, 205)
local GOLD = RGB(255, 200, 60)
local GLASS = RGB(170, 215, 245)
local WARM = RGB(255, 225, 160)

type Add = (w: number, h: number, d: number, x: number, yb: number, z: number, color: Color3, material: Enum.Material?, opt: { [string]: any }?) -> ()
type AddCyl = (height: number, diameter: number, x: number, yb: number, z: number, color: Color3, material: Enum.Material?, opt: { [string]: any }?) -> ()

-- 틀 도우미: 전체 크기 W×H×D 안에 부품을 쌓음. yb = 가구 바닥에서 부품 바닥까지 높이
local function shape(W: number, H: number, D: number, build: (add: Add, addCyl: AddCyl, addBall: AddCyl) -> ()): (Vector3, { PartDef })
	local parts: { PartDef } = {}
	local function add(w, h, d, x, yb, z, color, material, opt)
		local part: any = { size = V(w, h, d), offset = V(x, -H / 2 + yb + h / 2, z), color = color, material = material }
		if opt then
			for key, value in pairs(opt) do
				part[key] = value
			end
		end
		table.insert(parts, part)
	end
	-- 세워진 원기둥 (height = 높이, diameter = 지름)
	local function addCyl(height, diameter, x, yb, z, color, material, opt)
		local part: any = {
			size = V(height, diameter, diameter),
			offset = V(x, -H / 2 + yb + height / 2, z),
			color = color,
			material = material,
			shape = CYL,
			rot = V(0, 0, 90),
		}
		if opt then
			for key, value in pairs(opt) do
				part[key] = value
			end
		end
		table.insert(parts, part)
	end
	-- 공 (diameter = 지름)
	local function addBall(_unused, diameter, x, yb, z, color, material, opt)
		local part: any = { size = V(diameter, diameter, diameter), offset = V(x, -H / 2 + yb + diameter / 2, z), color = color, material = material, shape = BALL }
		if opt then
			for key, value in pairs(opt) do
				part[key] = value
			end
		end
		table.insert(parts, part)
	end
	build(add, addCyl, addBall)
	return V(W, H, D), parts
end

local T = { tint = true }
local L = { light = true }
local TL = { tint = true, light = true }

----------------------------------------------------------------
-- 틀 (모양)
----------------------------------------------------------------

local function chairT(c: Color3, leg: Color3)
	return shape(2, 4, 2, function(add)
		for _, x in ipairs({ -0.8, 0.8 }) do
			for _, z in ipairs({ -0.8, 0.8 }) do
				add(0.3, 1.8, 0.3, x, 0, z, leg, M.Wood)
			end
		end
		add(2, 0.4, 2, 0, 1.8, 0, c, M.Wood, T)
		add(2, 1.8, 0.3, 0, 2.2, 0.85, c, M.Wood, T)
	end)
end

local function stoolT(c: Color3, H: number)
	return shape(1.6, H, 1.6, function(add, addCyl)
		for _, x in ipairs({ -0.55, 0.55 }) do
			for _, z in ipairs({ -0.55, 0.55 }) do
				add(0.25, H - 0.4, 0.25, x, 0, z, METAL, M.Metal)
			end
		end
		addCyl(0.4, 1.6, 0, H - 0.4, 0, c, M.Fabric, T)
	end)
end

local function plantT(style: string, pot: Color3, leaf: Color3, H: number)
	return shape(if style == "palm" then 3 else 2.2, H, if style == "palm" then 3 else 2.2, function(add, addCyl, addBall)
		add(1.6, 1.6, 1.6, 0, 0, 0, pot, M.Slate, T)
		if style == "bush" then
			addBall(0, 2.2, 0, 1.4, 0, leaf, M.Grass)
		elseif style == "cactus" then
			addCyl(H - 1.6, 0.9, 0, 1.6, 0, leaf, M.Grass)
			add(0.5, 1, 0.5, 0.65, 2.6, 0, leaf, M.Grass)
			add(0.5, 1, 0.5, -0.65, 2.1, 0, leaf, M.Grass)
		elseif style == "flower" then
			add(0.2, 1.4, 0.2, 0, 1.6, 0, RGB(70, 140, 60), M.Grass)
			addBall(0, 0.8, -0.4, 2.8, 0, leaf, M.SmoothPlastic)
			addBall(0, 0.8, 0.4, 2.7, 0.2, leaf, M.SmoothPlastic)
			addBall(0, 0.8, 0, 3.1, -0.3, leaf, M.SmoothPlastic)
		elseif style == "bonsai" then
			add(0.4, 1.2, 0.4, 0, 1.6, 0, DARK_WOOD, M.Wood)
			addBall(0, 1.6, 0.4, 2.4, 0, leaf, M.Grass)
			addBall(0, 1.2, -0.5, 2.2, 0.2, leaf, M.Grass)
		elseif style == "palm" then
			addCyl(H - 3, 0.6, 0, 1.6, 0, DARK_WOOD, M.Wood)
			add(3, 0.3, 1, 0, H - 1.6, 0, leaf, M.Grass)
			add(1, 0.3, 3, 0, H - 1.5, 0, leaf, M.Grass)
			addBall(0, 1.3, 0, H - 1.6, 0, leaf, M.Grass)
		end
	end)
end

local function floorLampT(pole: Color3, shade: Color3, H: number, w: number)
	return shape(w, H, w, function(add, addCyl)
		addCyl(0.3, w * 0.85, 0, 0, 0, pole, M.Metal)
		add(0.3, H - 1.6, 0.3, 0, 0.3, 0, pole, M.Metal)
		add(w, 1.3, w, 0, H - 1.3, 0, shade, M.Neon, TL)
	end)
end

local function deskLampT(c: Color3)
	return shape(1.4, 2.5, 1.4, function(add)
		add(1.2, 0.2, 1.2, 0, 0, 0, c, M.Metal, T)
		add(0.2, 1.6, 0.2, 0, 0.2, 0, METAL, M.Metal)
		add(1.2, 0.7, 1, 0, 1.8, -0.2, WARM, M.Neon, L)
	end)
end

local function rugT(c: Color3, c2: Color3, W: number, D: number, round: boolean)
	return shape(W, 0.2, D, function(add, addCyl)
		if round then
			addCyl(0.15, W, 0, 0, 0, c, M.Fabric, T)
			addCyl(0.18, W * 0.5, 0, 0, 0, c2, M.Fabric)
		else
			add(W, 0.15, D, 0, 0, 0, c, M.Fabric, T)
			add(W * 0.6, 0.18, D * 0.5, 0, 0, 0, c2, M.Fabric)
		end
	end)
end

local function beanbagT(c: Color3)
	return shape(3, 2.2, 3, function(add, _, addBall)
		add(3, 1.2, 3, 0, 0, 0, c, M.Fabric, T)
		addBall(0, 2, 0, 0.2, 0.4, c, M.Fabric, T)
	end)
end

local function crateT(c: Color3)
	return shape(3, 3, 3, function(add)
		add(3, 3, 3, 0, 0, 0, c, M.WoodPlanks, T)
		add(3.1, 0.4, 3.1, 0, 2.6, 0, DARK_WOOD, M.Wood)
		add(3.1, 0.4, 3.1, 0, 0, 0, DARK_WOOD, M.Wood)
	end)
end

local function vaseT(c: Color3, flower: Color3)
	return shape(1.4, 3.2, 1.4, function(_, addCyl, addBall)
		addCyl(1.6, 1.2, 0, 0, 0, c, M.Glass, T)
		addCyl(0.6, 0.8, 0, 1.6, 0, c, M.Glass, T)
		addBall(0, 1, 0, 2.2, 0, flower, M.SmoothPlastic)
	end)
end

local function teddyT(c: Color3)
	return shape(2, 3, 1.6, function(_, _, addBall)
		addBall(0, 1.6, 0, 0, 0, c, M.Fabric, T)
		addBall(0, 1.2, 0, 1.5, 0, c, M.Fabric, T)
		addBall(0, 0.5, -0.45, 2.5, 0, c, M.Fabric, T)
		addBall(0, 0.5, 0.45, 2.5, 0, c, M.Fabric, T)
		addBall(0, 0.3, 0, 1.9, -0.5, BLACK, M.SmoothPlastic)
	end)
end

local function binT(c: Color3)
	return shape(1.4, 2, 1.4, function(_, addCyl)
		addCyl(2, 1.4, 0, 0, 0, c, M.Metal, T)
	end)
end

local function cushionT(c: Color3)
	return shape(2, 0.6, 2, function(add)
		add(2, 0.6, 2, 0, 0, 0, c, M.Fabric, T)
	end)
end

local function booksT()
	return shape(1.6, 1.6, 1.2, function(add)
		add(1.6, 0.4, 1.2, 0, 0, 0, RGB(180, 50, 50), M.SmoothPlastic, T)
		add(1.4, 0.4, 1.1, 0.05, 0.4, 0, RGB(50, 90, 170), M.SmoothPlastic)
		add(1.5, 0.4, 1.15, -0.05, 0.8, 0, RGB(60, 150, 80), M.SmoothPlastic)
		add(1.3, 0.4, 1, 0, 1.2, 0, RGB(230, 190, 60), M.SmoothPlastic)
	end)
end

local function smallClockT(c: Color3)
	return shape(1.6, 1.8, 0.8, function(add)
		add(1.6, 1.8, 0.8, 0, 0, 0, c, M.Wood, T)
		add(1.2, 1.2, 0.1, 0, 0.3, -0.42, WHITE, M.SmoothPlastic)
		add(0.1, 0.5, 0.12, 0, 0.9, -0.48, BLACK, M.SmoothPlastic)
	end)
end

local function candleT(c: Color3)
	return shape(1.2, 2.4, 1.2, function(add, addCyl)
		addCyl(0.2, 1.2, 0, 0, 0, c, M.Metal, T)
		add(0.2, 1, 0.2, 0, 0.2, 0, c, M.Metal, T)
		addCyl(0.8, 0.4, 0, 1.2, 0, WHITE, M.SmoothPlastic)
		add(0.2, 0.4, 0.2, 0, 2, 0, RGB(255, 170, 60), M.Neon, L)
	end)
end

local function fanT(c: Color3)
	return shape(2, 4.5, 1.2, function(add, addCyl)
		addCyl(0.3, 1.6, 0, 0, 0, c, M.SmoothPlastic, T)
		add(0.3, 2.8, 0.3, 0, 0.3, 0, c, M.SmoothPlastic, T)
		add(2, 2, 0.3, 0, 2.5, 0, SILVER, M.Metal, { transparency = 0.5 })
		add(0.6, 0.6, 0.4, 0, 3.2, 0.2, c, M.SmoothPlastic, T)
	end)
end

local function radioT(c: Color3)
	return shape(2.4, 1.6, 1, function(add, addCyl)
		add(2.4, 1.4, 1, 0, 0, 0, c, M.SmoothPlastic, T)
		addCyl(0.1, 0.9, -0.6, 0.3, -0.5, BLACK, M.Fabric, { rot = V(0, 90, 0) })
		add(0.6, 0.3, 0.1, 0.6, 0.8, -0.52, WARM, M.Neon)
		add(1.6, 0.2, 0.2, 0, 1.4, 0, SILVER, M.Metal)
	end)
end

local function giftT(c: Color3, ribbon: Color3)
	return shape(2.2, 2.4, 2.2, function(add)
		add(2.2, 2, 2.2, 0, 0, 0, c, M.SmoothPlastic, T)
		add(2.3, 2.05, 0.4, 0, 0, 0, ribbon, M.SmoothPlastic)
		add(0.4, 2.05, 2.3, 0, 0, 0, ribbon, M.SmoothPlastic)
		add(1, 0.4, 0.4, 0, 2, 0, ribbon, M.SmoothPlastic)
	end)
end

local function tableT(top: Color3, leg: Color3, W: number, H: number, D: number, round: boolean)
	return shape(W, H, D, function(add, addCyl)
		if round then
			addCyl(0.4, W, 0, H - 0.4, 0, top, M.Wood, T)
			addCyl(H - 0.4, 0.6, 0, 0, 0, leg, M.Wood)
			addCyl(0.3, W * 0.5, 0, 0, 0, leg, M.Wood)
		else
			add(W, 0.4, D, 0, H - 0.4, 0, top, M.Wood, T)
			for _, x in ipairs({ -W / 2 + 0.4, W / 2 - 0.4 }) do
				for _, z in ipairs({ -D / 2 + 0.4, D / 2 - 0.4 }) do
					add(0.4, H - 0.4, 0.4, x, 0, z, leg, M.Wood)
				end
			end
		end
	end)
end

local function deskT(top: Color3)
	return shape(5, 3, 2.6, function(add)
		add(5, 0.3, 2.6, 0, 2.7, 0, top, M.Wood, T)
		add(1.6, 2.7, 2.4, 1.6, 0, 0, top, M.Wood, T)
		add(1.2, 0.2, 0.1, 1.6, 1.8, -1.25, METAL, M.Metal)
		add(0.3, 2.7, 2.4, -2.3, 0, 0, top, M.Wood, T)
	end)
end

local function bookshelfT(c: Color3, W: number, H: number)
	return shape(W, H, 1.6, function(add)
		add(W, H, 0.2, 0, 0, 0.7, c, M.Wood, T)
		add(0.3, H, 1.6, -W / 2 + 0.15, 0, 0, c, M.Wood, T)
		add(0.3, H, 1.6, W / 2 - 0.15, 0, 0, c, M.Wood, T)
		local colors = { RGB(180, 50, 50), RGB(50, 90, 170), RGB(60, 150, 80), RGB(230, 190, 60) }
		local shelves = math.floor(H / 1.6)
		for i = 0, shelves - 1 do
			local y = i * (H / shelves)
			add(W - 0.4, 0.25, 1.5, 0, y, 0, c, M.Wood, T)
			add(W - 0.8, 1, 1.1, 0, y + 0.25, 0.1, colors[i % #colors + 1], M.SmoothPlastic)
		end
		add(W, 0.25, 1.6, 0, H - 0.25, 0, c, M.Wood, T)
	end)
end

local function sofaT(c: Color3, W: number)
	return shape(W, 3, 3, function(add)
		add(W, 1.4, 3, 0, 0, 0, c, M.Fabric, T)
		add(W, 1.6, 0.8, 0, 1.4, 1.1, c, M.Fabric, T)
		add(0.7, 1, 3, -W / 2 + 0.35, 1.4, 0, c, M.Fabric, T)
		add(0.7, 1, 3, W / 2 - 0.35, 1.4, 0, c, M.Fabric, T)
		add(W - 1.6, 0.3, 2, 0, 1.4, -0.3, WHITE, M.Fabric)
	end)
end

local function lSofaT(c: Color3)
	return shape(9, 3, 6, function(add)
		add(9, 1.4, 3, 0, 0, 1.5, c, M.Fabric, T)
		add(3, 1.4, 3, -3, 0, -1.5, c, M.Fabric, T)
		add(9, 1.6, 0.8, 0, 1.4, 2.6, c, M.Fabric, T)
		add(0.8, 1.6, 6, -4.1, 1.4, 0, c, M.Fabric, T)
		add(0.7, 1, 3, 4.15, 1.4, 1.5, c, M.Fabric, T)
	end)
end

local function bedT(frame: Color3, blanket: Color3, W: number, D: number, canopy: boolean)
	local H = if canopy then 8 else 3
	return shape(W, H, D, function(add)
		add(W, 1, D, 0, 0, 0, frame, M.Wood)
		add(W - 0.4, 0.8, D - 0.4, 0, 1, 0, WHITE, M.Fabric)
		add(W - 0.2, 0.4, D * 0.6, 0, 1.8, -D * 0.18, blanket, M.Fabric, T)
		add(W * 0.7, 0.4, 1.2, 0, 1.8, D / 2 - 1.2, WHITE, M.Fabric)
		add(W, 2, 0.4, 0, 1, D / 2 - 0.2, frame, M.Wood)
		if canopy then
			for _, x in ipairs({ -W / 2 + 0.2, W / 2 - 0.2 }) do
				for _, z in ipairs({ -D / 2 + 0.2, D / 2 - 0.2 }) do
					add(0.3, H - 3, 0.3, x, 3, z, frame, M.Wood)
				end
			end
			add(W, 0.3, D, 0, H - 0.3, 0, blanket, M.Fabric, { tint = true, transparency = 0.3 })
		end
	end)
end

local function bunkBedT(frame: Color3, blanket: Color3)
	return shape(4, 7, 7, function(add)
		for _, x in ipairs({ -1.85, 1.85 }) do
			for _, z in ipairs({ -3.35, 3.35 }) do
				add(0.3, 7, 0.3, x, 0, z, frame, M.Wood)
			end
		end
		for _, y in ipairs({ 0.6, 4 }) do
			add(4, 0.4, 7, 0, y, 0, frame, M.Wood)
			add(3.6, 0.6, 6.6, 0, y + 0.4, 0, WHITE, M.Fabric)
			add(3.7, 0.3, 4, 0, y + 1, -1.2, blanket, M.Fabric, T)
		end
		add(0.2, 4, 1.2, 2, 2.4, -2.5, frame, M.Wood)
	end)
end

local function wardrobeT(c: Color3, W: number, H: number)
	return shape(W, H, 2.4, function(add)
		add(W, H, 2.4, 0, 0, 0, c, M.Wood, T)
		add(0.1, H - 0.6, 0.1, 0, 0.3, -1.22, DARK_WOOD, M.Wood)
		add(0.2, 1, 0.2, -0.35, H / 2, -1.3, GOLD, M.Metal)
		add(0.2, 1, 0.2, 0.35, H / 2, -1.3, GOLD, M.Metal)
	end)
end

local function dresserT(c: Color3, W: number, H: number)
	return shape(W, H, 2, function(add)
		add(W, H, 2, 0, 0, 0, c, M.Wood, T)
		local drawers = math.max(2, math.floor(H / 1.1))
		for i = 0, drawers - 1 do
			local y = (i + 0.5) * (H / drawers)
			add(W - 0.4, 0.08, 0.1, 0, y + H / drawers / 2 - 0.1, -1.02, DARK_WOOD, M.Wood)
			add(0.8, 0.2, 0.2, 0, y - 0.1, -1.1, GOLD, M.Metal)
		end
	end)
end

local function tvT(W: number, H: number, frame: Color3)
	return shape(W, H, 2, function(add)
		add(W, H - 1.2, 0.4, 0, 1.2, 0.2, frame, M.SmoothPlastic, T)
		add(W - 0.4, H - 1.6, 0.1, 0, 1.4, -0.05, RGB(40, 60, 90), M.Glass)
		add(W * 0.5, 0.3, 2, 0, 0, 0, frame, M.SmoothPlastic, T)
		add(0.5, 0.9, 0.4, 0, 0.3, 0.2, frame, M.SmoothPlastic)
	end)
end

local function fridgeT(c: Color3, W: number)
	return shape(W, 7, 3, function(add)
		add(W, 7, 3, 0, 0, 0, c, M.Metal, T)
		add(W, 0.1, 0.1, 0, 4.6, -1.52, METAL, M.Metal)
		if W > 4 then
			add(0.1, 7, 0.1, 0, 0, -1.52, METAL, M.Metal)
		end
		add(0.2, 1.6, 0.2, W / 2 - 0.5, 2.6, -1.6, SILVER, M.Metal)
		add(0.2, 1.2, 0.2, W / 2 - 0.5, 5.2, -1.6, SILVER, M.Metal)
	end)
end

local function washerT(c: Color3)
	return shape(3, 3.4, 3, function(add, addCyl)
		add(3, 3.4, 3, 0, 0, 0, c, M.SmoothPlastic, T)
		addCyl(0.2, 2, 0, 0.6, -1.5, GLASS, M.Glass, { rot = V(0, 90, 0) })
		add(2.6, 0.4, 0.1, 0, 2.8, -1.52, METAL, M.SmoothPlastic)
	end)
end

local function stoveT(c: Color3)
	return shape(3, 3.4, 3, function(add, addCyl)
		add(3, 3.2, 3, 0, 0, 0, c, M.Metal, T)
		add(2.4, 1.4, 0.1, 0, 0.6, -1.52, BLACK, M.Glass)
		for _, x in ipairs({ -0.7, 0.7 }) do
			for _, z in ipairs({ -0.7, 0.7 }) do
				addCyl(0.2, 0.9, x, 3.2, z, BLACK, M.Metal)
			end
		end
	end)
end

local function bathtubT(c: Color3)
	return shape(6, 2.6, 3.2, function(add)
		add(6, 0.6, 3.2, 0, 0, 0, c, M.SmoothPlastic, T)
		add(6, 2, 0.3, 0, 0.6, -1.45, c, M.SmoothPlastic, T)
		add(6, 2, 0.3, 0, 0.6, 1.45, c, M.SmoothPlastic, T)
		add(0.3, 2, 3.2, -2.85, 0.6, 0, c, M.SmoothPlastic, T)
		add(0.3, 2, 3.2, 2.85, 0.6, 0, c, M.SmoothPlastic, T)
		add(5.4, 1.2, 2.6, 0, 0.6, 0, RGB(120, 190, 240), M.Glass, { transparency = 0.4 })
		add(0.3, 1, 0.3, 2.6, 2.6 - 1, 0, SILVER, M.Metal)
	end)
end

local function aquariumT(W: number, H: number, stand: Color3)
	return shape(W, H, 2.4, function(add, _, addBall)
		add(W, H * 0.4, 2.4, 0, 0, 0, stand, M.Wood, T)
		add(W, H * 0.6, 2.4, 0, H * 0.4, 0, GLASS, M.Glass, { transparency = 0.6 })
		add(W - 0.4, H * 0.5, 2, 0, H * 0.4, 0, RGB(60, 140, 220), M.Neon, { light = true, transparency = 0.6 })
		addBall(0, 0.5, -W / 4, H * 0.6, 0, RGB(255, 140, 40), M.SmoothPlastic)
		addBall(0, 0.4, W / 5, H * 0.7, 0.3, RGB(255, 220, 60), M.SmoothPlastic)
	end)
end

local function xmasTreeT()
	return shape(4, 8, 4, function(add, addCyl, addBall)
		add(1.6, 1.2, 1.6, 0, 0, 0, RGB(180, 50, 50), M.SmoothPlastic, T)
		addCyl(1.6, 4, 0, 1.2, 0, RGB(40, 120, 60), M.Grass)
		addCyl(1.6, 3, 0, 2.8, 0, RGB(40, 120, 60), M.Grass)
		addCyl(1.6, 2, 0, 4.4, 0, RGB(40, 120, 60), M.Grass)
		addCyl(1.2, 1, 0, 6, 0, RGB(40, 120, 60), M.Grass)
		addBall(0, 0.9, 0, 7.1, 0, GOLD, M.Neon, L)
		addBall(0, 0.4, -1.5, 2.2, -1, RGB(255, 60, 60), M.Neon)
		addBall(0, 0.4, 1.2, 3.6, -0.9, RGB(80, 160, 255), M.Neon)
		addBall(0, 0.4, -0.6, 5, -0.6, RGB(255, 220, 60), M.Neon)
	end)
end

local function mirrorT(frame: Color3)
	return shape(2.2, 6, 1, function(add)
		add(2.2, 6, 0.3, 0, 0, 0.2, frame, M.Wood, T)
		add(1.8, 5.4, 0.1, 0, 0.3, 0, RGB(220, 235, 245), M.Glass, { transparency = 0.1 })
		add(2.2, 0.3, 1, 0, 0, 0, frame, M.Wood, T)
	end)
end

local function coatRackT(c: Color3)
	return shape(2, 6, 2, function(add, addCyl)
		addCyl(0.3, 1.8, 0, 0, 0, c, M.Wood, T)
		add(0.3, 5.4, 0.3, 0, 0.3, 0, c, M.Wood, T)
		add(1.8, 0.2, 0.2, 0, 5.2, 0, c, M.Wood, T)
		add(0.2, 0.2, 1.8, 0, 5.4, 0, c, M.Wood, T)
		add(1, 1.6, 0.4, 0.5, 3.6, 0.3, RGB(60, 90, 150), M.Fabric)
	end)
end

local function arcadeT(c: Color3, screen: Color3)
	return shape(2.6, 6, 2.6, function(add)
		add(2.6, 6, 2.6, 0, 0, 0.1, c, M.SmoothPlastic, T)
		add(2.2, 1.8, 0.1, 0, 3.4, -1.25, screen, M.Neon, L)
		add(2.4, 0.3, 1, 0, 2.6, -1.4, BLACK, M.SmoothPlastic)
		add(0.3, 0.3, 0.3, -0.5, 2.9, -1.5, RGB(255, 60, 60), M.Neon)
		add(0.3, 0.3, 0.3, 0.5, 2.9, -1.5, RGB(60, 160, 255), M.Neon)
		add(2.6, 0.6, 0.2, 0, 5.4, -1.25, screen, M.Neon)
	end)
end

local function fireplaceT(c: Color3)
	return shape(6, 5, 2, function(add)
		add(6, 5, 2, 0, 0, 0.1, c, M.Brick, T)
		add(3, 2.4, 0.2, 0, 0.4, -0.95, BLACK, M.Slate)
		add(2.2, 1.2, 0.3, 0, 0.5, -0.9, RGB(255, 120, 30), M.Neon, L)
		add(6.6, 0.4, 2.4, 0, 4.6, 0, WOOD, M.Wood)
	end)
end

local function poolTableT(felt: Color3)
	return shape(8, 3, 4.6, function(add)
		add(8, 0.6, 4.6, 0, 2.2, 0, DARK_WOOD, M.Wood)
		add(7.4, 0.2, 4, 0, 2.8, 0, felt, M.Fabric, T)
		for _, x in ipairs({ -3.6, 3.6 }) do
			for _, z in ipairs({ -1.9, 1.9 }) do
				add(0.6, 2.2, 0.6, x, 0, z, DARK_WOOD, M.Wood)
			end
		end
	end)
end

local function jukeboxT(c: Color3)
	return shape(3, 5.6, 2, function(add, _, addBall)
		add(3, 4.2, 2, 0, 0, 0, c, M.Wood, T)
		addBall(0, 3, 0, 2.6, 0, RGB(255, 120, 200), M.Neon, L)
		add(2, 1.2, 0.1, 0, 1.6, -1.02, RGB(255, 220, 120), M.Neon)
		add(2.4, 0.6, 0.1, 0, 0.6, -1.02, BLACK, M.Fabric)
	end)
end

local function vendingT(c: Color3)
	return shape(3.6, 7, 3, function(add)
		add(3.6, 7, 3, 0, 0, 0, c, M.SmoothPlastic, T)
		add(2.4, 5, 0.1, -0.4, 1.4, -1.52, RGB(220, 240, 255), M.Neon, L)
		add(0.7, 2, 0.1, 1.3, 3.4, -1.52, BLACK, M.SmoothPlastic)
		add(2.4, 0.6, 0.1, -0.4, 0.5, -1.52, BLACK, M.SmoothPlastic)
	end)
end

local function pcDeskT(glow: Color3)
	return shape(6, 5.2, 3, function(add)
		add(6, 0.3, 3, 0, 2.7, 0, BLACK, M.SmoothPlastic)
		add(0.3, 2.7, 2.8, -2.8, 0, 0, BLACK, M.SmoothPlastic)
		add(0.3, 2.7, 2.8, 2.8, 0, 0, BLACK, M.SmoothPlastic)
		add(3.2, 1.9, 0.2, 0, 3.3, 0.8, BLACK, M.SmoothPlastic)
		add(3, 1.7, 0.1, 0, 3.4, 0.68, glow, M.Neon, TL)
		add(0.3, 0.3, 0.3, 0, 3, 0.9, BLACK, M.SmoothPlastic)
		add(2.4, 0.15, 0.8, 0, 3, -0.6, RGB(50, 50, 55), M.SmoothPlastic)
		add(1.2, 2.4, 2.4, 2.1, 0, 0, RGB(40, 40, 45), M.Glass)
		add(0.1, 2, 2, 1.55, 0.2, 0, glow, M.Neon, T)
	end)
end

local function drumsT(c: Color3)
	return shape(5, 4.4, 4, function(add, addCyl)
		addCyl(2, 2.6, 0, 0, 0.6, c, M.SmoothPlastic, { rot = V(0, 90, 0), tint = true })
		addCyl(1, 1.4, -1.4, 2.2, -0.6, c, M.SmoothPlastic, T)
		addCyl(1, 1.4, 1.4, 2.2, -0.6, c, M.SmoothPlastic, T)
		addCyl(1.6, 1.6, -2, 0, -1.2, c, M.SmoothPlastic, T)
		add(0.15, 3.6, 0.15, 2.1, 0, -1, SILVER, M.Metal)
		addCyl(0.08, 1.8, 2.1, 3.6, -1, GOLD, M.Metal)
	end)
end

local function treadmillT(c: Color3)
	return shape(3, 4.6, 6, function(add)
		add(3, 0.6, 6, 0, 0, 0, c, M.SmoothPlastic, T)
		add(2.4, 0.1, 5, 0, 0.6, 0, BLACK, M.Fabric)
		add(0.3, 4, 0.3, -1.3, 0.6, -2.6, c, M.Metal, T)
		add(0.3, 4, 0.3, 1.3, 0.6, -2.6, c, M.Metal, T)
		add(3, 0.8, 1, 0, 3.8, -2.6, BLACK, M.SmoothPlastic)
		add(1.4, 0.4, 0.1, 0, 4, -3.1, RGB(80, 220, 120), M.Neon)
	end)
end

local function telescopeT(c: Color3)
	return shape(3, 6, 4, function(add)
		add(0.2, 4, 0.2, -0.8, 0, 0.5, METAL, M.Metal)
		add(0.2, 4, 0.2, 0.8, 0, 0.5, METAL, M.Metal)
		add(0.2, 4, 0.2, 0, 0, -0.9, METAL, M.Metal)
		add(0.9, 0.9, 3.8, 0, 4, 0, c, M.Metal, { tint = true, rot = V(-30, 0, 0) })
	end)
end

local function pianoT(c: Color3, grand: boolean)
	if grand then
		return shape(6, 4.4, 7, function(add)
			add(6, 1.4, 7, 0, 2.2, 0, c, M.SmoothPlastic, T)
			add(5.6, 0.2, 6, 0, 3.6, 0.4, c, M.SmoothPlastic, { tint = true, rot = V(-15, 0, 0) })
			add(5, 0.3, 1, 0, 2.6, -3.3, WHITE, M.SmoothPlastic)
			add(4.8, 0.3, 0.4, 0, 2.9, -3.1, BLACK, M.SmoothPlastic)
			for _, pos in ipairs({ V(-2.6, 0, -3), V(2.6, 0, -3), V(0, 0, 3) }) do
				add(0.5, 2.2, 0.5, pos.X, 0, pos.Z, c, M.SmoothPlastic, T)
			end
		end)
	end
	return shape(6, 5, 2.4, function(add)
		add(6, 5, 1.6, 0, 0, 0.4, c, M.SmoothPlastic, T)
		add(6, 0.4, 1.2, 0, 2.4, -0.6, c, M.SmoothPlastic, T)
		add(5.4, 0.2, 0.8, 0, 2.8, -0.6, WHITE, M.SmoothPlastic)
	end)
end

local function statueT(c: Color3, mat: Enum.Material, H: number, glow: boolean?)
	return shape(3, H, 3, function(add, _, addBall)
		add(3, 1.5, 3, 0, 0, 0, RGB(230, 230, 225), M.Marble)
		add(1.8, H - 3.5, 1.8, 0, 1.5, 0, c, mat, if glow then TL else T)
		addBall(0, 1.8, 0, H - 2, 0, c, mat, if glow then TL else T)
	end)
end

local function bustT()
	return shape(2.4, 4.6, 2.4, function(add, _, addBall)
		add(2, 2, 2, 0, 0, 0, RGB(210, 205, 195), M.Marble)
		add(2.2, 1, 1.4, 0, 2, 0, RGB(240, 238, 232), M.Marble, T)
		addBall(0, 1.6, 0, 3, 0, RGB(240, 238, 232), M.Marble, T)
	end)
end

local function throneT()
	return shape(4, 7, 3.6, function(add)
		add(4, 2, 3.6, 0, 0, 0, GOLD, M.Foil, T)
		add(3.2, 0.4, 3, 0, 2, -0.2, RGB(170, 30, 40), M.Fabric)
		add(4, 5, 0.6, 0, 2, 1.5, GOLD, M.Foil, T)
		add(0.6, 1.4, 3.6, -1.7, 2, 0, GOLD, M.Foil, T)
		add(0.6, 1.4, 3.6, 1.7, 2, 0, GOLD, M.Foil, T)
		add(1, 1, 0.3, 0, 6, 1.3, RGB(220, 30, 60), M.Neon)
	end)
end

local function crystalTowerT(c: Color3)
	return shape(2.4, 7, 2.4, function(add, addCyl)
		addCyl(0.4, 2.4, 0, 0, 0, GOLD, M.Foil)
		add(0.3, 4.6, 0.3, 0, 0.4, 0, GOLD, M.Foil)
		add(1.6, 2, 1.6, 0, 5, 0, c, M.Glass, { tint = true, light = true, rot = V(0, 45, 0) })
		add(1, 1, 1, 0, 4.3, 0, c, M.Neon, TL)
	end)
end

local function fountainT(c: Color3)
	return shape(7, 5, 7, function(add, addCyl)
		addCyl(1.4, 7, 0, 0, 0, c, M.Marble, T)
		addCyl(0.2, 6.2, 0, 1.3, 0, RGB(110, 180, 240), M.Glass, { transparency = 0.3 })
		addCyl(2.8, 0.8, 0, 1.4, 0, c, M.Marble, T)
		addCyl(0.4, 2.6, 0, 4.2, 0, c, M.Marble, T)
		addCyl(0.4, 0.5, 0, 4.6, 0, RGB(140, 210, 255), M.Neon)
	end)
end

local function carT(c: Color3)
	return shape(5, 2.6, 9, function(add)
		add(5, 1.2, 9, 0, 0.6, 0, c, M.SmoothPlastic, T)
		add(4, 0.9, 4, 0, 1.7, 0.6, RGB(40, 50, 60), M.Glass)
		for _, x in ipairs({ -2.3, 2.3 }) do
			for _, z in ipairs({ -2.8, 2.8 }) do
				add(0.6, 1.6, 1.6, x, 0, z, BLACK, M.SmoothPlastic, { shape = CYL }) -- 바퀴 (축이 가로)
			end
		end
		add(1, 0.3, 0.1, -1.6, 1, -4.52, WARM, M.Neon)
		add(1, 0.3, 0.1, 1.6, 1, -4.52, WARM, M.Neon)
	end)
end

local function rocketT(c: Color3)
	return shape(3.4, 10, 3.4, function(add, addCyl, addBall)
		addCyl(6.5, 2.2, 0, 1.2, 0, c, M.Metal, T)
		addBall(0, 2.2, 0, 6.6, 0, RGB(220, 50, 50), M.SmoothPlastic)
		addCyl(1, 1.4, 0, 9, 0, RGB(220, 50, 50), M.SmoothPlastic)
		add(0.2, 2.4, 3.4, 0, 0, 0, RGB(220, 50, 50), M.SmoothPlastic)
		add(3.4, 2.4, 0.2, 0, 0, 0, RGB(220, 50, 50), M.SmoothPlastic)
		add(0.8, 0.8, 0.1, 0, 5, -1.12, GLASS, M.Glass)
	end)
end

local function safeT(c: Color3)
	return shape(3, 3.4, 3, function(add, addCyl)
		add(3, 3.4, 3, 0, 0, 0, c, M.DiamondPlate, T)
		addCyl(0.2, 1.2, 0, 1.1, -1.5, SILVER, M.Metal, { rot = V(0, 90, 0) })
		add(0.2, 1, 0.2, 1, 1.2, -1.6, SILVER, M.Metal)
	end)
end

local function goldBarsT()
	return shape(4, 2.2, 3, function(add)
		for row = 0, 2 do
			local count = 3 - row
			for i = 1, count do
				add(1.2, 0.7, 2.8, (i - (count + 1) / 2) * 1.3, row * 0.72, 0, GOLD, M.Foil, T)
			end
		end
	end)
end

local function dinoT()
	return shape(4, 7, 10, function(add)
		local bone = RGB(235, 225, 200)
		add(4, 0.6, 6, 0, 0, 0, RGB(90, 80, 70), M.Slate)
		add(0.5, 3.5, 0.5, -0.8, 0.6, 1, bone, M.Limestone, T)
		add(0.5, 3.5, 0.5, 0.8, 0.6, 1, bone, M.Limestone, T)
		add(1.2, 1.4, 5, 0, 4, 0.5, bone, M.Limestone, T)
		add(1, 1, 2.6, 0, 5, -3, bone, M.Limestone, T)
		add(1.4, 1.2, 1.8, 0, 5.8, -4.2, bone, M.Limestone, T)
		add(0.6, 0.6, 3, 0, 3.6, 4.4, bone, M.Limestone, T)
	end)
end

local function robotT(c: Color3)
	return shape(3, 6, 2.4, function(add, addCyl)
		addCyl(0.8, 2.4, 0, 0, 0, METAL, M.Metal)
		add(2.4, 2.6, 2, 0, 0.8, 0, c, M.Metal, T)
		add(1.8, 1.4, 1.6, 0, 3.6, 0, c, M.Metal, T)
		add(1.2, 0.3, 0.1, 0, 4.2, -0.82, RGB(80, 220, 255), M.Neon, L)
		add(0.1, 0.8, 0.1, 0, 5, 0, SILVER, M.Metal)
		add(0.5, 2, 0.5, -1.5, 1.4, 0, c, M.Metal, T)
		add(0.5, 2, 0.5, 1.5, 1.4, 0, c, M.Metal, T)
	end)
end

local function hotTubT(c: Color3)
	return shape(7, 2.6, 7, function(add, addCyl)
		addCyl(2.4, 7, 0, 0, 0, c, M.Wood, T)
		addCyl(0.3, 6.2, 0, 2.2, 0, RGB(90, 200, 240), M.Neon, { light = true, transparency = 0.3 })
	end)
end

local function massageChairT(c: Color3)
	return shape(3.4, 5, 4.6, function(add)
		add(3.4, 1.8, 3.4, 0, 0, -0.4, c, M.Fabric, T)
		add(3.4, 3.2, 1, 0, 1.8, 1.6, c, M.Fabric, { tint = true, rot = V(-15, 0, 0) })
		add(0.8, 1.2, 3.4, -1.3, 1.8, -0.4, c, M.Fabric, T)
		add(0.8, 1.2, 3.4, 1.3, 1.8, -0.4, c, M.Fabric, T)
		add(2, 1, 1.2, 0, 0, -1.8, BLACK, M.SmoothPlastic)
	end)
end

local function trophyT()
	return shape(2.4, 4.4, 2.4, function(add, addCyl)
		add(2, 1, 2, 0, 0, 0, DARK_WOOD, M.Wood)
		addCyl(1.4, 0.5, 0, 1, 0, GOLD, M.Foil, T)
		addCyl(1.6, 2.2, 0, 2.4, 0, GOLD, M.Foil, T)
		add(0.3, 1, 0.3, -1.25, 2.8, 0, GOLD, M.Foil, T)
		add(0.3, 1, 0.3, 1.25, 2.8, 0, GOLD, M.Foil, T)
	end)
end

local function neonSignT(c: Color3)
	return shape(5, 3.6, 1, function(add)
		add(5, 3, 0.3, 0, 0.6, 0.3, BLACK, M.SmoothPlastic)
		add(4, 0.4, 0.2, 0, 1, 0.05, c, M.Neon, TL)
		add(0.4, 2, 0.2, -1.8, 1.2, 0.05, c, M.Neon, T)
		add(0.4, 2, 0.2, 1.8, 1.2, 0.05, c, M.Neon, T)
		add(4, 0.4, 0.2, 0, 3, 0.05, c, M.Neon, T)
		add(2, 0.6, 1, 0, 0, 0, METAL, M.Metal)
	end)
end

local function grandClockT(c: Color3)
	return shape(2.4, 7.4, 1.4, function(add, _, addBall)
		add(2.4, 7.4, 1.4, 0, 0, 0, c, M.Wood, T)
		add(1.8, 1.8, 0.1, 0, 5.2, -0.72, WHITE, M.SmoothPlastic)
		add(0.1, 0.7, 0.12, 0, 6, -0.78, BLACK, M.SmoothPlastic)
		add(1.2, 3, 0.1, 0, 1, -0.72, RGB(40, 30, 25), M.Glass)
		addBall(0, 0.7, 0, 1.4, -0.75, GOLD, M.Foil)
	end)
end

local function ufoT()
	return shape(8, 4, 8, function(add, addCyl, addBall)
		addCyl(0.8, 2.4, 0, 0, 0, METAL, M.Metal)
		addCyl(1, 8, 0, 1, 0, SILVER, M.Metal, T)
		addBall(0, 3.2, 0, 0.8, 0, GLASS, M.Glass, { transparency = 0.3 })
		addCyl(0.3, 7, 0, 0.8, 0, RGB(120, 255, 160), M.Neon, L)
	end)
end

local function dragonT(c: Color3)
	return shape(6, 8, 6, function(add)
		add(5, 1.2, 5, 0, 0, 0, RGB(60, 60, 65), M.Slate)
		add(2, 3, 3, 0, 1.2, 0.6, c, M.Foil, T)
		add(1.2, 2.6, 1.2, 0, 4, -0.4, c, M.Foil, T)
		add(1.4, 1.2, 2, 0, 6.2, -1.2, c, M.Foil, T)
		add(5.6, 0.3, 2.4, 0, 4.8, 1.4, c, M.Foil, { tint = true, rot = V(0, 0, 0) })
		add(0.3, 0.3, 0.3, -0.4, 6.8, -2.1, RGB(255, 40, 40), M.Neon)
		add(0.3, 0.3, 0.3, 0.4, 6.8, -2.1, RGB(255, 40, 40), M.Neon)
		add(0.8, 0.8, 3, 0, 1.4, 3, c, M.Foil, T)
	end)
end

local function chandelierT()
	return shape(4, 8, 4, function(add, addCyl, addBall)
		addCyl(0.4, 2.4, 0, 0, 0, GOLD, M.Foil)
		add(0.3, 5, 0.3, 0, 0.4, 0, GOLD, M.Foil)
		addCyl(0.4, 4, 0, 5.4, 0, GOLD, M.Foil, T)
		for _, pos in ipairs({ V(-1.5, 0, 0), V(1.5, 0, 0), V(0, 0, -1.5), V(0, 0, 1.5) }) do
			addBall(0, 0.8, pos.X, 5.8, pos.Z, WARM, M.Neon, L)
		end
		addBall(0, 1.4, 0, 6.4, 0, RGB(220, 240, 255), M.Glass)
	end)
end

local function goldToiletT()
	return shape(2.4, 3.4, 3.4, function(add)
		add(1.6, 1.6, 1.6, 0, 0, 0, GOLD, M.Foil, T)
		add(2.2, 0.5, 2.6, 0, 1.6, -0.3, GOLD, M.Foil, T)
		add(2.2, 1.8, 0.8, 0, 1.6, 1.3, GOLD, M.Foil, T)
	end)
end

local function cabinetT(c: Color3)
	return shape(4, 4.4, 2, function(add)
		add(4, 4.4, 2, 0, 0, 0, c, M.Wood, T)
		add(0.1, 4, 0.1, 0, 0.2, -1.02, DARK_WOOD, M.Wood)
		add(0.2, 0.6, 0.2, -0.3, 2.2, -1.1, SILVER, M.Metal)
		add(0.2, 0.6, 0.2, 0.3, 2.2, -1.1, SILVER, M.Metal)
	end)
end

----------------------------------------------------------------
-- 마당·야외 틀 (수영장, 정원, 놀이기구)
----------------------------------------------------------------

local WATER = RGB(60, 165, 235)

local function poolT(W: number, D: number, rim: Color3, diving: boolean)
	return shape(W, if diving then 3 else 1.6, D, function(add)
		add(W, 0.3, D, 0, 0, 0, RGB(110, 190, 225), M.Concrete)
		add(W, 1.6, 1, 0, 0, -(D / 2 - 0.5), rim, M.Marble, T)
		add(W, 1.6, 1, 0, 0, D / 2 - 0.5, rim, M.Marble, T)
		add(1, 1.6, D - 2, -(W / 2 - 0.5), 0, 0, rim, M.Marble, T)
		add(1, 1.6, D - 2, W / 2 - 0.5, 0, 0, rim, M.Marble, T)
		add(W - 2, 1.1, D - 2, 0, 0.3, 0, WATER, M.Glass, { transparency = 0.35 })
		-- 사다리
		add(0.2, 2.2, 0.2, W / 2 - 2.2, 0.3, -(D / 2 - 1.1), SILVER, M.Metal)
		add(0.2, 2.2, 0.2, W / 2 - 1.2, 0.3, -(D / 2 - 1.1), SILVER, M.Metal)
		if diving then
			add(1.6, 0.3, 4, 0, 2.7, D / 2 - 1.5, WHITE, M.SmoothPlastic)
			add(1.2, 1.1, 1.2, 0, 1.6, D / 2 - 0.6, SILVER, M.Metal)
		end
	end)
end

local function kidsPoolT(c: Color3)
	return shape(7, 1.4, 7, function(add, addCyl)
		addCyl(1.4, 7, 0, 0, 0, c, M.SmoothPlastic, T)
		addCyl(0.2, 6, 0, 1.25, 0, WATER, M.Glass, { transparency = 0.3 })
		add(0.8, 0.8, 0.8, 1.5, 1.4, 1, RGB(255, 220, 60), M.SmoothPlastic) -- 고무 오리
	end)
end

local function sunbedT(c: Color3)
	return shape(2.4, 1.8, 5.4, function(add)
		add(2.4, 0.3, 5.4, 0, 0.6, 0, WHITE, M.SmoothPlastic)
		add(2.2, 0.3, 3.4, 0, 0.9, -0.9, c, M.Fabric, T)
		add(2.2, 0.3, 2, 0, 1.2, 1.8, c, M.Fabric, { tint = true, rot = V(30, 0, 0) })
		for _, x in ipairs({ -1, 1 }) do
			for _, z in ipairs({ -2.4, 2.4 }) do
				add(0.2, 0.6, 0.2, x, 0, z, SILVER, M.Metal)
			end
		end
	end)
end

local function parasolT(c: Color3)
	return shape(6, 7, 6, function(_add, addCyl)
		addCyl(0.4, 1.6, 0, 0, 0, BLACK, M.SmoothPlastic)
		addCyl(6.4, 0.25, 0, 0.4, 0, WHITE, M.Metal)
		addCyl(0.5, 6, 0, 6.2, 0, c, M.Fabric, T)
	end)
end

local function bbqT()
	return shape(3.6, 4, 2.4, function(add, addCyl)
		for _, x in ipairs({ -1.4, 1.4 }) do
			add(0.3, 2.4, 0.3, x, 0, 0, BLACK, M.Metal)
		end
		add(3.2, 1.2, 2.2, 0, 2.4, 0, BLACK, M.Metal, T)
		add(2.8, 0.1, 1.8, 0, 3.6, 0, RGB(255, 110, 40), M.Neon, L)
		add(0.8, 0.2, 0.4, -0.6, 3.7, 0, RGB(150, 60, 40), M.SmoothPlastic) -- 고기
		add(0.8, 0.2, 0.4, 0.6, 3.7, 0.2, RGB(150, 60, 40), M.SmoothPlastic)
	end)
end

local function trampolineT(c: Color3)
	return shape(8, 2.2, 8, function(add, addCyl)
		for _, x in ipairs({ -2.6, 2.6 }) do
			for _, z in ipairs({ -2.6, 2.6 }) do
				add(0.3, 1.8, 0.3, x, 0, z, SILVER, M.Metal)
			end
		end
		addCyl(0.4, 8, 0, 1.8, 0, c, M.SmoothPlastic, T)
		addCyl(0.45, 6.8, 0, 1.8, 0, BLACK, M.Fabric)
	end)
end

local function swingT(c: Color3)
	return shape(8, 7, 3, function(add)
		for _, x in ipairs({ -3.8, 3.8 }) do
			add(0.4, 7, 0.4, x, 0, -1.2, c, M.Metal, T)
			add(0.4, 7, 0.4, x, 0, 1.2, c, M.Metal, T)
		end
		add(8, 0.4, 0.4, 0, 6.6, 0, c, M.Metal, T)
		for _, x in ipairs({ -1.8, 1.8 }) do
			add(0.1, 4.8, 0.1, x - 0.7, 1.8, 0, SILVER, M.Metal)
			add(0.1, 4.8, 0.1, x + 0.7, 1.8, 0, SILVER, M.Metal)
			add(1.8, 0.3, 1, x, 1.5, 0, RGB(240, 200, 60), M.SmoothPlastic)
		end
	end)
end

local function slideT(c: Color3)
	return shape(3, 6, 10, function(add)
		add(3, 6, 3, 0, 0, 3.5, c, M.SmoothPlastic, T) -- 계단 탑
		add(2.4, 0.4, 8, 0, 2.6, -1.4, RGB(255, 220, 70), M.SmoothPlastic, { rot = V(-35, 0, 0) })
	end)
end

local function gardenTreeT(leaf: Color3, size: number)
	return shape(size, size + 4, size, function(_add, addCyl, addBall)
		addCyl(4.5, 1.2, 0, 0, 0, DARK_WOOD, M.Wood)
		addBall(0, size, 0, 4, 0, leaf, M.Grass, T)
	end)
end

local function hedgeT(c: Color3)
	return shape(6, 3, 2, function(add)
		add(6, 3, 2, 0, 0, 0, c, M.Grass, T)
	end)
end

local function flowerBedT(flower: Color3)
	return shape(6, 1.6, 3, function(add, _addCyl, addBall)
		add(6, 0.8, 3, 0, 0, 0, RGB(120, 80, 50), M.Wood)
		add(5.6, 0.2, 2.6, 0, 0.8, 0, RGB(80, 55, 35), M.Ground)
		for i = 0, 4 do
			addBall(0, 0.8, -2.2 + i * 1.1, 0.9, (i % 2) * 0.8 - 0.4, flower, M.SmoothPlastic, T)
		end
	end)
end

local function gardenLightT(c: Color3)
	return shape(1.2, 5, 1.2, function(add, addCyl)
		addCyl(4, 0.4, 0, 0, 0, BLACK, M.Metal)
		add(1.2, 1, 1.2, 0, 4, 0, c, M.Neon, TL)
	end)
end

local function mailboxT(c: Color3)
	return shape(1.6, 4, 2.2, function(add)
		add(0.3, 3, 0.3, 0, 0, 0, DARK_WOOD, M.Wood)
		add(1.6, 1, 2.2, 0, 3, 0, c, M.Metal, T)
		add(0.1, 0.8, 0.3, 0.85, 3.4, 0.4, RGB(220, 40, 40), M.SmoothPlastic)
	end)
end

----------------------------------------------------------------
-- 가구 목록
----------------------------------------------------------------

local items: { ItemDef } = {}

local function addItem(id: string, name: string, price: number, weight: number, size: Vector3, parts: { PartDef }, hideSpot: string?)
	local tintable = false
	local hasLight = false
	for _, part in ipairs(parts) do
		if part.tint then
			tintable = true
		end
		if part.light then
			hasLight = true
		end
	end
	local tier = if price < 2000 then 1 elseif price < 10000 then 2 elseif price < 50000 then 3 else 4
	table.insert(items, {
		id = id,
		name = name,
		price = price,
		weight = weight,
		tier = tier,
		hideSpot = hideSpot,
		size = size,
		parts = parts,
		tintable = tintable,
		lightRange = if hasLight then math.clamp(size.Y * 3, 12, 24) else nil,
	})
end

-- 가격대 1 (2천 코인 미만)
local s, p
s, p = chairT(WOOD, DARK_WOOD); addItem("chair", "의자", 800, 1, s, p)
s, p = plantT("bush", RGB(190, 95, 60), RGB(70, 150, 60), 4); addItem("plant", "화분", 500, 1, s, p)
s, p = floorLampT(METAL, WARM, 6, 1.6); addItem("lamp", "스탠드 조명", 1200, 1, s, p)
s, p = chairT(RGB(200, 60, 55), WHITE); addItem("chair_red", "빨간 의자", 900, 1, s, p)
s, p = chairT(WHITE, LIGHT_WOOD); addItem("chair_white", "하얀 의자", 950, 1, s, p)
s, p = stoolT(LIGHT_WOOD, 2.6); addItem("stool", "원목 스툴", 400, 1, s, p)
s, p = stoolT(RGB(200, 50, 50), 3.8); addItem("stool_bar", "바 스툴", 700, 1, s, p)
s, p = plantT("cactus", RGB(210, 150, 90), RGB(80, 150, 70), 4.6); addItem("cactus", "선인장", 600, 1, s, p)
s, p = plantT("flower", RGB(240, 240, 240), RGB(255, 120, 170), 4); addItem("flower_pot", "꽃 화분", 700, 1, s, p)
s, p = plantT("bonsai", RGB(60, 60, 70), RGB(60, 130, 60), 4); addItem("bonsai", "분재", 1800, 1, s, p)
s, p = deskLampT(RGB(60, 120, 200)); addItem("desk_lamp", "책상 조명", 600, 1, s, p)
s, p = floorLampT(WHITE, RGB(255, 245, 220), 7, 2); addItem("lamp_modern", "모던 스탠드", 1500, 1, s, p)
s, p = rugT(RGB(170, 60, 60), RGB(230, 200, 150), 6, 4, false); addItem("rug_small", "작은 러그", 500, 1, s, p)
s, p = rugT(RGB(80, 110, 170), WHITE, 6, 6, true); addItem("rug_round", "둥근 러그", 900, 1, s, p)
s, p = beanbagT(RGB(240, 150, 60)); addItem("beanbag", "빈백", 1400, 2, s, p)
s, p = crateT(LIGHT_WOOD); addItem("crate", "나무 상자", 1000, 3, s, p, "상자 안")
s, p = vaseT(RGB(90, 150, 200), RGB(255, 200, 60)); addItem("vase", "도자기 꽃병", 800, 1, s, p)
s, p = teddyT(RGB(170, 120, 80)); addItem("teddy", "곰인형", 1200, 1, s, p)
s, p = binT(SILVER); addItem("trash", "휴지통", 300, 1, s, p)
s, p = cushionT(RGB(230, 120, 150)); addItem("cushion", "방석", 350, 1, s, p)
s, p = booksT(); addItem("books", "책 더미", 450, 1, s, p)
s, p = smallClockT(WOOD); addItem("table_clock", "탁상 시계", 650, 1, s, p)
s, p = candleT(GOLD); addItem("candle", "촛대", 750, 1, s, p)
s, p = fanT(WHITE); addItem("fan", "선풍기", 1300, 2, s, p)
s, p = radioT(RGB(200, 80, 60)); addItem("radio", "라디오", 1600, 1, s, p)
s, p = giftT(RGB(220, 50, 60), GOLD); addItem("gift", "선물 상자", 1900, 2, s, p)

-- 가격대 2 (1만 코인 미만)
s, p = tableT(WOOD, DARK_WOOD, 6, 3, 4, false); addItem("table", "식탁", 3000, 4, s, p, "식탁 밑")
s, p = bookshelfT(DARK_WOOD, 4, 6); addItem("bookshelf", "책장", 5000, 5, s, p)
s, p = sofaT(RGB(90, 110, 160), 6); addItem("sofa", "소파", 6000, 6, s, p, "소파 뒤")
s, p = bedT(DARK_WOOD, RGB(90, 130, 200), 5, 8, false); addItem("bed", "침대", 8000, 7, s, p, "침대 밑")
s, p = tableT(LIGHT_WOOD, LIGHT_WOOD, 4, 1.8, 2.6, false); addItem("coffee_table", "커피 테이블", 2200, 3, s, p)
s, p = tableT(WHITE, METAL, 4.4, 3, 4.4, true); addItem("round_table", "원형 테이블", 3500, 4, s, p, "테이블 밑")
s, p = deskT(LIGHT_WOOD); addItem("desk", "책상", 2800, 4, s, p, "책상 밑")
s, p = bookshelfT(WHITE, 5, 8); addItem("bookshelf_tall", "큰 책장", 7500, 7, s, p)
s, p = sofaT(RGB(150, 90, 60), 3); addItem("armchair", "안락의자", 4000, 4, s, p)
s, p = sofaT(RGB(60, 120, 200), 6); addItem("sofa_blue", "파란 소파", 6500, 6, s, p, "소파 뒤")
s, p = sofaT(RGB(220, 200, 170), 4.4); addItem("sofa_small", "2인 소파", 4500, 5, s, p, "소파 뒤")
s, p = bedT(LIGHT_WOOD, RGB(240, 170, 190), 4, 7, false); addItem("bed_single", "싱글 침대", 5500, 6, s, p, "침대 밑")
s, p = bunkBedT(WOOD, RGB(80, 160, 110)); addItem("bunk_bed", "2층 침대", 9000, 8, s, p, "침대 밑")
s, p = wardrobeT(WHITE, 4, 7); addItem("wardrobe_white", "하얀 옷장", 9500, 8, s, p, "옷장 안")
s, p = dresserT(WOOD, 4, 3.4); addItem("dresser", "서랍장", 3800, 4, s, p)
s, p = dresserT(DARK_WOOD, 2, 2.2); addItem("nightstand", "협탁", 2000, 2, s, p)
s, p = cabinetT(LIGHT_WOOD); addItem("cabinet", "수납장", 4200, 5, s, p, "수납장 안")
s, p = tvT(5, 4.2, BLACK); addItem("tv_small", "작은 TV", 6000, 3, s, p)
s, p = washerT(WHITE); addItem("washer", "세탁기", 7000, 7, s, p)
s, p = stoveT(SILVER); addItem("stove", "가스레인지", 6500, 6, s, p)
s, p = bathtubT(WHITE); addItem("bathtub", "욕조", 8500, 8, s, p, "욕조 안")
s, p = aquariumT(3.6, 4, DARK_WOOD); addItem("aquarium_small", "작은 어항", 4800, 4, s, p)
s, p = xmasTreeT(); addItem("xmas_tree", "크리스마스 트리", 7777, 5, s, p)
s, p = plantT("palm", RGB(230, 230, 225), RGB(60, 150, 70), 7); addItem("plant_palm", "야자수 화분", 3200, 3, s, p)
s, p = mirrorT(GOLD); addItem("mirror", "전신 거울", 2600, 3, s, p)
s, p = coatRackT(DARK_WOOD); addItem("coat_rack", "옷걸이", 2100, 2, s, p)
s, p = grandClockT(DARK_WOOD); addItem("grandfather_clock", "괘종시계", 9800, 6, s, p)

-- 가격대 3 (5만 코인 미만)
s, p = wardrobeT(WOOD, 4, 7); addItem("wardrobe", "옷장", 10000, 8, s, p, "옷장 안")
s, p = tvT(6, 4.5, BLACK); addItem("tv", "TV", 15000, 5, s, p)
s, p = fridgeT(WHITE, 3.6); addItem("fridge", "냉장고", 20000, 10, s, p)
s, p = tvT(9, 6, RGB(40, 40, 45)); addItem("tv_big", "대형 TV", 28000, 8, s, p)
s, p = fridgeT(SILVER, 5.4); addItem("fridge_double", "양문형 냉장고", 35000, 13, s, p)
s, p = arcadeT(RGB(40, 60, 160), RGB(80, 220, 255)); addItem("arcade", "오락기", 22000, 9, s, p)
s, p = arcadeT(RGB(230, 90, 160), RGB(255, 230, 90)); addItem("arcade_pink", "핑크 오락기", 24000, 9, s, p)
s, p = fireplaceT(RGB(170, 85, 65)); addItem("fireplace", "벽난로", 30000, 12, s, p)
s, p = poolTableT(RGB(40, 130, 70)); addItem("pool_table", "당구대", 40000, 14, s, p, "당구대 밑")
s, p = jukeboxT(RGB(150, 70, 40)); addItem("jukebox", "주크박스", 26000, 9, s, p)
s, p = vendingT(RGB(200, 40, 50)); addItem("vending", "자판기", 18000, 12, s, p)
s, p = pcDeskT(RGB(120, 90, 255)); addItem("pc_desk", "게이밍 컴퓨터", 32000, 8, s, p, "책상 밑")
s, p = drumsT(RGB(200, 40, 50)); addItem("drums", "드럼 세트", 27000, 9, s, p)
s, p = treadmillT(RGB(60, 60, 65)); addItem("treadmill", "러닝머신", 16000, 11, s, p)
s, p = telescopeT(WHITE); addItem("telescope", "망원경", 13000, 5, s, p)
s, p = bedT(WHITE, RGB(200, 180, 150), 7, 8, false); addItem("bed_king", "킹사이즈 침대", 45000, 12, s, p, "침대 밑")
s, p = lSofaT(RGB(110, 110, 120)); addItem("sofa_l", "L자 소파", 33000, 12, s, p, "소파 뒤")
s, p = massageChairT(RGB(60, 40, 35)); addItem("massage_chair", "안마의자", 38000, 12, s, p)
s, p = aquariumT(7, 6, BLACK); addItem("aquarium_big", "대형 수족관", 48000, 14, s, p)
s, p = bedT(WHITE, RGB(255, 170, 210), 6, 8, true); addItem("bed_canopy", "공주 침대", 42000, 12, s, p, "침대 밑")
s, p = wardrobeT(RGB(240, 220, 230), 7, 8); addItem("wardrobe_big", "드레스룸 옷장", 25000, 12, s, p, "옷장 안")
s, p = trophyT(); addItem("trophy", "우승 트로피", 15000, 5, s, p)
s, p = neonSignT(RGB(255, 80, 200)); addItem("neon_sign", "네온사인", 11000, 4, s, p)
s, p = hotTubT(DARK_WOOD); addItem("hot_tub_small", "나무 욕조", 19000, 12, s, p, "물속")

-- 가격대 4 (5만 코인 이상)
s, p = pianoT(BLACK, false); addItem("piano", "피아노", 60000, 14, s, p)
s, p = statueT(GOLD, M.Foil, 7); addItem("statue", "황금 동상", 200000, 18, s, p)
s, p = pianoT(WHITE, true); addItem("piano_white", "하얀 그랜드 피아노", 90000, 16, s, p)
s, p = statueT(SILVER, M.Metal, 7); addItem("statue_silver", "은 동상", 80000, 16, s, p)
s, p = statueT(RGB(180, 230, 255), M.Glass, 8, true); addItem("statue_diamond", "다이아 동상", 500000, 20, s, p)
s, p = bustT(); addItem("bust", "대리석 흉상", 55000, 12, s, p)
s, p = throneT(); addItem("throne", "황금 왕좌", 150000, 16, s, p)
s, p = crystalTowerT(RGB(160, 220, 255)); addItem("crystal_lamp", "크리스탈 조명탑", 70000, 10, s, p)
s, p = fountainT(RGB(235, 235, 230)); addItem("fountain", "분수대", 120000, 18, s, p)
s, p = carT(RGB(220, 30, 40)); addItem("car", "스포츠카 모형", 250000, 20, s, p)
s, p = rocketT(WHITE); addItem("rocket", "로켓 모형", 180000, 16, s, p)
s, p = safeT(METAL); addItem("safe", "금고", 65000, 15, s, p, "금고 안")
s, p = goldBarsT(); addItem("gold_bars", "금괴 더미", 300000, 20, s, p)
s, p = dinoT(); addItem("dino", "공룡 화석", 220000, 18, s, p)
s, p = robotT(SILVER); addItem("robot", "로봇 집사", 160000, 15, s, p)
s, p = hotTubT(RGB(240, 240, 240)); addItem("hot_tub", "자쿠지", 95000, 16, s, p, "물속")
s, p = ufoT(); addItem("ufo", "UFO 모형", 400000, 18, s, p)
s, p = dragonT(GOLD); addItem("dragon", "황금 드래곤 조각상", 350000, 20, s, p)
s, p = chandelierT(); addItem("chandelier", "황금 샹들리에 스탠드", 110000, 12, s, p)
s, p = goldToiletT(); addItem("gold_toilet", "황금 변기", 77000, 12, s, p)
s, p = pcDeskT(RGB(255, 60, 60)); addItem("pc_desk_pro", "프로게이머 컴퓨터", 85000, 10, s, p, "책상 밑")
s, p = carT(RGB(40, 40, 45)); addItem("car_black", "검정 스포츠카 모형", 270000, 20, s, p)

-- 🏊 마당·야외 (앞마당 꾸미기)
s, p = mailboxT(RGB(60, 110, 200)); addItem("mailbox", "우체통", 700, 2, s, p)
s, p = hedgeT(RGB(60, 140, 60)); addItem("hedge", "정원 울타리 나무", 900, 3, s, p, "덤불 속")
s, p = flowerBedT(RGB(255, 90, 140)); addItem("flower_bed", "꽃밭", 1200, 3, s, p)
s, p = gardenLightT(RGB(255, 235, 180)); addItem("garden_light", "정원 조명", 1600, 2, s, p)
s, p = gardenTreeT(RGB(70, 150, 70), 6); addItem("garden_tree", "정원 나무", 2500, 6, s, p, "나무 뒤")
s, p = parasolT(RGB(230, 70, 70)); addItem("parasol", "파라솔", 3000, 3, s, p)
s, p = sunbedT(RGB(80, 170, 230)); addItem("sunbed", "선베드", 4000, 4, s, p)
s, p = bbqT(); addItem("bbq", "바베큐 그릴", 6000, 6, s, p)
s, p = kidsPoolT(RGB(255, 140, 180)); addItem("kids_pool", "어린이 풀장", 8000, 5, s, p, "물속")
s, p = trampolineT(RGB(60, 120, 220)); addItem("trampoline", "트램펄린", 12000, 8, s, p)
s, p = swingT(RGB(220, 60, 60)); addItem("swing", "그네", 15000, 9, s, p)
s, p = slideT(RGB(80, 180, 90)); addItem("slide", "미끄럼틀", 25000, 10, s, p)
s, p = poolT(10, 8, WHITE, false); addItem("pool", "수영장", 60000, 18, s, p, "물속")
s, p = poolT(16, 11, RGB(235, 230, 215), true); addItem("pool_big", "대저택 수영장 (다이빙대)", 180000, 25, s, p, "물속")

-- 🎉 토요일 이벤트 한정 (마트 평소 진열에는 안 나옴. 수익 2배)
local function crownT()
	return shape(3, 4, 3, function(add, addCyl)
		add(2.4, 1.4, 2.4, 0, 0, 0, RGB(90, 30, 110), M.Marble)
		addCyl(2.2, 0.7, 0, 1.6, 0, GOLD, M.Foil)
		for i = 0, 5 do
			local angle = i / 6 * math.pi * 2
			add(0.35, 1.2, 0.35, math.cos(angle) * 0.9, 2.2, math.sin(angle) * 0.9, if i % 2 == 0 then GOLD else RGB(255, 70, 90), M.Neon)
		end
	end)
end
local function addLimited(...)
	addItem(...)
	items[#items].limited = true
end
s, p = crownT(); addLimited("champion_crown", "챔피언 왕관", 100000, 10, s, p)
s, p = statueT(RGB(90, 230, 110), M.Neon, 7); addLimited("alien_statue", "외계인 동상", 90000, 14, s, p)
s, p = crystalTowerT(RGB(120, 255, 140)); addLimited("alien_crystal", "외계 수정탑", 70000, 10, s, p)
s, p = bedT(RGB(60, 50, 110), RGB(130, 90, 230), 6, 8, true); addLimited("space_bed", "우주 침대", 60000, 12, s, p, "침대 밑")
s, p = floorLampT(SILVER, RGB(190, 215, 255), 8, 2.4); addLimited("moon_lamp", "달빛 조명", 50000, 6, s, p)

local FurnitureCatalog = {}
FurnitureCatalog.list = items
FurnitureCatalog.byId = {} :: { [string]: ItemDef }
FurnitureCatalog.byTier = { {}, {}, {}, {} } :: { { ItemDef } }

-- 가격 순으로 정렬해서 가격대별로 나눔
table.sort(items, function(a, b)
	return a.price < b.price
end)
for _, def in ipairs(items) do
	FurnitureCatalog.byId[def.id] = def
	if not def.limited then
		table.insert(FurnitureCatalog.byTier[def.tier], def)
	end
end

-- 🎨 가구 색 (놓은 뒤 바꿀 수 있음). ✨ 는 프리미엄 인테리어 게임패스
FurnitureCatalog.TINTS = {
	{ id = "", name = "기본", color = RGB(200, 200, 200) },
	{ id = "red", name = "빨강", color = RGB(210, 60, 55) },
	{ id = "orange", name = "주황", color = RGB(240, 140, 50) },
	{ id = "yellow", name = "노랑", color = RGB(250, 215, 80) },
	{ id = "green", name = "초록", color = RGB(80, 170, 90) },
	{ id = "mint", name = "민트", color = RGB(150, 225, 200) },
	{ id = "sky", name = "하늘", color = RGB(130, 190, 240) },
	{ id = "blue", name = "파랑", color = RGB(55, 95, 190) },
	{ id = "purple", name = "보라", color = RGB(140, 90, 200) },
	{ id = "pink", name = "분홍", color = RGB(250, 160, 200) },
	{ id = "white", name = "흰색", color = RGB(245, 245, 245) },
	{ id = "black", name = "검정", color = RGB(35, 35, 40) },
	{ id = "brown", name = "갈색", color = RGB(120, 80, 50) },
	{ id = "gold", name = "✨ 황금", color = RGB(255, 200, 60), material = M.Foil, pass = "PremiumSkins" },
	{ id = "neon", name = "✨ 네온", color = RGB(255, 80, 220), material = M.Neon, pass = "PremiumSkins" },
	{ id = "ice", name = "✨ 얼음", color = RGB(180, 230, 255), material = M.Ice, pass = "PremiumSkins" },
	{ id = "marble", name = "✨ 대리석", color = RGB(240, 238, 232), material = M.Marble, pass = "PremiumSkins" },
} :: { Tint }

-- 🌟 특별 가구. chance = 마트에 새로 들어올 때 확률, eventChance = 골든 러시 때 확률
-- price 배수보다 income 배수가 커서 훔칠 가치가 큼
FurnitureCatalog.VARIANTS = {
	gold = { name = "🌟 골든 %s", price = 2.5, income = 3, chance = 0.06, eventChance = 0.35 },
	rainbow = { name = "🌈 레인보우 %s", price = 6, income = 8, chance = 0.015, eventChance = 0.08 },
}

local variantCache: { [string]: ItemDef } = {}

-- variant 를 주면 이름·가격이 바뀐 특별 가구. 모르는 variant 면 보통 가구
function FurnitureCatalog.get(id: string, variant: string?): ItemDef?
	local def = FurnitureCatalog.byId[id]
	local info = if variant then FurnitureCatalog.VARIANTS[variant] else nil
	if not def or not info then
		return def
	end
	local key = variant .. ":" .. id
	local special = variantCache[key]
	if not special then
		special = table.clone(def)
		special.name = string.format(info.name, def.name)
		special.price = math.floor(def.price * info.price)
		special.tintable = false
		special.variant = variant
		variantCache[key] = special
	end
	return special
end

-- 집에 놓았을 때 초당 버는 코인. 비쌀수록 많지만, 비싼 만큼 그대로 늘지는 않음
function FurnitureCatalog.incomeOf(def: ItemDef): number
	local base = FurnitureCatalog.byId[def.id].price
	local info = if def.variant then FurnitureCatalog.VARIANTS[def.variant] else nil
	local income = base ^ 0.6 / 25 * (if info then info.income else 1) * (if def.limited then 2 else 1)
	return math.max(1, math.floor(income + 0.5))
end

function FurnitureCatalog.getTint(id: string?): Tint?
	if not id or id == "" then
		return nil
	end
	for _, tint in ipairs(FurnitureCatalog.TINTS) do
		if tint.id == id then
			return tint
		end
	end
	return nil
end

return FurnitureCatalog
