--[[
	HouseService: 집 단계(HouseStage)에 맞춰 건물을 짓고, 표지판에서 확장을 판매.

	- 벽 + 창문 + 지붕 + 앞쪽(도로 방향)에 문 구멍, 안쪽은 칸막이벽으로 방 나누기 (HouseRooms)
	- 2·3층은 계단으로 올라감. 앞쪽에 뚫린 출구 + 바깥 사다리: 들어오는 건 누구나, 나가는 건 집주인만 (ownerDoor)
	- 집 앞 표지판에서 E키 꾹 → 다음 단계로 확장 (집주인만 보임)
	- 단계·가격·경비 종류는 src/shared/HouseStages.luau
	- 집 꾸미기(스킨): 벽·지붕·바닥 색 + 벽 스티커 (src/shared/HouseSkins.luau)
	  클라이언트 🎨 꾸미기 화면 → Decorate 리모트 → 서버가 권한(게임패스) 확인 후 저장·적용
	  집을 확장하면 벽 위치가 바뀌니까 스티커는 떼어짐 (색은 유지)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)
local HouseRooms = require(ReplicatedStorage.Shared.HouseRooms)
local Seasons = require(ReplicatedStorage.Shared.Seasons)
local HouseSkins = require(ReplicatedStorage.Shared.HouseSkins)
local DataService = require(script.Parent.DataService)
local FurnitureService = require(script.Parent.FurnitureService)
local PlotService = require(script.Parent.PlotService)

local HouseService = {}

local WALL_THICKNESS = 1
local STAIR_WIDTH = HouseRooms.STAIR_WIDTH
local STAIR_RISE = HouseRooms.STAIR_RISE
local STAIR_RUN = HouseRooms.STAIR_RUN

local notify: (player: Player, message: string, kind: string?) -> () = function() end
local applyLook: (folder: Instance, plot: PlotService.Plot) -> ()
local stageChangedHandlers: { (plot: PlotService.Plot, stage: number) -> () } = {}

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	return part
end

local function buildDogHouse(parent: Instance, base: CFrame)
	local model = Instance.new("Model")
	model.Name = "DogHouse"
	makePart({
		Name = "Body",
		Size = Vector3.new(6, 5, 6),
		CFrame = base * CFrame.new(0, 2.5, 0),
		Color = Color3.fromRGB(150, 100, 60),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "Roof",
		Size = Vector3.new(7.5, 1, 7.5),
		CFrame = base * CFrame.new(0, 5.5, 0),
		Color = Color3.fromRGB(170, 50, 50),
		Parent = model,
	})
	makePart({
		Name = "Door",
		Size = Vector3.new(2.5, 3, 0.2),
		CFrame = base * CFrame.new(0, 1.5, -3),
		Color = Color3.fromRGB(20, 20, 20),
		CanCollide = false,
		Parent = model,
	})
	model.Parent = parent
end

local function wall(parent: Instance, houseCf: CFrame, stage: HouseStages.Stage, size: Vector3, offset: Vector3)
	makePart({
		Name = "Wall",
		Size = size,
		CFrame = houseCf * CFrame.new(offset),
		Color = stage.wallColor,
		Material = stage.wallMaterial,
		Parent = parent,
	})
end

local function trim(parent: Instance, houseCf: CFrame, stage: HouseStages.Stage, size: Vector3, offset: Vector3)
	makePart({
		Name = "Trim",
		Size = size,
		CFrame = houseCf * CFrame.new(offset),
		Color = stage.trimColor,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = parent,
	})
end

export type Opening = {
	u: number, -- 벽을 따라 가운데 위치
	yb: number, -- 구멍 바닥 높이
	w: number, -- 구멍 너비
	h: number, -- 구멍 높이
	glass: boolean, -- true = 유리창, false = 뚫린 문
}

-- 구멍(문·창문)이 뚫린 벽. side: "front"(-Z) | "back"(+Z) | "left"(-X) | "right"(+X)
-- 벽을 세로 기둥 조각으로 나눠서 구멍 위·아래만 채움 → 창문으로 밖이 진짜 보임
local function openWall(parent: Instance, houseCf: CFrame, stage: HouseStages.Stage, side: string, w: number, d: number, height: number, openings: { Opening })
	local t = WALL_THICKNESS
	local alongX = side == "front" or side == "back"
	local length = if alongX then w else d
	local fixed = if side == "front" then -d / 2 elseif side == "back" then d / 2 elseif side == "left" then -w / 2 else w / 2

	local function toLocal(u: number, y: number, outward: number?): Vector3
		local o = outward or 0
		if alongX then
			return Vector3.new(u, y, fixed + (if fixed < 0 then -o else o))
		end
		return Vector3.new(fixed + (if fixed < 0 then -o else o), y, u)
	end
	local function sizeOf(along: number, h: number, thick: number): Vector3
		return if alongX then Vector3.new(along, h, thick) else Vector3.new(thick, h, along)
	end
	local function piece(u0: number, u1: number, y0: number, y1: number)
		if u1 - u0 < 0.05 or y1 - y0 < 0.05 then
			return
		end
		wall(parent, houseCf, stage, sizeOf(u1 - u0, y1 - y0, t), toLocal((u0 + u1) / 2, (y0 + y1) / 2))
	end

	-- 구멍 가장자리마다 세로로 자름
	local cuts = { -length / 2, length / 2 }
	for _, o in ipairs(openings) do
		table.insert(cuts, math.clamp(o.u - o.w / 2, -length / 2, length / 2))
		table.insert(cuts, math.clamp(o.u + o.w / 2, -length / 2, length / 2))
	end
	table.sort(cuts)
	for k = 1, #cuts - 1 do
		local a, b = cuts[k], cuts[k + 1]
		if b - a > 0.01 then
			local covering = {}
			for _, o in ipairs(openings) do
				if o.u - o.w / 2 <= a + 0.01 and o.u + o.w / 2 >= b - 0.01 then
					table.insert(covering, o)
				end
			end
			table.sort(covering, function(x, y)
				return x.yb < y.yb
			end)
			local y = 0
			for _, o in ipairs(covering) do
				piece(a, b, y, o.yb)
				y = o.yb + o.h
			end
			piece(a, b, y, height)
		end
	end

	-- 유리 + 창틀
	for _, o in ipairs(openings) do
		if o.glass then
			makePart({
				Name = "Window",
				Size = sizeOf(o.w, o.h, 0.2),
				CFrame = houseCf * CFrame.new(toLocal(o.u, o.yb + o.h / 2)),
				Color = Color3.fromRGB(190, 225, 250),
				Material = Enum.Material.Glass,
				Transparency = 0.6,
				Parent = parent,
			})
			local depth = t + 0.3
			trim(parent, houseCf, stage, sizeOf(o.w + 0.8, 0.4, depth), toLocal(o.u, o.yb + o.h + 0.2))
			trim(parent, houseCf, stage, sizeOf(o.w + 0.8, 0.4, depth + 0.4), toLocal(o.u, o.yb - 0.2))
			trim(parent, houseCf, stage, sizeOf(0.4, o.h, depth), toLocal(o.u - o.w / 2 - 0.2, o.yb + o.h / 2))
			trim(parent, houseCf, stage, sizeOf(0.4, o.h, depth), toLocal(o.u + o.w / 2 + 0.2, o.yb + o.h / 2))
			if o.w >= 6 then
				-- 큰 창은 가운데 창살
				trim(parent, houseCf, stage, sizeOf(0.25, o.h, 0.4), toLocal(o.u, o.yb + o.h / 2))
			end
		end
	end
end

-- 지붕: gable(양쪽으로 기울어진 지붕) / flat(평평한 지붕 + 난간)
local function roof(parent: Instance, houseCf: CFrame, stage: HouseStages.Stage, w: number, d: number, top: number)
	if stage.roofStyle == "gable" then
		local roofHeight = math.max(4, d * 0.3)
		local dd = d + 3
		for _, sign in ipairs({ -1, 1 }) do
			local wedge = Instance.new("WedgePart")
			wedge.Name = "Roof"
			wedge.Anchored = true
			wedge.Size = Vector3.new(w + 3, roofHeight, dd / 2)
			-- 쐐기의 높은 쪽(+Z)이 가운데를 보도록
			wedge.CFrame = houseCf * CFrame.new(0, top + roofHeight / 2, sign * dd / 4) * CFrame.Angles(0, if sign > 0 then math.pi else 0, 0)
			wedge.Color = stage.roofColor
			wedge.Material = Enum.Material.Slate
			wedge.Parent = parent
		end
		-- 천장 (지붕 밑을 막음)
		makePart({
			Name = "Roof",
			Size = Vector3.new(w + 1, 0.4, d + 1),
			CFrame = houseCf * CFrame.new(0, top + 0.2, 0),
			Color = stage.roofColor,
			Parent = parent,
		})
	else
		makePart({
			Name = "Roof",
			Size = Vector3.new(w + 2, 1, d + 2),
			CFrame = houseCf * CFrame.new(0, top + 0.5, 0),
			Color = stage.roofColor,
			Parent = parent,
		})
		-- 옥상 난간
		for _, info in ipairs({
			{ Vector3.new(w + 2, 1.2, 0.4), Vector3.new(0, top + 1.6, d / 2 + 0.8) },
			{ Vector3.new(w + 2, 1.2, 0.4), Vector3.new(0, top + 1.6, -d / 2 - 0.8) },
			{ Vector3.new(0.4, 1.2, d + 2), Vector3.new(w / 2 + 0.8, top + 1.6, 0) },
			{ Vector3.new(0.4, 1.2, d + 2), Vector3.new(-w / 2 - 0.8, top + 1.6, 0) },
		}) do
			trim(parent, houseCf, stage, info[1], info[2])
		end
	end
end

-- floor층 바닥 + 아래층에서 올라오는 계단 (벽을 따라 앞에서 뒤로 올라감. 층마다 왼쪽/오른쪽 번갈아)
local function upperFloor(parent: Instance, houseCf: CFrame, stage: HouseStages.Stage, w: number, d: number, floor: number)
	local t = WALL_THICKNESS
	local fh = stage.floorHeight
	local base = (floor - 2) * fh -- 계단이 시작되는 층의 바닥 높이
	local top = base + fh -- 이 층 바닥 높이
	local slab = HouseStages.SLAB
	local steps = math.ceil(fh / STAIR_RISE)
	local runLength = steps * STAIR_RUN
	local side = HouseRooms.stairSide(floor - 1)
	local stairX = side * (w / 2 - t / 2 - STAIR_WIDTH / 2)
	local stairStartZ = HouseRooms.stairStart(stage) -- 계단 시작(낮은 쪽)

	for i = 1, steps do
		local stepTop = math.min(i * STAIR_RISE, fh)
		makePart({
			Name = "Stairs",
			Size = Vector3.new(STAIR_WIDTH, stepTop, STAIR_RUN),
			CFrame = houseCf * CFrame.new(stairX, base + stepTop / 2, stairStartZ + (i - 0.5) * STAIR_RUN),
			Color = stage.trimColor,
			Material = Enum.Material.WoodPlanks,
			Parent = parent,
		})
	end

	-- 바닥판: 계단 옆 큰 판 + 계단 앞쪽 작은 판 (계단 위는 뚫림)
	local function floorPlate(size: Vector3, offset: Vector3)
		makePart({
			Name = "UpperFloor",
			Size = size,
			CFrame = houseCf * CFrame.new(offset),
			Color = Color3.fromRGB(190, 155, 110),
			Material = Enum.Material.WoodPlanks,
			Parent = parent,
		})
	end
	floorPlate(Vector3.new(w - t - STAIR_WIDTH, slab, d - t), Vector3.new(-side * STAIR_WIDTH / 2, top - slab / 2, 0))
	local frontLength = (stairStartZ - 2) - (-d / 2 + t / 2)
	if frontLength > 0.5 then
		floorPlate(Vector3.new(STAIR_WIDTH, slab, frontLength), Vector3.new(stairX, top - slab / 2, -d / 2 + t / 2 + frontLength / 2))
	end
	-- 계단 구멍 난간 (다 올라온 뒤쪽 4칸은 비워서 나가는 길)
	trim(parent, houseCf, stage, Vector3.new(0.3, 3, runLength - 2), Vector3.new(stairX - side * STAIR_WIDTH / 2, top + 1.5, stairStartZ + runLength / 2 - 3))
	-- 바깥 띠 (벽 바깥에만 두름. 안쪽을 덮으면 위층 바닥을 가려버림)
	trim(parent, houseCf, stage, Vector3.new(w + 1.6, 0.8, 0.3), Vector3.new(0, top, -d / 2 - 0.65))
	trim(parent, houseCf, stage, Vector3.new(w + 1.6, 0.8, 0.3), Vector3.new(0, top, d / 2 + 0.65))
	trim(parent, houseCf, stage, Vector3.new(0.3, 0.8, d + 1.6), Vector3.new(-w / 2 - 0.65, top, 0))
	trim(parent, houseCf, stage, Vector3.new(0.3, 0.8, d + 1.6), Vector3.new(w / 2 + 0.65, top, 0))
end

-- 방을 나누는 칸막이벽 (통로만 뚫려 있고 문짝은 없음)
local function innerWalls(parent: Instance, houseCf: CFrame, stage: HouseStages.Stage, floor: number)
	local base = (floor - 1) * stage.floorHeight
	local height = stage.floorHeight - (if floor < stage.floors then HouseStages.SLAB else 0)
	local doorHeight = math.min(9, height - 1)
	local color = stage.wallColor:Lerp(Color3.new(1, 1, 1), 0.35)

	for _, w in ipairs(HouseRooms.walls(stage, floor)) do
		local function piece(from: number, to: number, y0: number, y1: number)
			if to - from < 0.05 then
				return
			end
			local along, y = (from + to) / 2, base + (y0 + y1) / 2
			makePart({
				Name = "Wall", -- 바깥벽처럼 색·스티커를 쓸 수 있음
				Size = if w.axis == "x"
					then Vector3.new(HouseRooms.THICKNESS, y1 - y0, to - from)
					else Vector3.new(to - from, y1 - y0, HouseRooms.THICKNESS),
				CFrame = houseCf * (if w.axis == "x" then CFrame.new(w.at, y, along) else CFrame.new(along, y, w.at)),
				Color = color,
				Material = Enum.Material.SmoothPlastic,
				Parent = parent,
			})
		end
		local doors = table.clone(w.doors)
		table.sort(doors, function(a, b)
			return a.center < b.center
		end)
		local cursor = w.from
		for _, door in ipairs(doors) do
			local a, b = door.center - door.width / 2, door.center + door.width / 2
			piece(cursor, a, 0, height)
			piece(a, b, doorHeight, height) -- 통로 위
			cursor = b
		end
		piece(cursor, w.to, 0, height)
	end
end

-- 바깥벽 한 면을 안쪽 벽·현관문·계단에 안 걸리게 나눠서, 칸(방)마다 창문을 냄
local function addWindows(list: { Opening }, half: number, blocked: { { number } }, winW: number, yb: number, hh: number)
	table.sort(blocked, function(a, b)
		return a[1] < b[1]
	end)
	local function fill(from: number, to: number)
		local count = if to - from >= 20 then 2 else 1
		local part = (to - from) / count
		local width = math.min(winW, part - 1.4)
		if width < 1.4 then
			return
		end
		for k = 1, count do
			table.insert(list, { u = from + (k - 0.5) * part, yb = yb, w = width, h = hh, glass = true })
		end
	end
	local cursor = -half
	for _, range in ipairs(blocked) do
		if range[1] > cursor then
			fill(cursor, range[1])
		end
		cursor = math.max(cursor, range[2])
	end
	if half > cursor then
		fill(cursor, half)
	end
end

-- 지붕 네 귀퉁이의 뾰족탑 (성·궁전). 지붕 위에만 있어서 집 안 공간은 안 줄어듦
local function towers(parent: Instance, houseCf: CFrame, stage: HouseStages.Stage, w: number, d: number, top: number)
	local upright = CFrame.Angles(0, 0, math.pi / 2)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local base = houseCf * CFrame.new(sx * (w / 2 - 1), top + 0.4, sz * (d / 2 - 1))
			makePart({
				Name = "Tower",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(8, 6, 6),
				CFrame = base * CFrame.new(0, 4, 0) * upright,
				Color = stage.wallColor,
				Material = stage.wallMaterial,
				Parent = parent,
			})
			for i, width in ipairs({ 7, 5.4, 3.8, 2.2, 0.9 }) do
				makePart({
					Name = "Roof",
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(1.2, width, width),
					CFrame = base * CFrame.new(0, 7.4 + i * 1.2, 0) * upright,
					Color = stage.roofColor,
					CanCollide = false,
					Parent = parent,
				})
			end
		end
	end
end

-- 계절 장식: 겨울엔 지붕에 눈, 크리스마스엔 처마에 깜빡이는 전구
local LIGHT_COLORS = { Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 210, 70), Color3.fromRGB(80, 220, 110), Color3.fromRGB(90, 160, 255) }
local function seasonDecor(parent: Instance, houseCf: CFrame, stage: HouseStages.Stage, w: number, d: number, top: number)
	if Seasons.current().snow then
		local props = {
			Name = "RoofSnow",
			Color = Color3.fromRGB(248, 251, 255),
			Material = Enum.Material.Snow,
			CanCollide = false,
			CanQuery = false,
		}
		if stage.roofStyle == "gable" then
			-- 지붕 위쪽 60%만 덮음 → 고른 지붕 색은 아래쪽에 그대로 보임
			local roofHeight = math.max(4, d * 0.3)
			local half = (d + 3) / 2
			for _, sign in ipairs({ -1, 1 }) do
				local wedge = Instance.new("WedgePart")
				wedge.Anchored = true
				for key, value in pairs(props) do
					(wedge :: any)[key] = value
				end
				wedge.Size = Vector3.new(w + 3.2, roofHeight * 0.6, half * 0.6)
				wedge.CFrame = houseCf * CFrame.new(0, top + roofHeight * 0.7 + 0.25, sign * half * 0.3) * CFrame.Angles(0, if sign > 0 then math.pi else 0, 0)
				wedge.Parent = parent
			end
		else
			props.Size = Vector3.new(w + 1, 0.3, d + 1)
			props.CFrame = houseCf * CFrame.new(0, top + 1.15, 0)
			props.Parent = parent
			makePart(props)
		end
	end

	if Seasons.currentId() == "christmas" then
		local count = math.floor(w / 2.5)
		for i = 0, count do
			local bulb = makePart({
				Name = "Bulb",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.6, 0.6, 0.6),
				CFrame = houseCf * CFrame.new(-w / 2 + i * w / count, top - 0.5 - (i % 2) * 0.35, -d / 2 - 1.1),
				Color = LIGHT_COLORS[i % #LIGHT_COLORS + 1],
				Material = Enum.Material.Neon,
				CanCollide = false,
				CanQuery = false,
				CastShadow = false,
				Parent = parent,
			})
			CollectionService:AddTag(bulb, "TwinkleLight")
		end
	end
end

-- 2·3층 출구의 투명한 벽. 밖에서 들어오는 건 누구나, 안에서 나가는 건 집주인만
-- 실제로 막고 풀어주는 건 각자 화면에서 (src/client/OwnerDoorClient.luau), 여기서는 안내만
local ownerOnlyAt: { [Player]: number } = {}
local enteringAt: { [Player]: number } = {} -- 밖에서 이 문에 닿은 마지막 시각
Players.PlayerRemoving:Connect(function(player)
	ownerOnlyAt[player] = nil
	enteringAt[player] = nil
end)

local function ownerDoor(parent: Instance, plot: PlotService.Plot, houseCf: CFrame, size: Vector3, offset: Vector3)
	local door = makePart({
		Name = "OwnerDoor",
		Size = size,
		CFrame = houseCf * CFrame.new(offset),
		Color = Color3.fromRGB(255, 90, 90),
		Transparency = 0.8,
		CastShadow = false,
		CanQuery = false,
		-- 컴퓨터 이웃은 서버에서 움직여서 자기 집 문에 막혔음 → 그 집은 서버에서 열어 둠 (플레이어를 막는 건 각자 화면)
		CanCollide = typeof(plot.owner) == "Instance",
	})
	door:SetAttribute("OwnerUserId", if plot.owner then plot.owner.UserId else 0)
	CollectionService:AddTag(door, "OwnerDoor")
	door.Touched:Connect(function(hit)
		-- 닿은 게 누구의 캐릭터(또는 타고 있는 탈것)인지
		local model = hit:FindFirstAncestorOfClass("Model")
		local player: Player? = nil
		while model and not player do
			player = Players:GetPlayerFromCharacter(model)
			model = model:FindFirstAncestorOfClass("Model")
		end
		if not player or player == plot.owner then
			return
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			return
		end
		if door.CFrame:PointToObjectSpace(root.Position).Z < 0 then
			enteringAt[player] = os.clock() -- 밖에서 들어오는 중
			return
		end
		if os.clock() - (enteringAt[player] or -math.huge) < 1.5 then
			return -- 방금 들어오면서 스친 것
		end
		if os.clock() - (ownerOnlyAt[player] or -math.huge) < 2 then
			return -- 계속 비비고 있어도 알림이 도배되지 않게
		end
		ownerOnlyAt[player] = os.clock()
		notify(player, "🔒 여기로 나가는 건 집주인만 가능해요!", "fail")
	end)
	door.Parent = parent
end

local function buildBuilding(parent: Instance, plot: PlotService.Plot, stageNumber: number)
	local stage = HouseStages.get(stageNumber)
	local w, d = stage.width, stage.depth
	local fh = stage.floorHeight
	local h = HouseStages.totalHeight(stage)
	local houseCf = HouseStages.houseCFrame(plot.cframe, stageNumber)
	local t = WALL_THICKNESS

	-- 바닥
	makePart({
		Name = "HouseFloor",
		Size = Vector3.new(w, 0.1, d),
		CFrame = houseCf * CFrame.new(0, 0.05, 0),
		Color = Color3.fromRGB(205, 170, 125),
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = parent,
	})

	-- 출입문: 넓고 높게 (탈것을 타고도 모든 집에 편하게 드나들 수 있게)
	local DOOR_WIDTH = math.min(10, w - 6)
	local DOOR_HEIGHT = math.min(9.5, fh - 0.5)

	-- 창문 크기·위치 (층마다)
	local big = stage.windows == "big"
	local winW = if big then math.min(8, w / 4) else 4
	local winH = if big then fh * 0.55 else 4
	local winBottom = if big then 1.6 else 2.6
	local front: { Opening } = { { u = 0, yb = 0, w = DOOR_WIDTH, h = DOOR_HEIGHT, glass = false } }
	local back: { Opening } = {}
	local left: { Opening } = {}
	local right: { Opening } = {}
	local ix, iz = w / 2 - t / 2, d / 2 - t / 2
	local exits: { [number]: HouseRooms.Door } = {}
	local exitHeight = math.min(DOOR_HEIGHT, fh - 1.6)
	for floor = 1, stage.floors do
		local yb = (floor - 1) * fh + winBottom
		local hh = math.min(winH, fh - winBottom - 1)
		-- 창문이 안쪽 벽에 걸리지 않게, 안쪽 벽이 닿는 자리를 모음
		local bf: { { number } }, bb: { { number } }, bl: { { number } }, br: { { number } } = {}, {}, {}, {}
		for _, inner in ipairs(HouseRooms.walls(stage, floor)) do
			local limit = if inner.axis == "x" then iz else ix
			local range = { inner.at - 0.3, inner.at + 0.3 }
			if inner.from <= -limit + 0.05 then
				table.insert(if inner.axis == "x" then bf else bl, range)
			end
			if inner.to >= limit - 0.05 then
				table.insert(if inner.axis == "x" then bb else br, range)
			end
		end
		if floor == 1 then
			table.insert(bf, { -DOOR_WIDTH / 2 - 0.6, DOOR_WIDTH / 2 + 0.6 })
		else
			local exit = HouseRooms.upperExit(stage, floor)
			exits[floor] = exit
			table.insert(front, { u = exit.center, yb = (floor - 1) * fh, w = exit.width, h = exitHeight, glass = false })
			table.insert(bf, { exit.center - exit.width / 2 - 0.6, exit.center + exit.width / 2 + 0.6 })
		end
		if floor < stage.floors then
			-- 올라가는 계단에 가려지는 자리
			local side = HouseRooms.stairSide(floor)
			table.insert(if side < 0 then bl else br, { HouseRooms.stairStart(stage), iz })
			table.insert(bb, if side < 0 then { -ix, -ix + STAIR_WIDTH } else { ix - STAIR_WIDTH, ix })
		end
		addWindows(front, ix, bf, winW, yb, hh)
		addWindows(back, ix, bb, winW, yb, hh)
		addWindows(left, iz, bl, winW, yb, hh)
		addWindows(right, iz, br, winW, yb, hh)
	end
	openWall(parent, houseCf, stage, "front", w, d, h, front)
	openWall(parent, houseCf, stage, "back", w, d, h, back)
	openWall(parent, houseCf, stage, "left", w, d, h, left)
	openWall(parent, houseCf, stage, "right", w, d, h, right)

	-- 문틀 + 모서리 기둥
	trim(parent, houseCf, stage, Vector3.new(0.6, DOOR_HEIGHT, t + 0.4), Vector3.new(-DOOR_WIDTH / 2 - 0.3, DOOR_HEIGHT / 2, -d / 2))
	trim(parent, houseCf, stage, Vector3.new(0.6, DOOR_HEIGHT, t + 0.4), Vector3.new(DOOR_WIDTH / 2 + 0.3, DOOR_HEIGHT / 2, -d / 2))
	trim(parent, houseCf, stage, Vector3.new(DOOR_WIDTH + 1.2, 0.6, t + 0.4), Vector3.new(0, DOOR_HEIGHT + 0.3, -d / 2))
	for floor, exit in pairs(exits) do
		local bottom = (floor - 1) * fh
		for _, sx in ipairs({ -1, 1 }) do
			trim(parent, houseCf, stage, Vector3.new(0.5, exitHeight, t + 0.4), Vector3.new(exit.center + sx * (exit.width / 2 + 0.25), bottom + exitHeight / 2, -d / 2))
		end
		trim(parent, houseCf, stage, Vector3.new(exit.width + 1, 0.5, t + 0.4), Vector3.new(exit.center, bottom + exitHeight + 0.25, -d / 2))
		ownerDoor(parent, plot, houseCf, Vector3.new(exit.width, exitHeight, 0.6), Vector3.new(exit.center, bottom + exitHeight / 2, -d / 2))
	end
	for _, cx in ipairs({ -1, 1 }) do
		for _, cz in ipairs({ -1, 1 }) do
			trim(parent, houseCf, stage, Vector3.new(1.4, h, 1.4), Vector3.new(cx * w / 2, h / 2, cz * d / 2))
		end
	end

	-- 위층 바닥·계단 + 방 나누기
	for floor = 1, stage.floors do
		if floor >= 2 then
			upperFloor(parent, houseCf, stage, w, d, floor)
		end
		innerWalls(parent, houseCf, stage, floor)
	end

	-- 지붕
	roof(parent, houseCf, stage, w, d, h)
	if HouseStages.hasExtra(stage, "towers") then
		towers(parent, houseCf, stage, w, d, h)
	end
	seasonDecor(parent, houseCf, stage, w, d, h)

	-- 굴뚝
	if HouseStages.hasExtra(stage, "chimney") then
		-- 집이 클수록 지붕도 높아서, 굴뚝이 지붕 위로 나오게 높이를 맞춤
		local chimneyHeight = math.max(7, d * 0.15 + 4)
		makePart({
			Name = "Chimney",
			Size = Vector3.new(2.5, chimneyHeight, 2.5),
			CFrame = houseCf * CFrame.new(w / 2 - 6, h + chimneyHeight / 2, d / 4),
			Color = Color3.fromRGB(150, 70, 55),
			Material = Enum.Material.Brick,
			Parent = parent,
		})
	end

	-- 위층 출구 앞 발판(발코니) + 땅에서 올라오는 사다리. 2층 사다리는 오른쪽, 3층 사다리는 왼쪽
	-- 난간은 출구 앞과 사다리 앞만 비워둠
	for floor, exit in pairs(exits) do
		local top = (floor - 1) * fh
		local side = if floor % 2 == 0 then 1 else -1
		local ladderX = side * (if HouseStages.hasExtra(stage, "pillars") then 11 else 8) -- 현관 지붕에 안 걸리게
		local x0 = if side > 0 then exit.center - 6 else ladderX - 1.5
		local x1 = if side > 0 then ladderX + 1.5 else exit.center + 6
		makePart({
			Name = "Balcony",
			Size = Vector3.new(x1 - x0, 0.6, 4),
			CFrame = houseCf * CFrame.new((x0 + x1) / 2, top - 0.3, -d / 2 - 2),
			Color = stage.trimColor,
			Material = Enum.Material.Concrete,
			Parent = parent,
		})

		local function rail(from: number, to: number)
			if to - from < 0.8 then
				return
			end
			trim(parent, houseCf, stage, Vector3.new(to - from, 0.3, 0.4), Vector3.new((from + to) / 2, top + 2.3, -d / 2 - 3.8))
			makePart({
				Name = "BalconyGlass",
				Size = Vector3.new(to - from, 2.2, 0.2),
				CFrame = houseCf * CFrame.new((from + to) / 2, top + 1.1, -d / 2 - 3.8),
				Color = Color3.fromRGB(170, 215, 245),
				Material = Enum.Material.Glass,
				Transparency = 0.5,
				Parent = parent,
			})
		end
		local gaps = {
			{ exit.center - exit.width / 2, exit.center + exit.width / 2 },
			{ ladderX - 1.5, ladderX + 1.5 },
		}
		if side < 0 then
			gaps[1], gaps[2] = gaps[2], gaps[1]
		end
		rail(x0, gaps[1][1])
		rail(gaps[1][2], gaps[2][1])
		rail(gaps[2][2], x1)

		-- TrussPart 는 로블록스가 알아서 사다리처럼 타고 오르게 해줌 (크기는 2의 배수여야 함)
		local ladderHeight = math.ceil(top / 2) * 2
		local ladder = Instance.new("TrussPart")
		ladder.Name = "Ladder"
		ladder.Anchored = true
		ladder.Size = Vector3.new(2, ladderHeight, 2)
		ladder.CFrame = houseCf * CFrame.new(ladderX, top - ladderHeight / 2, -d / 2 - 5)
		ladder.Color = stage.trimColor
		ladder.Parent = parent
	end

	-- 현관 기둥 + 지붕
	if HouseStages.hasExtra(stage, "pillars") then
		local pillarHeight = if stage.floors >= 2 then fh - 1.4 else fh -- 2층 발판 바로 밑에 오게
		for _, x in ipairs({ -DOOR_WIDTH / 2 - 2, DOOR_WIDTH / 2 + 2 }) do
			makePart({
				Name = "Pillar",
				Size = Vector3.new(1.6, pillarHeight, 1.6),
				CFrame = houseCf * CFrame.new(x, pillarHeight / 2, -d / 2 - 4.5),
				Color = Color3.fromRGB(250, 250, 245),
				Material = Enum.Material.Marble,
				Parent = parent,
			})
		end
		makePart({
			Name = "Porch",
			Size = Vector3.new(DOOR_WIDTH + 8, 0.8, 6),
			CFrame = houseCf * CFrame.new(0, pillarHeight + 0.4, -d / 2 - 3),
			Color = stage.trimColor,
			Parent = parent,
		})
	end

	-- 현관 조명
	if HouseStages.hasExtra(stage, "lights") then
		for _, x in ipairs({ -DOOR_WIDTH / 2 - 1.2, DOOR_WIDTH / 2 + 1.2 }) do
			local lamp = makePart({
				Name = "PorchLight",
				Size = Vector3.new(0.6, 0.9, 0.6),
				CFrame = houseCf * CFrame.new(x, DOOR_HEIGHT - 1, -d / 2 - 0.8),
				Color = Color3.fromRGB(255, 225, 160),
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = parent,
			})
			local light = Instance.new("PointLight")
			light.Range = 14
			light.Brightness = 1
			light.Color = Color3.fromRGB(255, 220, 160)
			light.Parent = lamp
		end
	end
end

local function getLook(player: Player): { [string]: any }?
	local data = DataService.get(player)
	if not data then
		return nil
	end
	if type(data.HouseLook) ~= "table" then
		data.HouseLook = { wall = "", roof = "", floor = "", stickers = {} }
	end
	data.HouseLook.stickers = data.HouseLook.stickers or {}
	return data.HouseLook
end

local function paint(part: BasePart, option: HouseSkins.ColorOption?)
	if option and option.id ~= "" then
		part.Color = option.color
		if option.material then
			part.Material = option.material
		end
	end
end

-- 스티커 하나: 벽에 붙은 얇은 투명 판 + 이모지
local function buildSticker(parent: Instance, plot: PlotService.Plot, entry: { [string]: any })
	local sticker = HouseSkins.findSticker(entry.id)
	if not sticker or type(entry.p) ~= "table" or type(entry.n) ~= "table" then
		return
	end
	local localPos = Vector3.new(entry.p[1], entry.p[2], entry.p[3])
	local localNormal = Vector3.new(entry.n[1], entry.n[2], entry.n[3])
	if localNormal.Magnitude < 0.5 then
		return
	end
	local position = plot.cframe:PointToWorldSpace(localPos)
	local normal = plot.cframe:VectorToWorldSpace(localNormal).Unit
	local up = if math.abs(normal.Y) > 0.9 then Vector3.new(0, 0, 1) else Vector3.new(0, 1, 0)

	local part = makePart({
		Name = "Sticker",
		Size = Vector3.new(4, 4, 0.05),
		-- 앞면(-Z 로컬)이 벽 바깥(normal)을 보도록
		CFrame = CFrame.lookAt(position + normal * 0.06, position + normal * 2, up),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = parent,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(100, 100)
	gui.LightInfluence = 0.3
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Text = sticker.emoji
	label.Parent = gui
end

-- 저장된 꾸미기(색·스티커)를 지어진 건물에 입힘
applyLook = function(folder: Instance, plot: PlotService.Plot)
	local look = plot.owner and getLook(plot.owner)
	if not look then
		return
	end
	local wallOption = HouseSkins.findOption("wall", look.wall or "")
	local roofOption = HouseSkins.findOption("roof", look.roof or "")
	local floorOption = HouseSkins.findOption("floor", look.floor or "")
	for _, part in ipairs(folder:GetChildren()) do
		if part:IsA("BasePart") then
			if part.Name == "Wall" or part.Name == "Tower" then
				paint(part, wallOption)
			elseif part.Name == "Roof" then
				paint(part, roofOption)
			elseif part.Name == "HouseFloor" or part.Name == "UpperFloor" then
				paint(part, floorOption)
			end
		end
	end
	for _, entry in ipairs(look.stickers) do
		buildSticker(folder, plot, entry)
	end
end

local function getStage(plot: PlotService.Plot): number
	local owner = plot.owner
	local data = owner and DataService.get(owner)
	return if data then math.clamp(data.HouseStage or 0, 0, HouseStages.MAX) else 0
end

local function updateSign(plot: PlotService.Plot)
	local stageNumber = getStage(plot)
	local stage = HouseStages.get(stageNumber)
	local label = plot.model:FindFirstChild("OwnerLabel", true) :: TextLabel?
	if label and plot.owner then
		label.Text = string.format("%s의 %s\n(%d단계)", plot.owner.DisplayName, stage.name, stageNumber + 1)
	end

	local sign = plot.model:FindFirstChild("Sign")
	local prompt = sign and sign:FindFirstChild("UpgradePrompt") :: ProximityPrompt?
	if prompt then
		if stageNumber >= HouseStages.MAX then
			prompt.ObjectText = "최대 단계예요"
			plot.model:SetAttribute("MaxStage", true)
		else
			local nextStage = HouseStages.get(stageNumber + 1)
			prompt.ObjectText = string.format("→ %d단계 %s · %s %s", stageNumber + 2, nextStage.name, Util.formatNumber(nextStage.price), Config.CURRENCY_NAME)
			plot.model:SetAttribute("MaxStage", nil)
		end
	end
	plot.model:SetAttribute("HouseStage", stageNumber)
end

-- 집터의 건물을 현재 단계에 맞게 다시 지음
function HouseService.build(plot: PlotService.Plot)
	local old = plot.model:FindFirstChild("House")
	if old then
		old:Destroy()
	end
	if not plot.owner then
		updateSign(plot)
		return
	end

	local stageNumber = getStage(plot)
	local folder = Instance.new("Model")
	folder.Name = "House"
	buildBuilding(folder, plot, stageNumber)
	applyLook(folder, plot)
	if HouseStages.has(stageNumber, "dog") then
		-- 경비견 집 (마당 구석)
		local half = Config.PLOT_SIZE / 2
		buildDogHouse(folder, plot.cframe * CFrame.new(half - 6, 0, -half + 6) * CFrame.Angles(0, math.pi, 0))
	end
	folder.Parent = plot.model

	updateSign(plot)
	for _, handler in ipairs(stageChangedHandlers) do
		task.spawn(handler, plot, stageNumber)
	end
end

function HouseService.clear(plot: PlotService.Plot)
	local old = plot.model:FindFirstChild("House")
	if old then
		old:Destroy()
	end
	plot.model:SetAttribute("HouseStage", nil)
	plot.model:SetAttribute("MaxStage", nil)
	for _, handler in ipairs(stageChangedHandlers) do
		task.spawn(handler, plot, -1)
	end
end

function HouseService.getStage(plot: PlotService.Plot): number
	return getStage(plot)
end

-- 집 단계가 바뀔 때 (지어질 때 / 치워질 때 = -1)
function HouseService.onStageChanged(handler: (plot: PlotService.Plot, stage: number) -> ())
	table.insert(stageChangedHandlers, handler)
end

local function upgrade(player: Player, plot: PlotService.Plot)
	if plot.owner ~= player then
		return
	end
	local data = DataService.get(player)
	if not data then
		return
	end
	local current = getStage(plot)
	if current >= HouseStages.MAX then
		notify(player, "이미 최고 단계 집이에요!", "info")
		return
	end
	local nextNumber = current + 1
	local nextStage = HouseStages.get(nextNumber)
	if not DataService.trySpend(player, nextStage.price) then
		local money = player:GetAttribute("Money") or 0
		notify(player, string.format("%s이(가) %s 부족해요", Config.CURRENCY_NAME, Util.formatNumber(nextStage.price - money)), "fail")
		return
	end

	data.HouseStage = nextNumber
	player:SetAttribute("HouseStage", nextNumber)
	local look = getLook(player)
	local hadStickers = look ~= nil and #look.stickers > 0
	if look then
		look.stickers = {} -- 벽 위치가 바뀌어서 스티커는 떼어냄
	end
	HouseService.build(plot)
	FurnitureService.refitFloors(plot, HouseStages.get(current).floorHeight, nextStage.floorHeight)
	if hadStickers then
		notify(player, "집이 커져서 스티커가 떼어졌어요. 🎨 꾸미기에서 다시 붙여주세요", "info")
	end
	local xp = HouseStages.upgradeXp(nextNumber)
	local levels = DataService.addXp(player, xp)
	notify(player, string.format("🏠 %s(으)로 확장했어요! (+%s XP)", nextStage.name, Util.formatNumber(xp)), "level")
	if levels > 0 then
		notify(player, string.format("레벨 업! Lv.%s", tostring(player:GetAttribute("Level"))), "level")
	end

	-- 새로 생긴 경비 안내
	local before = HouseStages.get(current).security
	for _, security in ipairs(nextStage.security) do
		if not table.find(before, security) then
			notify(player, string.format("%s 설치됨!", HouseStages.SECURITY_NAMES[security]), "success")
		end
	end
end

local lastDecorate: { [Player]: number } = {}
Players.PlayerRemoving:Connect(function(player)
	lastDecorate[player] = nil
end)

local function onDecorate(player: Player, action: any, a: any, b: any, c: any)
	-- 한 번 꾸밀 때마다 집을 다시 짓기 때문에, 요청을 마구 보내서 서버를 느리게 만들지 못하게
	if os.clock() - (lastDecorate[player] or -math.huge) < 0.2 then
		return
	end
	lastDecorate[player] = os.clock()
	local plot = PlotService.getPlotOf(player)
	local look = getLook(player)
	if not plot or not look or type(action) ~= "string" then
		return
	end
	if getStage(plot) < HouseSkins.MIN_STAGE then
		notify(player, "꾸미기는 오두막부터 할 수 있어요. 먼저 집을 확장하세요!", "fail")
		return
	end

	if action == "color" then
		-- a = "wall" | "roof" | "floor", b = 옵션 id
		if type(a) ~= "string" or type(b) ~= "string" then
			return
		end
		local option = HouseSkins.findOption(a, b)
		if not option then
			return
		end
		if not HouseSkins.canUse(player, option.pass) then
			notify(player, "🔒 게임패스가 필요한 스킨이에요 (🛒 상점)", "fail")
			return
		end
		look[a] = b
		HouseService.build(plot)
	elseif action == "sticker" then
		-- a = 스티커 id, b = 붙일 벽 파트, c = { 위치, 바깥 방향 }
		if type(a) ~= "string" or typeof(b) ~= "Instance" or type(c) ~= "table" then
			return
		end
		local sticker = HouseSkins.findSticker(a)
		local position, normal = c[1], c[2]
		if not sticker or typeof(position) ~= "Vector3" or typeof(normal) ~= "Vector3" then
			return
		end
		if not HouseSkins.canUse(player, sticker.pass) then
			notify(player, "🔒 게임패스가 필요한 스티커예요 (🛒 상점)", "fail")
			return
		end
		local house = plot.model:FindFirstChild("House")
		if not house or not b:IsA("BasePart") or b.Name ~= "Wall" or not b:IsDescendantOf(house) then
			notify(player, "내 집 벽에만 붙일 수 있어요", "fail")
			return
		end
		-- 그 벽 근처가 맞는지 (조작 방지)
		local localHit = b.CFrame:PointToObjectSpace(position)
		local halfSize = b.Size / 2 + Vector3.new(1, 1, 1)
		-- (<= 로 검사: 이상한 숫자(NaN)는 무조건 false 라서 걸러짐. 저장되면 저장이 통째로 실패함)
		if not (math.abs(localHit.X) <= halfSize.X and math.abs(localHit.Y) <= halfSize.Y and math.abs(localHit.Z) <= halfSize.Z) then
			return
		end
		if not (normal.Magnitude >= 0.5 and normal.Magnitude <= 2) then
			return
		end
		if #look.stickers >= HouseSkins.MAX_STICKERS then
			notify(player, string.format("스티커는 %d개까지 붙일 수 있어요", HouseSkins.MAX_STICKERS), "fail")
			return
		end
		local p = plot.cframe:PointToObjectSpace(position)
		local n = plot.cframe:VectorToObjectSpace(normal.Unit)
		local round = function(v: number): number
			return math.floor(v * 100 + 0.5) / 100
		end
		table.insert(look.stickers, {
			id = a,
			p = { round(p.X), round(p.Y), round(p.Z) },
			n = { round(n.X), round(n.Y), round(n.Z) },
		})
		HouseService.build(plot)
	elseif action == "undoSticker" then
		if #look.stickers > 0 then
			table.remove(look.stickers)
			HouseService.build(plot)
		end
	elseif action == "clearStickers" then
		look.stickers = {}
		HouseService.build(plot)
	end
end

function HouseService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), decorateRemote: RemoteEvent)
	notify = notifyFn
	decorateRemote.OnServerEvent:Connect(onDecorate)

	-- 계절이 바뀌면 지붕 눈·전구도 바뀌게 다시 지음
	Workspace:GetAttributeChangedSignal("Season"):Connect(function()
		for _, plot in ipairs(PlotService.getAll()) do
			if plot.owner and plot.model:FindFirstChild("House") then
				HouseService.build(plot)
			end
		end
	end)

	for _, plot in ipairs(PlotService.getAll()) do
		local sign = plot.model:FindFirstChild("Sign")
		if sign then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "UpgradePrompt"
			prompt.ActionText = "집 확장"
			prompt.ObjectText = ""
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.HoldDuration = 1
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt:SetAttribute("Role", "upgrade")
			prompt.Parent = sign
			prompt.Triggered:Connect(function(player)
				upgrade(player, plot)
			end)
		end
	end
end

return HouseService
