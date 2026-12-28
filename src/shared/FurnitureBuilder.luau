--[[
	FurnitureBuilder: 카탈로그 정의(FurnitureCatalog)로 가구 Model을 만듦.

	구조:
	  Model (PrimaryPart = Root)
	  ├─ Root      투명 히트박스. 충돌 없음. 위치/회전 기준
	  └─ Part...   보이는 부분. 전부 Root에 WeldConstraint로 붙어 있음
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)

local FurnitureBuilder = {}

-- 🌟 골든 / 🌈 레인보우: 색을 덮고 반짝이를 붙임
local function applyVariant(model: Model, def: FurnitureCatalog.ItemDef)
	local gold = def.variant == "gold"
	for i in ipairs(def.parts) do
		local part = model:FindFirstChild("Part" .. i) :: BasePart?
		if part then
			if gold then
				part.Color = part.Color:Lerp(Color3.fromRGB(255, 195, 45), 0.8)
				part.Material = Enum.Material.SmoothPlastic
				part.Reflectance = 0.25
			else
				part.Color = Color3.fromHSV((i / math.max(#def.parts, 6)) % 1, 0.65, 1)
				part.Material = Enum.Material.Neon
			end
		end
	end
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Rate = if gold then 4 else 8
	sparkle.Lifetime = NumberRange.new(0.8, 1.4)
	sparkle.Speed = NumberRange.new(1, 2)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Size = NumberSequence.new(0.35, 0)
	sparkle.LightEmission = 1
	sparkle.Color = ColorSequence.new(if gold then Color3.fromRGB(255, 225, 120) else Color3.fromRGB(255, 170, 250))
	sparkle.Parent = model.PrimaryPart
	model:SetAttribute("Variant", def.variant)
end

-- options.noLight = true 면 불빛(PointLight)을 안 붙임 (마트 벨트처럼 많이 띄울 때)
function FurnitureBuilder.build(def: FurnitureCatalog.ItemDef, tintId: string?, options: { noLight: boolean? }?): Model
	local model = Instance.new("Model")
	model.Name = def.name

	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = def.size
	root.Transparency = 1
	root.CanCollide = false
	root.CanTouch = false
	root.Anchored = true
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root

	local lightAdded = false
	for i, partDef in ipairs(def.parts) do
		local part = Instance.new("Part")
		part.Name = "Part" .. i
		part.Anchored = true
		part.Size = partDef.size
		part.Color = partDef.color
		part.Material = partDef.material or Enum.Material.SmoothPlastic
		part.Transparency = partDef.transparency or 0
		if partDef.shape then
			part.Shape = partDef.shape
		end
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		local cf = CFrame.new(partDef.offset)
		if partDef.rot then
			cf *= CFrame.Angles(math.rad(partDef.rot.X), math.rad(partDef.rot.Y), math.rad(partDef.rot.Z))
		end
		part.CFrame = cf
		part.Parent = model

		-- 불빛: 가구 하나에 PointLight 하나 (첫 번째 빛나는 부분에)
		if partDef.light and not lightAdded and not (options and options.noLight) then
			local light = Instance.new("PointLight")
			light.Name = "FurnitureLight"
			light.Range = def.lightRange or 16
			light.Brightness = 1.4
			light.Shadows = true
			light.Color = partDef.color
			light.Parent = part
			lightAdded = true
		end

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = part
		weld.Parent = part
	end

	model:SetAttribute("ItemId", def.id)
	FurnitureBuilder.applyTint(model, def, tintId)
	if def.variant then
		applyVariant(model, def)
	end
	return model
end

-- 🎨 색 입히기 (tint = true 인 부분만). tintId 가 없거나 "" 면 원래 색
function FurnitureBuilder.applyTint(model: Model, def: FurnitureCatalog.ItemDef, tintId: string?)
	local tint = FurnitureCatalog.getTint(tintId)
	for i, partDef in ipairs(def.parts) do
		if partDef.tint then
			local part = model:FindFirstChild("Part" .. i) :: BasePart?
			if part then
				part.Color = if tint then tint.color else partDef.color
				part.Material = if tint and tint.material then tint.material else (partDef.material or Enum.Material.SmoothPlastic)
				local light = part:FindFirstChild("FurnitureLight") :: PointLight?
				if light then
					light.Color = part.Color
				end
			end
		end
	end
	model:SetAttribute("Tint", if tint then tint.id else nil)
end

-- 바닥(y=0) 위에 놓일 때 Root의 높이
function FurnitureBuilder.groundOffset(def: FurnitureCatalog.ItemDef): number
	return def.size.Y / 2 + 0.05
end

-- 놓기 상태: 고정 + 충돌 켬
function FurnitureBuilder.setPlaced(model: Model)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.Massless = false
			part.CanCollide = part.Name ~= "Root"
		end
	end
end

-- 들기 상태: 고정 해제 + 충돌/무게 끔 (캐릭터에 용접됨)
function FurnitureBuilder.setCarried(model: Model)
	for _, part in ipairs(model:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.Massless = true
			part.CanCollide = false
		end
	end
end

return FurnitureBuilder
