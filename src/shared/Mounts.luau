--[[
	🦁 탈것 목록. 마트 탈것 코너 또는 탈것 창에서 코인으로 사서 타고 다님 (한 번 사면 계속 내 것).

	- price: 가격 (코인)
	- bonusPercent: 가격별 보너스 % (+5%, +10%, +15%, +20%, +25%, +30%)
	  · 이동속도가 기존 속도보다 해당 % 만큼 빨라짐 (레벨 속도·가구 무게·물약과 곱해짐)
	  · 탈것을 타고 남의 집에 들어가 있거나 가구를 훔칠 때 코인·경험치도 해당 % 만큼 더 빨리 쌓임
	- speed: 이동속도 / 보상 배수 (1 + bonusPercent / 100)
	- 모양은 네발 동물 틀(quad)에 색·크기·장식을 넣어서 만듦. 앞쪽은 -Z, 바닥 가운데가 기준점
	- seatY: 등 높이 (타는 사람이 앉는 높이)
]]

local Config = require(script.Parent.Config)
local Monetization = require(script.Parent.Monetization)
local Util = require(script.Parent.Util)

export type MountDef = {
	id: string,
	name: string,
	emoji: string,
	price: number,
	bonusPercent: number,
	speed: number,
	pass: string?, -- 있으면 코인이 아니라 이 게임패스를 사야 탈 수 있음
	style: { [string]: any },
}

local RGB = Color3.fromRGB
local M = Enum.Material

local Mounts = {}

Mounts.LIST = {
	{
		id = "pony",
		name = "조랑말",
		emoji = "🐴",
		price = 50000,
		bonusPercent = 5,
		speed = 1.05,
		style = { body = RGB(150, 95, 55), mane = RGB(60, 40, 25), legH = 2.2, bodyH = 1.8, bodyW = 1.8, bodyL = 4.2, neck = true, tail = RGB(60, 40, 25) },
	},
	{
		id = "lion",
		name = "사자",
		emoji = "🦁",
		price = 150000,
		bonusPercent = 10,
		speed = 1.10,
		style = { body = RGB(220, 170, 80), maneBall = RGB(150, 85, 35), legH = 1.8, bodyH = 2, bodyW = 2.2, bodyL = 4.6, tail = RGB(150, 85, 35) },
	},
	{
		id = "tiger",
		name = "호랑이",
		emoji = "🐯",
		price = 250000,
		bonusPercent = 15,
		speed = 1.15,
		style = { body = RGB(240, 140, 40), stripes = RGB(30, 25, 20), legH = 1.8, bodyH = 2, bodyW = 2.2, bodyL = 4.8, tail = RGB(240, 140, 40) },
	},
	{
		id = "unicorn",
		name = "유니콘",
		emoji = "🦄",
		price = 500000,
		bonusPercent = 20,
		speed = 1.20,
		style = { body = RGB(250, 250, 255), mane = RGB(255, 120, 200), horn = RGB(255, 215, 80), legH = 2.4, bodyH = 1.8, bodyW = 1.8, bodyL = 4.4, neck = true, tail = RGB(160, 120, 255), sparkle = true },
	},
	{
		id = "dino",
		name = "공룡",
		emoji = "🦖",
		price = 1000000,
		bonusPercent = 25,
		speed = 1.25,
		style = { body = RGB(80, 160, 70), spikes = RGB(240, 200, 60), legH = 2.4, bodyH = 2.6, bodyW = 2.6, bodyL = 5.4, bigHead = true, tail = RGB(80, 160, 70), longTail = true },
	},
	{
		id = "dragon",
		name = "드래곤",
		emoji = "🐉",
		price = 2000000,
		bonusPercent = 30,
		speed = 1.30,
		style = { body = RGB(200, 40, 40), spikes = RGB(255, 200, 60), wings = RGB(120, 20, 30), horn = RGB(255, 200, 60), legH = 2.4, bodyH = 2.4, bodyW = 2.4, bodyL = 5.6, neck = true, tail = RGB(200, 40, 40), longTail = true, fire = true },
	},
	{
		id = "phoenix",
		name = "불사조",
		emoji = "🔥",
		price = 0,
		bonusPercent = 40,
		speed = 1.40,
		pass = "PhoenixMount",
		style = { body = RGB(255, 150, 30), mane = RGB(255, 60, 30), horn = RGB(255, 240, 120), wings = RGB(255, 210, 60), legH = 2.2, bodyH = 2, bodyW = 2, bodyL = 4.6, neck = true, tail = RGB(255, 70, 30), longTail = true, sparkle = true, fire = true },
	},
} :: { MountDef }

Mounts.byId = {} :: { [string]: MountDef }
for _, def in ipairs(Mounts.LIST) do
	Mounts.byId[def.id] = def
end

function Mounts.get(id: string?): MountDef?
	if not id then
		return nil
	end
	return Mounts.byId[id]
end

-- 지금 타고 있는 탈것의 속도·코인·경험치 배수 (안 탔으면 1)
function Mounts.bonusMultiplier(player: Player): number
	local id = player:GetAttribute("Mount")
	local def = if type(id) == "string" then Mounts.get(id) else nil
	return if def then def.speed else 1
end

-- 지금 타고 있는 탈것의 보너스 % (안 탔으면 0)
function Mounts.bonusPercentOf(player: Player): number
	local id = player:GetAttribute("Mount")
	local def = if type(id) == "string" then Mounts.get(id) else nil
	return if def then def.bonusPercent else 0
end

-- 진열대·탈것 창에 보여줄 가격
function Mounts.priceText(def: MountDef): string
	if def.pass then
		for _, pass in ipairs(Monetization.PASSES) do
			if pass.key == def.pass then
				return string.format("R$ %d", pass.robux)
			end
		end
	end
	return string.format("%s %s", Util.formatNumber(def.price), Config.CURRENCY_NAME)
end

function Mounts.seatY(def: MountDef): number
	return def.style.legH + def.style.bodyH
end

-- 탈것 모델 만들기. 기준점(WorldPivot) = 바닥 가운데, 부품은 전부 Body 에 용접됨 (Anchored 아님)
function Mounts.build(def: MountDef): Model
	local o = def.style
	local model = Instance.new("Model")
	model.Name = "Mount"

	local legH, bodyH, bodyW, bodyL = o.legH, o.bodyH, o.bodyW, o.bodyL
	local bodyY = legH + bodyH / 2

	local body: BasePart
	local function add(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): BasePart
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = cf
		part.Color = color
		part.Material = material or M.SmoothPlastic
		if shape then
			part.Shape = shape
		end
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Anchored = false
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Massless = true
		part.Parent = model
		if body then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = body
			weld.Part1 = part
			weld.Parent = part
		end
		return part
	end

	body = add("Body", Vector3.new(bodyW, bodyH, bodyL), CFrame.new(0, bodyY, 0), o.body, M.Fabric)
	model.PrimaryPart = body

	-- 다리 4개
	for _, x in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1, 1 }) do
			add("Leg", Vector3.new(0.7, legH + 0.3, 0.7), CFrame.new(x * (bodyW / 2 - 0.4), (legH + 0.3) / 2, z * (bodyL / 2 - 0.6)), o.body, M.Fabric)
		end
	end

	-- 목 + 머리
	local headSize = if o.bigHead then Vector3.new(2, 1.8, 2.6) else Vector3.new(1.4, 1.4, 1.8)
	local headY = legH + bodyH + (if o.neck then 1.4 else 0.3)
	local headZ = -bodyL / 2 - headSize.Z / 2 + 0.6
	if o.neck then
		add("Neck", Vector3.new(0.9, 2.2, 0.9), CFrame.new(0, legH + bodyH + 0.3, -bodyL / 2 + 0.4) * CFrame.Angles(math.rad(-25), 0, 0), o.body, M.Fabric)
	end
	local head = add("Head", headSize, CFrame.new(0, headY, headZ), o.body, M.Fabric)
	-- 눈
	for _, x in ipairs({ -1, 1 }) do
		add("Eye", Vector3.new(0.25, 0.25, 0.25), head.CFrame * CFrame.new(x * headSize.X * 0.3, headSize.Y * 0.15, -headSize.Z / 2), Color3.new(0, 0, 0), M.SmoothPlastic, Enum.PartType.Ball)
	end
	-- 코
	add("Nose", Vector3.new(0.4, 0.3, 0.2), head.CFrame * CFrame.new(0, -headSize.Y * 0.2, -headSize.Z / 2 - 0.05), Color3.fromRGB(40, 30, 30))

	if o.maneBall then
		add("Mane", Vector3.new(2.6, 2.6, 2.6), CFrame.new(0, headY, headZ + 0.6), o.maneBall, M.Grass, Enum.PartType.Ball)
	end
	if o.mane then
		add("Mane", Vector3.new(0.4, 0.8, bodyL * 0.5), CFrame.new(0, legH + bodyH + 0.3, -bodyL / 4), o.mane, M.Fabric)
	end
	if o.stripes then
		for i = -1, 1 do
			add("Stripe", Vector3.new(bodyW + 0.05, bodyH * 0.7, 0.35), CFrame.new(0, bodyY + 0.2, i * bodyL / 4), o.stripes, M.Fabric)
		end
	end
	if o.horn then
		add("Horn", Vector3.new(1.4, 0.3, 0.3), CFrame.new(0, headY + headSize.Y / 2 + 0.6, headZ - 0.2) * CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(0, 0, 0), o.horn, M.Neon, Enum.PartType.Cylinder)
	end
	if o.spikes then
		for i = 0, 3 do
			add("Spike", Vector3.new(0.3, 0.8, 0.6), CFrame.new(0, legH + bodyH + 0.4, -bodyL / 2 + 1.4 + i * (bodyL - 1.8) / 3) * CFrame.Angles(math.rad(20), 0, 0), o.spikes, M.SmoothPlastic)
		end
	end
	if o.wings then
		for _, x in ipairs({ -1, 1 }) do
			add("Wing", Vector3.new(4, 0.2, 2.6), CFrame.new(x * (bodyW / 2 + 1.8), bodyY + 0.8, 0) * CFrame.Angles(0, 0, math.rad(x * 20)), o.wings, M.Fabric)
		end
	end
	if o.tail then
		local tailLength = if o.longTail then 3.4 else 2
		add("Tail", Vector3.new(0.4, 0.4, tailLength), CFrame.new(0, bodyY + 0.3, bodyL / 2 + tailLength / 2 - 0.2) * CFrame.Angles(math.rad(20), 0, 0), o.tail, M.Fabric)
	end
	if o.sparkle then
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = Color3.fromRGB(255, 180, 240)
		sparkles.Parent = body
	end
	if o.fire then
		local fire = Instance.new("Fire")
		fire.Size = 2
		fire.Heat = 2
		fire.Parent = head
	end

	model.WorldPivot = CFrame.new()
	return model
end

return Mounts
