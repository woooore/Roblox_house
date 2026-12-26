--[[
	TownService: 마을 꾸미기 — 도로, 차선, 가로등, 나무. (계절 장식은 SeasonService)
	배치는 src/shared/MapLayout.luau
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)

local TownService = {}

local ROAD_COLOR = Color3.fromRGB(70, 70, 75)
local LINE_COLOR = Color3.fromRGB(255, 220, 90)

local function makePart(parent: Instance, props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

local function buildRoads(parent: Instance)
	for _, road in ipairs(MapLayout.ROADS) do
		makePart(parent, {
			Name = "Road",
			Size = Vector3.new(road.sizeX, 0.2, road.sizeZ),
			CFrame = CFrame.new(road.x, 0.1, road.z),
			Color = ROAD_COLOR,
			Material = Enum.Material.Asphalt,
		})

		-- 가운데 점선 (긴 도로만)
		local length = math.max(road.sizeX, road.sizeZ)
		if length > 100 then
			local alongX = road.sizeX > road.sizeZ
			local start = -length / 2 + 6
			local pos = start
			while pos < length / 2 - 6 do
				local offset = if alongX then Vector3.new(pos, 0, 0) else Vector3.new(0, 0, pos)
				makePart(parent, {
					Name = "Line",
					Size = if alongX then Vector3.new(6, 0.05, 0.6) else Vector3.new(0.6, 0.05, 6),
					CFrame = CFrame.new(road.x, 0.22, road.z) + offset,
					Color = LINE_COLOR,
					Material = Enum.Material.SmoothPlastic,
					CanCollide = false,
				})
				pos += 14
			end
		end
	end
end

local function buildLamp(parent: Instance, position: Vector3)
	makePart(parent, {
		Name = "LampPole",
		Size = Vector3.new(0.6, 12, 0.6),
		CFrame = CFrame.new(position + Vector3.new(0, 6, 0)),
		Color = Color3.fromRGB(40, 40, 45),
		Material = Enum.Material.Metal,
	})
	local head = makePart(parent, {
		Name = "LampHead",
		Size = Vector3.new(1.6, 1, 1.6),
		CFrame = CFrame.new(position + Vector3.new(0, 12.5, 0)),
		Color = Color3.fromRGB(255, 240, 200),
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	local light = Instance.new("PointLight")
	light.Range = 30
	light.Brightness = 1
	light.Color = Color3.fromRGB(255, 230, 180)
	light.Parent = head
end

local function buildTree(parent: Instance, position: Vector3, scale: number)
	makePart(parent, {
		Name = "Trunk",
		Size = Vector3.new(1.5, 7, 1.5) * scale,
		CFrame = CFrame.new(position + Vector3.new(0, 3.5 * scale, 0)),
		Color = Color3.fromRGB(110, 75, 45),
		Material = Enum.Material.Wood,
	})
	makePart(parent, {
		Name = "Leaves",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(8, 8, 8) * scale,
		CFrame = CFrame.new(position + Vector3.new(0, 9 * scale, 0)),
		Color = Color3.fromRGB(60, 140, 60),
		Material = Enum.Material.Grass,
		CanCollide = false,
	})
end

-- 이 위치가 집터/도로/마트와 겹치는지
-- plotMargin: 집터 주변은 더 넓게 비워둘 때 (나무가 대문 앞을 막지 않게)
local function isBlocked(x: number, z: number, margin: number, plotMargin: number?): boolean
	local half = Config.PLOT_SIZE / 2 + (plotMargin or margin)
	for _, spot in ipairs(MapLayout.PLOTS) do
		if math.abs(x - spot.x) < half and math.abs(z - spot.z) < half then
			return true
		end
	end
	for _, road in ipairs(MapLayout.ROADS) do
		if math.abs(x - road.x) < road.sizeX / 2 + margin and math.abs(z - road.z) < road.sizeZ / 2 + margin then
			return true
		end
	end
	local shop = MapLayout.SELL_SHOP
	if math.abs(x - shop.x) < shop.sizeX / 2 + margin and math.abs(z - shop.z) < shop.sizeZ / 2 + margin then
		return true
	end
	local plaza = MapLayout.PLAZA
	if math.abs(x - plaza.x) < plaza.sizeX / 2 + margin and math.abs(z - plaza.z) < plaza.sizeZ / 2 + margin then
		return true
	end
	for _, area in ipairs(MapLayout.MOUNT_SHOP) do
		if math.abs(x - area.x) < area.sizeX / 2 + margin and math.abs(z - area.z) < area.sizeZ / 2 + margin then
			return true
		end
	end
	-- 비밀 장소 (나무는 따로 둘러 심음)
	if math.abs(x - MapLayout.SECRET.x) < 15 and math.abs(z - MapLayout.SECRET.z) < 15 then
		return true
	end
	for _, mart in ipairs(MapLayout.MARTS) do
		if math.abs(x - mart.x) < mart.sizeX / 2 + margin and math.abs(z - mart.z) < mart.sizeZ / 2 + margin then
			return true
		end
	end
	return false
end

local function buildDecorations(parent: Instance)
	-- 가로등: 각 도로 양옆을 따라 일정 간격으로 (집터·마트와 겹치면 건너뜀)
	local sideOffset = MapLayout.ROAD_WIDTH / 2 + 2
	for _, road in ipairs(MapLayout.ROADS) do
		local alongX = road.sizeX > road.sizeZ
		local length = if alongX then road.sizeX else road.sizeZ
		for t = -length / 2 + 10, length / 2 - 10, 35 do
			for _, side in ipairs({ -1, 1 }) do
				local x = if alongX then road.x + t else road.x + side * sideOffset
				local z = if alongX then road.z + side * sideOffset else road.z + t
				if not isBlocked(x, z, 0.5) then
					buildLamp(parent, Vector3.new(x, 0, z))
				end
			end
		end
	end

	-- 나무: 격자로 훑으면서 빈 곳에만 (매번 같은 모양이 되도록 고정 시드)
	local random = Random.new(20261219)
	local bounds = MapLayout.BOUNDS
	for x = bounds.minX + 10, bounds.maxX - 10, 22 do
		for z = bounds.minZ + 10, bounds.maxZ - 10, 22 do
			local jx = x + random:NextNumber(-6, 6)
			local jz = z + random:NextNumber(-6, 6)
			if random:NextNumber() < 0.55 and not isBlocked(jx, jz, 5, 14) then
				buildTree(parent, Vector3.new(jx, 0, jz), random:NextNumber(0.8, 1.3))
			end
		end
	end
end

-- 비밀 장소를 나무로 둘러싸서 가까이 가야 보이게
local function buildSecretGrove(parent: Instance)
	for i = 0, 7 do
		local angle = i / 8 * math.pi * 2
		local position = Vector3.new(MapLayout.SECRET.x + math.cos(angle) * 12, 0, MapLayout.SECRET.z + math.sin(angle) * 12)
		buildTree(parent, position, 1)
	end
end

function TownService.init()
	local town = Instance.new("Folder")
	town.Name = "Town"
	buildRoads(town)
	buildDecorations(town)
	buildSecretGrove(town)
	town.Parent = Workspace
end

return TownService
