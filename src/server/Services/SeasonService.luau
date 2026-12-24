--[[
	SeasonService: 계절에 맞춰 마을을 바꿈 (날짜·색은 src/shared/Seasons.luau).

	- 땅·마당·나뭇잎 색, 화면 색감
	- 나무 주변: 눈 더미 / 꽃 / 낙엽
	- 마트 서쪽 계절 광장 (MapLayout.PLAZA): 🎄 큰 트리 / ⛄ 눈사람 / 🌸 벚나무 / 🏖️ 해변 / 🍁 단풍나무
	- 눈·꽃잎·낙엽이 내리는 건 각자 화면에서 (src/client/SeasonClient.luau)
	- 집 지붕의 눈, 처마 전구는 HouseService 가 집을 지을 때 붙임

	Studio 에서 게임 실행 중에 서버 쪽 Workspace 의 Season Attribute 를 바꾸면 바로 바뀜
	(spring / summer / autumn / winter / christmas)
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local Seasons = require(ReplicatedStorage.Shared.Seasons)

local SeasonService = {}

local RGB = Color3.fromRGB
local M = Enum.Material
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- 원기둥 세우기
local SNOW = RGB(248, 251, 255)
local LIGHT_COLORS = { RGB(255, 70, 70), RGB(255, 210, 70), RGB(80, 220, 110), RGB(90, 160, 255) }

local center = Vector3.new(MapLayout.PLAZA.x, 0, MapLayout.PLAZA.z)

-- 장식은 기본적으로 안 부딪히고, 다른 기능(레이캐스트)에도 안 걸림
local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, solid: boolean?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = solid == true
	p.CanQuery = solid == true
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.Parent = parent
	return p
end

local function ball(parent: Instance, name: string, diameter: number, position: Vector3, color: Color3, material: Enum.Material?, solid: boolean?): Part
	local p = part(parent, name, Vector3.one * diameter, CFrame.new(position), color, material, solid)
	p.Shape = Enum.PartType.Ball
	return p
end

-- position = 바닥 가운데
local function cylinder(parent: Instance, name: string, height: number, diameter: number, position: Vector3, color: Color3, material: Enum.Material?, solid: boolean?): Part
	local p = part(parent, name, Vector3.new(height, diameter, diameter), CFrame.new(position + Vector3.new(0, height / 2, 0)) * UPRIGHT, color, material, solid)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function glow(parent: Instance, color: Color3, range: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = 1.2
	light.Parent = parent
end

----------------------------------------------------------------
-- 광장
----------------------------------------------------------------

local function bench(parent: Instance, position: Vector3, angle: number)
	local cf = CFrame.new(position) * CFrame.Angles(0, angle, 0)
	part(parent, "Bench", Vector3.new(6, 0.5, 2), cf * CFrame.new(0, 1.8, 0), RGB(150, 100, 60), M.WoodPlanks, true)
	part(parent, "Bench", Vector3.new(6, 1.8, 0.4), cf * CFrame.new(0, 3, 0.9), RGB(150, 100, 60), M.WoodPlanks, true)
	for _, x in ipairs({ -2.4, 2.4 }) do
		part(parent, "Bench", Vector3.new(0.5, 1.6, 1.6), cf * CFrame.new(x, 0.8, 0), RGB(60, 60, 65), M.Metal, true)
	end
end

local function snowman(parent: Instance, position: Vector3, scale: number)
	local toRoad = (Vector3.new(position.X - 40, 0, position.Z) - Vector3.new(position.X, 0, position.Z)).Unit
	local cf = CFrame.lookAt(position, position + toRoad)
	ball(parent, "Snowman", 5 * scale, position + Vector3.new(0, 2.2, 0) * scale, SNOW, M.Snow, true)
	ball(parent, "Snowman", 3.8 * scale, position + Vector3.new(0, 5.6, 0) * scale, SNOW, M.Snow, true)
	ball(parent, "Snowman", 2.8 * scale, position + Vector3.new(0, 8.2, 0) * scale, SNOW, M.Snow, true)
	for _, x in ipairs({ -0.5, 0.5 }) do
		ball(parent, "Eye", 0.35 * scale, (cf * CFrame.new(Vector3.new(x, 8.6, -1.25) * scale)).Position, RGB(25, 25, 25))
	end
	part(parent, "Nose", Vector3.new(0.35, 0.35, 1.4) * scale, cf * CFrame.new(Vector3.new(0, 8.2, -1.9) * scale), RGB(255, 140, 40))
	cylinder(parent, "Scarf", 0.6 * scale, 3 * scale, position + Vector3.new(0, 6.7, 0) * scale, RGB(210, 50, 50), M.Fabric)
	cylinder(parent, "Hat", 0.3 * scale, 3 * scale, position + Vector3.new(0, 9.4, 0) * scale, RGB(35, 35, 40))
	cylinder(parent, "Hat", 1.6 * scale, 2 * scale, position + Vector3.new(0, 9.7, 0) * scale, RGB(35, 35, 40))
	for _, side in ipairs({ -1, 1 }) do
		part(parent, "Arm", Vector3.new(3, 0.25, 0.25) * scale, cf * CFrame.new(Vector3.new(side * 2.9, 6, 0) * scale) * CFrame.Angles(0, 0, side * 0.5), RGB(100, 70, 45), M.Wood)
	end
end

local function present(parent: Instance, position: Vector3, size: number, color: Color3, ribbon: Color3)
	local cf = CFrame.new(position + Vector3.new(0, size / 2, 0)) * CFrame.Angles(0, position.X, 0)
	part(parent, "Present", Vector3.one * size, cf, color, nil, true)
	part(parent, "Ribbon", Vector3.new(size * 0.2, size + 0.1, size + 0.1), cf, ribbon)
	part(parent, "Ribbon", Vector3.new(size + 0.1, size + 0.1, size * 0.2), cf, ribbon)
	ball(parent, "Bow", size * 0.4, position + Vector3.new(0, size * 1.1, 0), ribbon)
end

local function christmasPlaza(parent: Instance)
	cylinder(parent, "Plaza", 0.3, 34, center, SNOW, M.Snow, true)
	cylinder(parent, "TreeTrunk", 5, 3.5, center, RGB(100, 65, 40), M.Wood, true)
	-- 층층이 좁아지는 큰 트리 (높이 약 34)
	for layer = 0, 9 do
		local diameter = 20 - layer * 1.9
		local base = center + Vector3.new(0, 4 + layer * 2.8, 0)
		cylinder(parent, "TreeLeaves", 3, diameter, base, if layer % 2 == 0 then RGB(25, 95, 50) else RGB(35, 110, 60), M.Grass, true)
		cylinder(parent, "TreeSnow", 0.35, diameter * 0.96, base + Vector3.new(0, 2.8, 0), SNOW, M.Snow)
		-- 층마다 반짝이는 전구
		local count = math.max(4, 12 - layer)
		for k = 1, count do
			local angle = (k / count + layer * 0.13) * math.pi * 2
			local offset = Vector3.new(math.cos(angle), 0, math.sin(angle)) * diameter / 2
			local bulb = ball(parent, "Bulb", 0.9, base + offset + Vector3.new(0, 1.2, 0), LIGHT_COLORS[(k + layer) % #LIGHT_COLORS + 1], M.Neon)
			CollectionService:AddTag(bulb, "TwinkleLight")
		end
	end
	-- 꼭대기 별
	local top = CFrame.new(center + Vector3.new(0, 34.5, 0))
	for i = 0, 2 do
		part(parent, "Star", Vector3.new(3, 3, 0.8), top * CFrame.Angles(0, 0, i * math.pi / 6), RGB(255, 220, 80), M.Neon)
	end
	local lamp = ball(parent, "TreeGlow", 1, center + Vector3.new(0, 34.5, 0), RGB(255, 230, 120), M.Neon)
	glow(lamp, RGB(255, 225, 140), 45)
	local lowGlow = part(parent, "TreeGlow", Vector3.one, CFrame.new(center + Vector3.new(-13, 5, 0)), SNOW)
	lowGlow.Transparency = 1
	glow(lowGlow, RGB(255, 215, 160), 35)

	for i, color in ipairs({ RGB(210, 45, 45), RGB(45, 130, 70), RGB(60, 110, 200), RGB(235, 190, 60), RGB(170, 70, 170), RGB(210, 45, 45) }) do
		local angle = i / 6 * math.pi * 2 + 0.3
		present(parent, center + Vector3.new(math.cos(angle) * 12.5, 0.3, math.sin(angle) * 12.5), 1.8 + (i % 3) * 0.6, color, if i % 2 == 0 then RGB(255, 255, 255) else RGB(255, 215, 90))
	end
	snowman(parent, center + Vector3.new(-13, 0.3, 11), 0.9)
	snowman(parent, center + Vector3.new(-13, 0.3, -11), 0.7)
end

local function winterPlaza(parent: Instance)
	cylinder(parent, "Plaza", 0.3, 34, center, SNOW, M.Snow, true)
	-- 꽁꽁 언 연못
	local ice = cylinder(parent, "Ice", 0.15, 22, center + Vector3.new(0, 0.3, 0), RGB(175, 215, 240), M.Ice, true)
	ice.CustomPhysicalProperties = PhysicalProperties.new(0.9, 0.05, 0.1, 100, 1)
	snowman(parent, center + Vector3.new(-13, 0.3, 9), 1)
	snowman(parent, center + Vector3.new(-13, 0.3, -9), 0.8)
	snowman(parent, center + Vector3.new(13, 0.3, 0), 0.7)
end

-- 봄 벚나무 / 가을 단풍나무
local function bigTree(parent: Instance, colors: { Color3 }, petals: { Color3 })
	cylinder(parent, "BigTrunk", 14, 3.6, center, RGB(95, 65, 50), M.Wood, true)
	for i = 0, 6 do
		local angle = i / 6 * math.pi * 2
		local radius = if i == 6 then 0 else 7.5
		local position = center + Vector3.new(math.cos(angle) * radius, if i == 6 then 22 else 16 + (i % 2) * 2, math.sin(angle) * radius)
		ball(parent, "BigLeaves", if i == 6 then 14 else 12, position, colors[i % #colors + 1], M.Grass)
	end
	local random = Random.new(7)
	for _ = 1, 50 do
		local angle, radius = random:NextNumber(0, math.pi * 2), random:NextNumber(3, 16)
		part(
			parent,
			"Petal",
			Vector3.new(0.9, 0.06, 0.7),
			CFrame.new(center + Vector3.new(math.cos(angle) * radius, 0.34, math.sin(angle) * radius)) * CFrame.Angles(0, angle * 3, 0),
			petals[random:NextInteger(1, #petals)]
		)
	end
	bench(parent, center + Vector3.new(0, 0.3, 11), math.pi)
	bench(parent, center + Vector3.new(0, 0.3, -11), 0)
end

local function flower(parent: Instance, position: Vector3, color: Color3, height: number)
	part(parent, "Stem", Vector3.new(0.15, height, 0.15), CFrame.new(position + Vector3.new(0, height / 2, 0)), RGB(70, 150, 70))
	ball(parent, "Flower", 0.8, position + Vector3.new(0, height + 0.2, 0), color)
end

local function springPlaza(parent: Instance)
	cylinder(parent, "Plaza", 0.3, 34, center, RGB(145, 205, 110), M.Grass, true)
	bigTree(parent, { RGB(255, 180, 210), RGB(255, 200, 225), RGB(250, 165, 200) }, { RGB(255, 190, 215), RGB(255, 225, 235) })
	local colors = { RGB(255, 90, 100), RGB(255, 215, 70), RGB(255, 255, 255), RGB(190, 120, 240) }
	for i = 1, 24 do
		local angle = i / 24 * math.pi * 2
		flower(parent, center + Vector3.new(math.cos(angle) * 15.5, 0.3, math.sin(angle) * 15.5), colors[i % #colors + 1], 1 + (i % 3) * 0.2)
	end
end

local function summerPlaza(parent: Instance)
	cylinder(parent, "Sand", 0.3, 34, center, RGB(240, 220, 165), M.Sand, true)
	cylinder(parent, "Water", 0.12, 15, center + Vector3.new(6, 0.3, 0), RGB(80, 190, 230), M.Glass)
	-- 야자수
	for _, offset in ipairs({ Vector3.new(-3, 0, 12), Vector3.new(-3, 0, -12) }) do
		local position = center + offset
		cylinder(parent, "PalmTrunk", 15, 1.6, position, RGB(150, 110, 70), M.Wood, true)
		local top = CFrame.new(position + Vector3.new(0, 15, 0))
		for k = 0, 6 do
			part(parent, "PalmLeaf", Vector3.new(2, 0.25, 8), top * CFrame.Angles(0, k / 7 * math.pi * 2, 0) * CFrame.Angles(-0.35, 0, 0) * CFrame.new(0, 0, -3.8), RGB(60, 160, 70), M.Grass)
		end
		for k = 0, 2 do
			ball(parent, "Coconut", 1, position + Vector3.new(math.cos(k * 2.1), 14.2, math.sin(k * 2.1)), RGB(100, 65, 40), M.Wood)
		end
	end
	-- 파라솔 + 선베드
	for i, z in ipairs({ -5, 5 }) do
		local position = center + Vector3.new(-8, 0.3, z)
		cylinder(parent, "ParasolPole", 7.5, 0.4, position, RGB(240, 240, 240), M.Metal, true)
		local color = if i == 1 then RGB(240, 80, 80) else RGB(70, 140, 235)
		cylinder(parent, "Parasol", 0.5, 8, position + Vector3.new(0, 7, 0), color, M.Fabric)
		cylinder(parent, "Parasol", 0.5, 5, position + Vector3.new(0, 7.5, 0), RGB(255, 255, 255), M.Fabric)
		cylinder(parent, "Parasol", 0.5, 2.4, position + Vector3.new(0, 8, 0), color, M.Fabric)
		part(parent, "Sunbed", Vector3.new(6, 0.5, 2.6), CFrame.new(position + Vector3.new(1, 1, 2.2)), RGB(255, 255, 255), M.Fabric, true)
		part(parent, "Sunbed", Vector3.new(2.6, 0.5, 2.6), CFrame.new(position + Vector3.new(-2.9, 1.8, 2.2)) * CFrame.Angles(0, 0, -0.7), color, M.Fabric, true)
	end
	ball(parent, "BeachBall", 2.6, center + Vector3.new(-3, 1.6, 0), RGB(255, 150, 60), nil, true)
end

local function autumnPlaza(parent: Instance)
	cylinder(parent, "Plaza", 0.3, 34, center, RGB(175, 145, 80), M.Grass, true)
	bigTree(parent, { RGB(205, 65, 40), RGB(230, 120, 40), RGB(235, 175, 50) }, { RGB(210, 75, 40), RGB(235, 140, 45), RGB(235, 190, 65) })
	-- 호박 + 짚단
	for i = 0, 5 do
		local angle = i / 6 * math.pi * 2 + 0.5
		local position = center + Vector3.new(math.cos(angle) * 14, 0.3, math.sin(angle) * 14)
		if i % 3 == 0 then
			local hay = part(parent, "Hay", Vector3.new(4, 2.4, 2.4), CFrame.new(position + Vector3.new(0, 1.2, 0)) * CFrame.Angles(0, angle, 0), RGB(225, 190, 95), M.Grass, true)
			hay.CastShadow = true
		else
			ball(parent, "Pumpkin", 2.4, position + Vector3.new(0, 1, 0), RGB(235, 125, 35), nil, true)
			part(parent, "PumpkinStem", Vector3.new(0.4, 0.8, 0.4), CFrame.new(position + Vector3.new(0, 2.4, 0)), RGB(90, 120, 50))
		end
	end
end

local PLAZAS = {
	spring = springPlaza,
	summer = summerPlaza,
	autumn = autumnPlaza,
	winter = winterPlaza,
	christmas = christmasPlaza,
}

----------------------------------------------------------------
-- 마을 전체
----------------------------------------------------------------

local function dressTree(decor: Instance, leaves: BasePart, id: string, season: Seasons.Season, random: Random)
	leaves.Color = season.leaves[random:NextInteger(1, #season.leaves)]
	local scale = leaves.Size.Y / 8
	local top = leaves.Position
	local ground = Vector3.new(top.X, 0, top.Z)
	local function around(minRadius: number, maxRadius: number): Vector3
		local angle, radius = random:NextNumber(0, math.pi * 2), random:NextNumber(minRadius, maxRadius)
		return ground + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
	end

	if season.snow then
		-- 나무 위에 쌓인 눈 + 밑동 눈 더미
		ball(decor, "SnowCap", 7 * scale, top + Vector3.new(0, 0.9 * scale, 0), SNOW, M.Snow)
		ball(decor, "SnowPile", 3.5, ground + Vector3.new(0, -0.9, 0) + (around(1, 2.5) - ground), SNOW, M.Snow)
		-- 비밀 장소 나무에는 전구를 안 달음 (눈에 띄면 안 됨)
		local nearSecret = (ground - Vector3.new(MapLayout.SECRET.x, 0, MapLayout.SECRET.z)).Magnitude < 20
		if id == "christmas" and random:NextNumber() < 0.5 and not nearSecret then
			for k = 1, 6 do
				local angle = k / 6 * math.pi * 2
				local offset = Vector3.new(math.cos(angle) * 3.7, -1.6 + (k % 2) * 0.9, math.sin(angle) * 3.7) * scale
				local bulb = ball(decor, "Bulb", 0.7, top + offset, LIGHT_COLORS[k % #LIGHT_COLORS + 1], M.Neon)
				bulb.CastShadow = false
				CollectionService:AddTag(bulb, "TwinkleLight")
			end
		end
	elseif id == "spring" then
		local colors = { RGB(255, 235, 90), RGB(255, 255, 255), RGB(255, 130, 170) }
		for _ = 1, 3 do
			flower(decor, around(2, 4), colors[random:NextInteger(1, #colors)], 0.8)
		end
	elseif id == "summer" then
		if random:NextNumber() < 0.5 then
			flower(decor, around(2, 4), RGB(255, 200, 40), 2.4) -- 해바라기
		end
	elseif id == "autumn" and season.falling then
		for _ = 1, 5 do
			local leaf = part(
				decor,
				"FallenLeaf",
				Vector3.new(1, 0.06, 0.8),
				CFrame.new(around(1.5, 5) + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, random:NextNumber(0, math.pi), 0),
				season.falling[random:NextInteger(1, #season.falling)]
			)
			leaf.CastShadow = false
		end
	end
end

local function apply()
	local id = Seasons.currentId()
	local season = Seasons.current()

	local old = Workspace:FindFirstChild("SeasonDecor")
	if old then
		old:Destroy()
	end
	local decor = Instance.new("Folder")
	decor.Name = "SeasonDecor"

	-- 땅
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate.Color = season.ground
		baseplate.Material = season.groundMaterial
	end
	local plots = Workspace:FindFirstChild("Plots")
	if plots then
		for _, plot in ipairs(plots:GetChildren()) do
			local floor = plot:FindFirstChild("Floor")
			if floor and floor:IsA("BasePart") then
				floor.Color = season.yard
				floor.Material = season.groundMaterial
			end
		end
	end

	-- 나무 (매번 같은 모양이 되도록 고정 시드)
	local random = Random.new(1225)
	local town = Workspace:FindFirstChild("Town")
	if town then
		for _, child in ipairs(town:GetChildren()) do
			if child.Name == "Leaves" and child:IsA("BasePart") then
				dressTree(decor, child, id, season, random)
			end
		end
	end

	-- 판매소 지붕 눈
	local sellShop = Workspace:FindFirstChild("SellShop")
	local sellRoof = sellShop and sellShop:FindFirstChild("Roof")
	if season.snow and sellRoof and sellRoof:IsA("BasePart") then
		part(decor, "RoofSnow", Vector3.new(sellRoof.Size.X, 0.4, sellRoof.Size.Z), sellRoof.CFrame * CFrame.new(0, sellRoof.Size.Y / 2 + 0.2, 0), SNOW, M.Snow)
	end

	PLAZAS[id](decor)
	decor.Parent = Workspace

	-- 화면 색감
	local look = Lighting:FindFirstChild("SeasonLook")
	if not look then
		look = Instance.new("ColorCorrectionEffect")
		look.Name = "SeasonLook"
		look.Parent = Lighting
	end
	local effect = look :: ColorCorrectionEffect
	effect.TintColor = season.tint
	effect.Saturation = season.saturation
	effect.Brightness = season.brightness
end

function SeasonService.init()
	local lastPicked = Seasons.pick()
	Workspace:SetAttribute("Season", lastPicked)
	apply()
	Workspace:GetAttributeChangedSignal("Season"):Connect(apply)

	-- 서버가 켜져 있는 동안 달이 바뀌면 계절도 바뀜
	task.spawn(function()
		while true do
			task.wait(60)
			local picked = Seasons.pick()
			if picked ~= lastPicked then
				lastPicked = picked
				Workspace:SetAttribute("Season", picked)
			end
		end
	end)
end

return SeasonService
