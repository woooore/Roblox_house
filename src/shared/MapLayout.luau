--[[
	마을 배치도. 서버(집터·도로·마트 생성)와 클라이언트(미니맵)가 같이 씀.

	              북쪽 집 4채 (도로 쪽을 봄)
	        ┌────────── 북쪽 길 (z = -70) ──────────┐
	서쪽    │                                        │    동쪽
	집 2채  │      🍣 회전 가구 마트 (마을 한가운데)   │  집 2채
	        │                                        │
	        └────────── 남쪽 길 (z = +70) ──────────┘
	              남쪽 집 4채

	좌표는 (x, z). 북쪽 = -Z (미니맵 위쪽)
]]

export type PlotSpot = {
	x: number,
	z: number,
	fx: number, -- 집 앞(대문)이 바라보는 방향 (도로 쪽)
	fz: number,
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
	x: number,
	z: number,
	sizeX: number,
	sizeZ: number,
}

local MapLayout = {}

MapLayout.ROAD_WIDTH = 24
local STREET_Z = 70 -- 북쪽/남쪽 길 위치
local AVENUE_X = 150 -- 서쪽/동쪽 길 위치
local W = MapLayout.ROAD_WIDTH

MapLayout.ROADS = {
	{ x = 0, z = -STREET_Z, sizeX = AVENUE_X * 2 + W, sizeZ = W }, -- 북쪽 길
	{ x = 0, z = STREET_Z, sizeX = AVENUE_X * 2 + W, sizeZ = W }, -- 남쪽 길
	{ x = -AVENUE_X, z = 0, sizeX = W, sizeZ = STREET_Z * 2 - W }, -- 서쪽 길
	{ x = AVENUE_X, z = 0, sizeX = W, sizeZ = STREET_Z * 2 - W }, -- 동쪽 길
} :: { Road }

-- 집터 12곳 (한 변 60). 도로 바깥쪽에 둘러서 배치, 대문은 도로 쪽
local PLOT_OFFSET = W / 2 + 6 + 30 -- 도로 중심에서 집터 중심까지
MapLayout.PLOTS = {
	-- 북쪽 4채 (남쪽을 봄)
	{ x = -105, z = -STREET_Z - PLOT_OFFSET, fx = 0, fz = 1 },
	{ x = -35, z = -STREET_Z - PLOT_OFFSET, fx = 0, fz = 1 },
	{ x = 35, z = -STREET_Z - PLOT_OFFSET, fx = 0, fz = 1 },
	{ x = 105, z = -STREET_Z - PLOT_OFFSET, fx = 0, fz = 1 },
	-- 남쪽 4채 (북쪽을 봄)
	{ x = -105, z = STREET_Z + PLOT_OFFSET, fx = 0, fz = -1 },
	{ x = -35, z = STREET_Z + PLOT_OFFSET, fx = 0, fz = -1 },
	{ x = 35, z = STREET_Z + PLOT_OFFSET, fx = 0, fz = -1 },
	{ x = 105, z = STREET_Z + PLOT_OFFSET, fx = 0, fz = -1 },
	-- 서쪽 2채 (동쪽을 봄)
	{ x = -AVENUE_X - PLOT_OFFSET, z = -33, fx = 1, fz = 0 },
	{ x = -AVENUE_X - PLOT_OFFSET, z = 33, fx = 1, fz = 0 },
	-- 동쪽 2채 (서쪽을 봄)
	{ x = AVENUE_X + PLOT_OFFSET, z = -33, fx = -1, fz = 0 },
	{ x = AVENUE_X + PLOT_OFFSET, z = 33, fx = -1, fz = 0 },
} :: { PlotSpot }

-- 마을 한가운데 큰 마트 1곳 (가구 컨베이어)
MapLayout.MARTS = {
	{ id = "sushi", name = "🍣 회전 가구 마트", x = 0, z = 0, sizeX = 150, sizeZ = 96 },
} :: { Mart }

-- 💵 가구 판매소 (마트 동쪽 옆 빈터)
MapLayout.SELL_SHOP = { x = 106, z = 0, sizeX = 36, sizeZ = 30 }

-- 계절 광장 (마트 서쪽 옆 빈터. 크리스마스 트리, 벚나무 등 SeasonService 가 꾸밈)
MapLayout.PLAZA = { x = -106, z = 0, sizeX = 36, sizeZ = 36 }

-- 🦁 탈것 가게: 광장(트리) 남쪽·북쪽 진열대 두 줄 (MountShopService)
MapLayout.MOUNT_SHOP = {
	{ x = -106, z = 36, sizeX = 56, sizeZ = 14 },
	{ x = -106, z = -36, sizeX = 56, sizeZ = 14 },
}

-- 🦆 비밀 장소 (이스터에그). 미니맵에는 일부러 안 그림
MapLayout.SECRET = { x = -225, z = -140 }

-- 미니맵에 그릴 범위
MapLayout.BOUNDS = { minX = -250, maxX = 250, minZ = -165, maxZ = 165 }

-- 집터 바닥 중앙 CFrame (앞쪽 -Z 로컬 방향이 대문 = 도로 쪽)
function MapLayout.plotCFrame(spot: PlotSpot): CFrame
	local position = Vector3.new(spot.x, 0, spot.z)
	return CFrame.lookAt(position, position + Vector3.new(spot.fx, 0, spot.fz))
end

return MapLayout
