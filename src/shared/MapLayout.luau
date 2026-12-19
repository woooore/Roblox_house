--[[
	마을 배치도. 서버(집터·도로·마트 생성)와 클라이언트(미니맵)가 같이 씀.

	        북쪽 바깥 집 3채 (도로 쪽을 봄)
	  ┌──────────── 북쪽 길 (z = -80) ────────────┐
	  │     북쪽 안쪽 집 3채                       │
	서쪽 [가구 마트]                    [가전·명품관] 동쪽
	 길     남쪽 안쪽 집 3채                       길
	  └──────────── 남쪽 길 (z = +80) ────────────┘
	        남쪽 바깥 집 3채

	좌표는 (x, z). 북쪽 = -Z (미니맵 위쪽)
]]

export type PlotSpot = {
	x: number,
	z: number,
	facing: number, -- 집 앞(대문)이 바라보는 방향: 1 = +Z(남쪽), -1 = -Z(북쪽)
}

export type Road = {
	x: number, -- 중심
	z: number,
	sizeX: number,
	sizeZ: number,
}

export type Mart = {
	id: string,
	name: string,
	shop: string, -- FurnitureCatalog 의 shop 값과 맞춤
	x: number,
	z: number,
}

local MapLayout = {}

MapLayout.ROAD_WIDTH = 24
local STREET_Z = 80
local AVENUE_X = 260
local W = MapLayout.ROAD_WIDTH

MapLayout.ROADS = {
	{ x = 0, z = -STREET_Z, sizeX = AVENUE_X * 2 + W, sizeZ = W }, -- 북쪽 길
	{ x = 0, z = STREET_Z, sizeX = AVENUE_X * 2 + W, sizeZ = W }, -- 남쪽 길
	{ x = -AVENUE_X, z = 0, sizeX = W, sizeZ = STREET_Z * 2 }, -- 서쪽 길
	{ x = AVENUE_X, z = 0, sizeX = W, sizeZ = STREET_Z * 2 }, -- 동쪽 길
	{ x = -220, z = 0, sizeX = 56, sizeZ = 16 }, -- 서쪽 길 → 가구 마트 진입로
	{ x = 220, z = 0, sizeX = 56, sizeZ = 16 }, -- 동쪽 길 → 가전·명품관 진입로
} :: { Road }

-- 집터 12곳 (집터 한 변 60, 간격 70)
local plots: { PlotSpot } = {}
local columns = { -70, 0, 70 }
local rows = {
	{ z = -128, facing = 1 }, -- 북쪽 바깥: 남쪽(북쪽 길)을 봄
	{ z = -32, facing = -1 }, -- 북쪽 안쪽: 북쪽(북쪽 길)을 봄
	{ z = 32, facing = 1 }, -- 남쪽 안쪽: 남쪽(남쪽 길)을 봄
	{ z = 128, facing = -1 }, -- 남쪽 바깥: 북쪽(남쪽 길)을 봄
}
for _, row in ipairs(rows) do
	for _, x in ipairs(columns) do
		table.insert(plots, { x = x, z = row.z, facing = row.facing })
	end
end
MapLayout.PLOTS = plots

MapLayout.MARTS = {
	{ id = "furniture", name = "🛋 가구 마트", shop = "furniture", x = -165, z = 0 },
	{ id = "luxury", name = "💎 가전·명품관", shop = "luxury", x = 165, z = 0 },
} :: { Mart }

-- 미니맵에 그릴 범위
MapLayout.BOUNDS = { minX = -290, maxX = 290, minZ = -175, maxZ = 175 }

-- 집터 바닥 중앙 CFrame (앞쪽 -Z 로컬 방향이 대문 = 도로 쪽)
function MapLayout.plotCFrame(spot: PlotSpot): CFrame
	local position = Vector3.new(spot.x, 0, spot.z)
	return CFrame.lookAt(position, position + Vector3.new(0, 0, spot.facing))
end

return MapLayout
