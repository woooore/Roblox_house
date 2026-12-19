--[[
	가구 목록. 마트 진열/가격/무게/모양이 전부 여기서 정해짐.

	- price: 가격 (코인)
	- weight: 무게. 들고 다닐 때 (무게 - 힘) × 5% 만큼 느려짐 (최소 25% 속도)
	- shop: 파는 마트 ("furniture" = 🛋 가구 마트, "luxury" = 💎 가전·명품관)
	- hideSpot: 숨을 수 있는 곳 설명 (M3 숨기 기능에서 사용, nil이면 못 숨음)
	- size: 전체 크기 (히트박스)
	- parts: 모양. offset은 가구 중심 기준. 가구의 앞쪽은 -Z
]]

export type PartDef = {
	size: Vector3,
	offset: Vector3,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
}

export type ItemDef = {
	id: string,
	name: string,
	price: number,
	weight: number,
	shop: string,
	hideSpot: string?,
	size: Vector3,
	parts: { PartDef },
}

local V = Vector3.new
local RGB = Color3.fromRGB
local M = Enum.Material

local WOOD = RGB(160, 110, 70)
local DARK_WOOD = RGB(100, 65, 40)
local WHITE = RGB(240, 240, 240)

local items: { ItemDef } = {
	{
		id = "chair",
		shop = "furniture",
		name = "의자",
		price = 800,
		weight = 1,
		size = V(2, 4, 2),
		parts = {
			{ size = V(1.6, 1.6, 1.6), offset = V(0, -1.2, 0), color = DARK_WOOD, material = M.Wood },
			{ size = V(2, 0.4, 2), offset = V(0, -0.2, 0), color = WOOD, material = M.Wood },
			{ size = V(2, 1.8, 0.3), offset = V(0, 1.1, 0.85), color = WOOD, material = M.Wood },
		},
	},
	{
		id = "plant",
		shop = "furniture",
		name = "화분",
		price = 500,
		weight = 1,
		size = V(2.2, 4, 2.2),
		parts = {
			{ size = V(1.6, 1.6, 1.6), offset = V(0, -1.2, 0), color = RGB(190, 95, 60), material = M.Slate },
			{ size = V(2.2, 2.2, 2.2), offset = V(0, 0.9, 0), color = RGB(70, 150, 60), material = M.Grass, shape = Enum.PartType.Ball },
		},
	},
	{
		id = "lamp",
		shop = "furniture",
		name = "스탠드 조명",
		price = 1200,
		weight = 1,
		size = V(1.6, 6, 1.6),
		parts = {
			{ size = V(1.4, 0.3, 1.4), offset = V(0, -2.85, 0), color = RGB(50, 50, 50), material = M.Metal },
			{ size = V(0.3, 4.4, 0.3), offset = V(0, -0.5, 0), color = RGB(50, 50, 50), material = M.Metal },
			{ size = V(1.6, 1.3, 1.6), offset = V(0, 2.35, 0), color = RGB(255, 230, 170), material = M.Neon },
		},
	},
	{
		id = "table",
		shop = "furniture",
		name = "식탁",
		price = 3000,
		weight = 4,
		hideSpot = "식탁 밑",
		size = V(6, 3, 4),
		parts = {
			{ size = V(6, 0.4, 4), offset = V(0, 1.3, 0), color = WOOD, material = M.Wood },
			{ size = V(0.4, 2.6, 0.4), offset = V(2.6, -0.2, 1.6), color = DARK_WOOD, material = M.Wood },
			{ size = V(0.4, 2.6, 0.4), offset = V(-2.6, -0.2, 1.6), color = DARK_WOOD, material = M.Wood },
			{ size = V(0.4, 2.6, 0.4), offset = V(2.6, -0.2, -1.6), color = DARK_WOOD, material = M.Wood },
			{ size = V(0.4, 2.6, 0.4), offset = V(-2.6, -0.2, -1.6), color = DARK_WOOD, material = M.Wood },
		},
	},
	{
		id = "bookshelf",
		shop = "furniture",
		name = "책장",
		price = 5000,
		weight = 5,
		size = V(4, 7, 1.5),
		parts = {
			{ size = V(4, 7, 1.5), offset = V(0, 0, 0), color = DARK_WOOD, material = M.Wood },
			{ size = V(3.6, 1.2, 1.2), offset = V(0, -2, -0.2), color = RGB(180, 60, 60) },
			{ size = V(3.6, 1.2, 1.2), offset = V(0, 0, -0.2), color = RGB(60, 90, 180) },
			{ size = V(3.6, 1.2, 1.2), offset = V(0, 2, -0.2), color = RGB(70, 150, 80) },
		},
	},
	{
		id = "sofa",
		shop = "furniture",
		name = "소파",
		price = 6000,
		weight = 6,
		hideSpot = "소파 뒤",
		size = V(7, 3.5, 3),
		parts = {
			{ size = V(7, 1.5, 3), offset = V(0, -1, 0), color = RGB(70, 90, 140), material = M.Fabric },
			{ size = V(7, 2, 0.8), offset = V(0, 0.75, 1.1), color = RGB(70, 90, 140), material = M.Fabric },
			{ size = V(0.8, 1, 3), offset = V(3.1, 0.25, 0), color = RGB(60, 75, 120), material = M.Fabric },
			{ size = V(0.8, 1, 3), offset = V(-3.1, 0.25, 0), color = RGB(60, 75, 120), material = M.Fabric },
		},
	},
	{
		id = "bed",
		shop = "furniture",
		name = "침대",
		price = 8000,
		weight = 7,
		hideSpot = "침대 밑",
		size = V(6, 3, 9),
		parts = {
			{ size = V(6, 1.2, 9), offset = V(0, -0.9, 0), color = DARK_WOOD, material = M.Wood },
			{ size = V(5.6, 0.8, 8.4), offset = V(0, 0.1, -0.2), color = WHITE, material = M.Fabric },
			{ size = V(3.5, 0.5, 1.2), offset = V(0, 0.75, 3.2), color = RGB(250, 250, 255), material = M.Fabric },
			{ size = V(6, 3, 0.5), offset = V(0, 0, 4.25), color = DARK_WOOD, material = M.Wood },
		},
	},
	{
		id = "wardrobe",
		shop = "furniture",
		name = "옷장",
		price = 10000,
		weight = 8,
		hideSpot = "옷장 안",
		size = V(5, 8, 2.5),
		parts = {
			{ size = V(5, 8, 2.5), offset = V(0, 0, 0), color = WOOD, material = M.Wood },
			{ size = V(0.1, 7, 0.1), offset = V(0, 0, -1.28), color = DARK_WOOD },
			{ size = V(0.2, 1, 0.2), offset = V(0.4, 0, -1.3), color = RGB(220, 190, 80), material = M.Metal },
			{ size = V(0.2, 1, 0.2), offset = V(-0.4, 0, -1.3), color = RGB(220, 190, 80), material = M.Metal },
		},
	},
	{
		id = "tv",
		shop = "luxury",
		name = "TV",
		price = 15000,
		weight = 5,
		size = V(6, 4, 1.5),
		parts = {
			{ size = V(4, 1, 1.5), offset = V(0, -1.5, 0), color = RGB(40, 40, 40), material = M.Wood },
			{ size = V(6, 3, 0.4), offset = V(0, 0.5, 0), color = RGB(15, 15, 15) },
			{ size = V(5.6, 2.6, 0.1), offset = V(0, 0.5, -0.25), color = RGB(80, 160, 255), material = M.Neon },
		},
	},
	{
		id = "fridge",
		shop = "luxury",
		name = "냉장고",
		price = 20000,
		weight = 10,
		size = V(3.5, 7, 3),
		parts = {
			{ size = V(3.5, 7, 3), offset = V(0, 0, 0), color = WHITE, material = M.SmoothPlastic },
			{ size = V(3.5, 0.1, 0.1), offset = V(0, 1.5, -1.52), color = RGB(150, 150, 150) },
			{ size = V(0.2, 2, 0.2), offset = V(1.4, 2.6, -1.6), color = RGB(150, 150, 150), material = M.Metal },
			{ size = V(0.2, 2, 0.2), offset = V(1.4, -0.5, -1.6), color = RGB(150, 150, 150), material = M.Metal },
		},
	},
	{
		id = "piano",
		shop = "luxury",
		name = "피아노",
		price = 60000,
		weight = 14,
		size = V(6, 4.5, 3.5),
		parts = {
			{ size = V(6, 4.5, 2), offset = V(0, 0, 0.75), color = RGB(20, 20, 20), material = M.Glass },
			{ size = V(6, 0.8, 1.5), offset = V(0, -0.85, -1), color = RGB(20, 20, 20), material = M.Glass },
			{ size = V(5.6, 0.3, 1.3), offset = V(0, -0.3, -1), color = WHITE },
		},
	},
	{
		id = "statue",
		shop = "luxury",
		name = "황금 동상",
		price = 200000,
		weight = 18,
		size = V(3, 7, 3),
		parts = {
			{ size = V(3, 1.5, 3), offset = V(0, -2.75, 0), color = RGB(230, 230, 225), material = M.Marble },
			{ size = V(1.8, 4, 1.8), offset = V(0, 0, 0), color = RGB(255, 200, 50), material = M.Foil },
			{ size = V(1.5, 1.5, 1.5), offset = V(0, 2.75, 0), color = RGB(255, 200, 50), material = M.Foil, shape = Enum.PartType.Ball },
		},
	},
}

local FurnitureCatalog = {}
FurnitureCatalog.list = items
FurnitureCatalog.byId = {} :: { [string]: ItemDef }

for _, item in ipairs(items) do
	FurnitureCatalog.byId[item.id] = item
end

function FurnitureCatalog.get(id: string): ItemDef?
	return FurnitureCatalog.byId[id]
end

return FurnitureCatalog
