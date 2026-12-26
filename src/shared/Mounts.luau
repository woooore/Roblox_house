--[[
	🦁 탈것 목록. 트리 광장의 탈것 가게 또는 탈것 창에서 코인으로 사서 타고 다님 (한 번 사면 계속 내 것).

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

-- 타는 사람이 몸통 가운데보다 얼마나 뒤에 앉는지 (목·갈기에 안 파묻히게)
Mounts.SEAT_BACK = 0.6

-- 탈것 모델 만들기. 기준점(Pivot) = 바닥 가운데 (발바닥), 부품은 전부 Body 에 붙어 있음 (Anchored 아님)
-- 다리·꼬리·날개는 "Motion" Attribute 가 있는 Weld 로 붙어 있어서 클라이언트(MountAnimator)가 움직임
function Mounts.build(def: MountDef): Model
	local o = def.style
	local model = Instance.new("Model")
	model.Name = "Mount"

	local legH, bodyH, bodyW, bodyL = o.legH, o.bodyH, o.bodyW, o.bodyL
	local bodyY = legH + bodyH / 2
	local top = legH + bodyH
	local light = (o.body :: Color3):Lerp(Color3.new(1, 1, 1), 0.45) -- 배·주둥이
	local dark = (o.body :: Color3):Lerp(Color3.new(0, 0, 0), 0.35) -- 발

	local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
		local p = Instance.new("Part")
		p.Name = name
		if shape then
			p.Shape = shape
		end
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material or M.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Anchored = false
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.Parent = model
		return p
	end

	local body = part("Body", Vector3.new(bodyW, bodyH, bodyL), CFrame.new(0, bodyY, 0), o.body)
	model.PrimaryPart = body
	-- PrimaryPart 가 있으면 Model.WorldPivot 은 무시되고 PrimaryPart 의 PivotOffset 이 쓰임
	body.PivotOffset = CFrame.new(0, -bodyY, 0)

	-- 고정해서 붙이기 (base 를 안 주면 몸통에)
	local function add(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?, base: BasePart?): Part
		local p = part(name, size, cf, color, material, shape)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = base or body
		weld.Part1 = p
		weld.Parent = p
		return p
	end
	-- 움직이게 붙이기: hinge 위치를 중심으로 회전
	local function joint(name: string, size: Vector3, cf: CFrame, color: Color3, hinge: Vector3, motion: string): Part
		local p = part(name, size, cf, color)
		local pivot = CFrame.new(hinge)
		local weld = Instance.new("Weld")
		weld.Part0 = body
		weld.Part1 = p
		weld.C0 = body.CFrame:ToObjectSpace(pivot)
		weld.C1 = p.CFrame:ToObjectSpace(pivot)
		weld:SetAttribute("Motion", motion)
		weld:SetAttribute("BaseC0", weld.C0) -- 움직이기 전 원래 자세
		model:SetAttribute("JointCount", (model:GetAttribute("JointCount") or 0) + 1)
		weld.Parent = p
		return p
	end

	-- 배 + 안장
	add("Belly", Vector3.new(bodyW * 0.8, 0.2, bodyL * 0.8), CFrame.new(0, legH - 0.05, 0), light)
	add("Saddle", Vector3.new(bodyW + 0.15, 0.6, 1.8), CFrame.new(0, top - 0.2, Mounts.SEAT_BACK), RGB(150, 40, 45), M.Fabric)

	-- 다리 4개 + 발 (대각선끼리 같이 움직임)
	for _, x in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1, 1 }) do
			local lx, lz = x * (bodyW / 2 - 0.35), z * (bodyL / 2 - 0.6)
			local leg = joint("Leg", Vector3.new(0.7, legH + 0.3, 0.8), CFrame.new(lx, (legH + 0.3) / 2, lz), o.body, Vector3.new(lx, legH + 0.2, lz), if x == z then "legA" else "legB")
			add("Paw", Vector3.new(0.8, 0.4, 1.1), CFrame.new(lx, 0.2, lz - 0.15), dark, nil, nil, leg)
		end
	end

	-- 목 + 머리
	local headSize = if o.bigHead then Vector3.new(2, 1.8, 2.2) else Vector3.new(1.5, 1.4, 1.4)
	local headY = top + (if o.neck then 1.5 else 0.5)
	local headZ = -bodyL / 2 - headSize.Z / 2 + 0.4
	if o.neck then
		add("Neck", Vector3.new(0.95, 2.4, 1.1), CFrame.new(0, top + 0.4, -bodyL / 2 + 0.3) * CFrame.Angles(math.rad(-25), 0, 0), o.body)
	end
	local head = add("Head", headSize, CFrame.new(0, headY, headZ), o.body)
	local frontZ = headZ - headSize.Z / 2
	-- 주둥이 + 코
	local muzzle = Vector3.new(headSize.X * 0.65, headSize.Y * 0.45, if o.bigHead then 1.2 else 0.7)
	local muzzleY = headY - headSize.Y * 0.22
	add("Muzzle", muzzle, CFrame.new(0, muzzleY, frontZ - muzzle.Z / 2 + 0.05), light)
	add("Nose", Vector3.new(muzzle.X * 0.45, 0.22, 0.15), CFrame.new(0, muzzleY + muzzle.Y / 2 - 0.1, frontZ - muzzle.Z), RGB(40, 30, 30))
	for _, x in ipairs({ -1, 1 }) do
		-- 눈 (흰자 + 눈동자)
		local ex, ey = x * headSize.X * 0.3, headY + headSize.Y * 0.18
		add("Eye", Vector3.new(0.36, 0.4, 0.08), CFrame.new(ex, ey, frontZ - 0.02), Color3.new(1, 1, 1))
		add("Pupil", Vector3.new(0.18, 0.26, 0.08), CFrame.new(ex, ey, frontZ - 0.06), RGB(20, 20, 25))
		-- 귀 (공룡은 없음)
		if not o.bigHead then
			local earHeight = if o.neck then 0.7 else 0.5
			add("Ear", Vector3.new(0.4, earHeight, 0.25), CFrame.new(x * headSize.X * 0.36, headY + headSize.Y / 2 + earHeight / 2 - 0.05, headZ + 0.2), o.body)
		end
	end

	if o.maneBall then
		-- 갈기: 얼굴 뒤를 두르는 두 겹 원판 (얼굴을 안 가림)
		local turn = CFrame.Angles(0, math.rad(90), 0)
		add("Mane", Vector3.new(0.7, 2.7, 2.7), CFrame.new(0, headY, headZ + 0.35) * turn, o.maneBall, M.Fabric, Enum.PartType.Cylinder)
		add("Mane", Vector3.new(0.7, 2.2, 2.2), CFrame.new(0, headY - 0.1, headZ + 0.95) * turn, (o.maneBall :: Color3):Lerp(Color3.new(0, 0, 0), 0.25), M.Fabric, Enum.PartType.Cylinder)
	end
	if o.mane then
		-- 목덜미 갈기 (목을 따라 비스듬히)
		add("Mane", Vector3.new(0.35, 2.4, 0.5), CFrame.new(0, top + 0.65, -bodyL / 2 + 0.95) * CFrame.Angles(math.rad(-25), 0, 0), o.mane, M.Fabric)
		add("Mane", Vector3.new(0.5, 0.4, 0.9), CFrame.new(0, headY + headSize.Y / 2 + 0.1, headZ + 0.1), o.mane, M.Fabric)
	end
	if o.stripes then
		for i = -2, 2 do
			add("Stripe", Vector3.new(bodyW + 0.06, bodyH * 0.65, 0.25), CFrame.new(0, bodyY + bodyH * 0.19, i * bodyL / 5.5), o.stripes)
		end
		add("Stripe", Vector3.new(headSize.X * 0.5, 0.12, 0.8), CFrame.new(0, headY + headSize.Y / 2 + 0.03, headZ - 0.1), o.stripes)
	end
	if o.horn then
		add("Horn", Vector3.new(1.4, 0.3, 0.3), CFrame.new(0, headY + headSize.Y / 2 + 0.6, frontZ + 0.3) * CFrame.Angles(math.rad(-20), 0, 0) * CFrame.Angles(0, 0, math.rad(90)), o.horn, M.Neon, Enum.PartType.Cylinder)
	end
	if o.spikes then
		-- 등 가시 (앉는 자리는 비움)
		for i = 0, 5 do
			local z = -bodyL / 2 + 0.4 + i * (bodyL - 0.8) / 5
			if math.abs(z - Mounts.SEAT_BACK) > 1.2 then
				add("Spike", Vector3.new(0.3, 0.8, 0.5), CFrame.new(0, top + 0.3, z) * CFrame.Angles(math.rad(20), 0, 0), o.spikes)
			end
		end
	end
	if o.wings then
		for _, x in ipairs({ -1, 1 }) do
			local shoulder = Vector3.new(x * bodyW / 2, top - 0.3, -0.6)
			joint("Wing", Vector3.new(4, 0.2, 2.2), CFrame.new(shoulder) * CFrame.Angles(0, 0, math.rad(x * 25)) * CFrame.new(x * 2, 0, 0), o.wings, shoulder, if x < 0 then "wingL" else "wingR")
		end
	end
	if o.tail then
		local tailLength = if o.longTail then 3.4 else 2.2
		local root = Vector3.new(0, top - 0.5, bodyL / 2 - 0.1)
		local tail = joint("Tail", Vector3.new(0.4, 0.4, tailLength), CFrame.new(root) * CFrame.Angles(math.rad(30), 0, 0) * CFrame.new(0, 0, tailLength / 2), o.tail, root, "tail")
		if o.maneBall then
			add("TailTip", Vector3.new(0.7, 0.7, 0.8), tail.CFrame * CFrame.new(0, 0, tailLength / 2), o.maneBall, M.Fabric, nil, tail)
		end
	end
	if o.sparkle then
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = RGB(255, 180, 240)
		sparkles.Parent = body
	end
	if o.fire then
		local fire = Instance.new("Fire")
		fire.Size = 2
		fire.Heat = 2
		fire.Parent = head
	end

	return model
end

return Mounts
