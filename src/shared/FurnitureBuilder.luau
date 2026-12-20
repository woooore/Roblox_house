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

function FurnitureBuilder.build(def: FurnitureCatalog.ItemDef): Model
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

	for i, partDef in ipairs(def.parts) do
		local part = Instance.new("Part")
		part.Name = "Part" .. i
		part.Anchored = true
		part.Size = partDef.size
		part.Color = partDef.color
		part.Material = partDef.material or Enum.Material.SmoothPlastic
		if partDef.shape then
			part.Shape = partDef.shape
		end
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.CFrame = CFrame.new(partDef.offset)
		part.Parent = model

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = part
		weld.Parent = part
	end

	model:SetAttribute("ItemId", def.id)
	return model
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
