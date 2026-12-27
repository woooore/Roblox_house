--[[
	NeighborService: 🤖 컴퓨터가 움직이는 이웃 "심술쟁이 이웃". 혼자 들어온 사람도 훔치고 숨고 도망칠 수 있게 함.

	- 빈 집터 하나에 15단계 집을 짓고 가구를 놓아둠. 진짜 플레이어처럼 걸어다니는 몸이 있음
	- 하는 일:
	  · 평소: 집 안(1~3층)과 마당을 돌아다니고, 가끔 가구를 조사함
	  · 외출: 1~2분마다 마을로 산책을 나감 → 이때가 훔치기 좋은 기회
	  · 알림벨: 누가 집에 들어오면 조금 뒤 확인하러 옴 (외출 중이면 돌아옴)
	  · 추격: 도둑이 눈에 보이면 쫓아가고, 몸에 닿으면 잡음 (잡는 판정은 IntrusionService 가 진짜 집주인과 똑같이 함)
	  · 수색: 도둑을 놓치면 근처 숨을 곳을 두 군데까지 조사하고 포기함
	- 도둑보다 살짝 느려서 빈손이면 도망칠 수 있고, 무거운 가구를 들면 잡힘 (Config.NEIGHBOR_CHASE_RATE)
	- 훔쳐 간 가구는 시간이 지나면 다시 채워짐 (비쌀수록 오래 걸림)
	- 집터가 모자라면(12명이 다 차면) 이사를 가고, 자리가 나면 돌아옴
	- 가짜 집주인은 진짜 Player 가 아니라 Player 처럼 생긴 표 (저장 안 됨)
	- 끄기: Config.NEIGHBOR = false
]]

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)
local DataService = require(script.Parent.DataService)
local FurnitureService = require(script.Parent.FurnitureService)
local HideService = require(script.Parent.HideService)
local HouseService = require(script.Parent.HouseService)
local IntrusionService = require(script.Parent.IntrusionService)
local PlotService = require(script.Parent.PlotService)

local NeighborService = {}

local USER_ID = -9999 -- Studio 가짜 플레이어 번호(-1, -2 …)와 안 겹치게
local PLOT_INDEX = 2 -- 비어 있으면 여기 (첫 번째로 들어온 사람의 옆집)
local STAGE = 14 -- 15단계 집 (0부터 셈). 가구 자리가 이 집 크기에 맞춰져 있음

local TICK = 0.1
local SIGHT = 45 -- 이 거리 안에서 앞에 보이면 알아챔
local HEAR = 9 -- 이 거리 안이면 등 뒤에 있어도 알아챔
local LEASH = 75 -- 훔친 가구를 든 도둑을 집에서 이만큼까지 쫓아감
local WALK_SPEED = 9
local HURRY_SPEED = 15 -- 알림벨을 듣고 올 때

-- { 가구 id, 층, x, z, 회전(도) } — 집 건물 가운데 기준 (앞 = -z)
local INSIDE = {
	{ "wardrobe", 1, -20.5, -14, 180 },
	{ "sofa", 1, -13, -13.5, 180 },
	{ "fridge", 1, 21, -14, 180 },
	{ "table", 1, 15.5, -9, 0 },
	{ "crate", 1, 9.8, -13.5, 0 },
	{ "bed", 1, 19, 11.5, 0 },
	{ "wardrobe_white", 1, 8, 14.3, 0 },
	{ "tv", 1, 13, 14.5, 0 },
	{ "bed_king", 1, -10, 11.5, 0 },
	{ "safe", 1, 0, 14, 0 },
	{ "wardrobe", 2, -8, 14.3, 0 },
	{ "arcade", 2, 0.5, 14, 0 },
	{ "trophy", 2, 15, 13.5, 0 },
	{ "piano", 2, 14, -11, 0 },
	{ "bookshelf", 2, -8.5, -14.8, 180 },
	{ "bed_canopy", 3, -16, 11.5, 0 },
	{ "wardrobe_big", 3, 0, 14.3, 0 },
	{ "massage_chair", 3, -16, -13.5, 180 },
	{ "jukebox", 3, 8, 13.5, 0 },
	{ "hot_tub_small", 3, -16, -5.5, 0 },
}

-- { 가구 id, x, z, 회전(도) } — 집터 가운데 기준 (앞마당: z 가 -30 ~ -6)
local YARD = {
	{ "pool", -20, -23, 0 },
	{ "kids_pool", 14, -23, 0 },
	{ "wardrobe", 18, -9, 0 },
	{ "garden_tree", -25, -12, 0 },
	{ "hedge", -17, -15, 0 },
}

-- 산책하러 가는 곳 (x, z): 길, 트리 광장 옆, 판매소 앞
local TOWN = {
	Vector3.new(0, 3, -70),
	Vector3.new(0, 3, 70),
	Vector3.new(-90, 3, -70),
	Vector3.new(90, 3, -70),
	Vector3.new(-150, 3, 0),
	Vector3.new(150, 3, 0),
	Vector3.new(-106, 3, 24),
	Vector3.new(106, 3, 21),
}

type Body = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	face: TextLabel, -- 머리 위 ❗ ❓ 표시
	tracks: { [string]: AnimationTrack },
	playing: string?,
}

-- 가구 한 자리. 훔쳐 가면 missingAt 부터 시간을 재서 다시 채움
type Slot = {
	entry: { [string]: any },
	item: FurnitureService.Item,
	missingAt: number?,
}

local neighbor: any = nil
local plot: PlotService.Plot? = nil
local body: Body? = nil
local slots: { Slot } = {}
local ghosts: { [FurnitureService.Item]: boolean } = {} -- 자리를 새 가구로 채운 뒤에 되찾은 옛 가구 (돌아오면 치움)
local notify: (player: Player, message: string, kind: string?) -> () = function() end

function NeighborService.isNeighbor(player: any): boolean
	return neighbor ~= nil and player == neighbor
end

local function randomBetween(low: number, high: number): number
	return low + math.random() * (high - low)
end

----------------------------------------------------------------
-- 몸 만들기
----------------------------------------------------------------

local ANIMATIONS = { -- 로블록스 기본 동작
	idle = "rbxassetid://507766388",
	walk = "rbxassetid://507777826",
	run = "rbxassetid://507767714",
}

-- 머리에 붙이는 장식 (밀짚모자, 콧수염, 눈썹)
local function attach(head: BasePart, size: Vector3, offset: CFrame, color: Color3, shape: Enum.PartType?)
	local part = Instance.new("Part")
	part.Name = "Deco"
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.Color = color
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CFrame = head.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = part
	weld.Parent = part
	part.Parent = head
end

local function createModel(): Model?
	local skin = Color3.fromRGB(234, 184, 146)
	local shirt = Color3.fromRGB(200, 70, 60)
	local pants = Color3.fromRGB(45, 65, 120)
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = skin
	description.LeftArmColor = skin
	description.RightArmColor = skin
	description.TorsoColor = shirt
	description.LeftLegColor = pants
	description.RightLegColor = pants

	local ok, result = pcall(function()
		return (Players :: any):CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
	end)
	if not ok then
		ok, result = pcall(function()
			return (Players :: any):CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
		end)
	end
	if not ok then
		warn("[NeighborService] 이웃 몸을 못 만들었어요 (잠시 뒤 다시 시도):", result)
		return nil
	end
	return result
end

local function removeBody()
	local old = body
	body = nil
	if neighbor then
		neighbor.Character = nil
	end
	if old then
		old.model:Destroy()
	end
end

-- 집 현관 앞에 몸을 만듦. 못 만들면 false
local function spawnBody(): boolean
	local home = plot
	local model = createModel() -- 여기서 잠깐 기다릴 수 있음
	if not model then
		return false
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	local head = model:FindFirstChild("Head") :: BasePart?
	if not home or plot ~= home or not humanoid or not root or not head then
		model:Destroy()
		return false
	end
	model.Name = "Neighbor"
	model.PrimaryPart = root
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end

	-- 안 쓰러지고, 의자에 안 앉게
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	for _, state in ipairs({ Enum.HumanoidStateType.Seated, Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll }) do
		humanoid:SetStateEnabled(state, false)
	end

	local straw = Color3.fromRGB(230, 200, 120)
	local dark = Color3.fromRGB(70, 45, 30)
	local top = head.Size.Y / 2
	local front = -head.Size.Z / 2
	local upright = CFrame.Angles(0, 0, math.pi / 2) -- 원기둥 세우기
	attach(head, Vector3.new(0.15, 2.6, 2.6), CFrame.new(0, top - 0.1, 0) * upright, straw, Enum.PartType.Cylinder)
	attach(head, Vector3.new(0.6, 1.4, 1.4), CFrame.new(0, top + 0.25, 0) * upright, straw, Enum.PartType.Cylinder)
	attach(head, Vector3.new(0.18, 1.45, 1.45), CFrame.new(0, top + 0.08, 0) * upright, Color3.fromRGB(180, 50, 45), Enum.PartType.Cylinder)
	attach(head, Vector3.new(0.7, 0.16, 0.12), CFrame.new(0, -0.1, front), dark)
	attach(head, Vector3.new(0.35, 0.1, 0.1), CFrame.new(-0.22, 0.32, front) * CFrame.Angles(0, 0, math.rad(20)), dark)
	attach(head, Vector3.new(0.35, 0.1, 0.1), CFrame.new(0.22, 0.32, front) * CFrame.Angles(0, 0, math.rad(-20)), dark)

	-- 머리 위 이름 + 상태 표시
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(190, 64)
	gui.StudsOffset = Vector3.new(0, 3.4, 0)
	gui.MaxDistance = 90
	gui.Parent = head
	local function label(height: number, y: number, text: string): TextLabel
		local result = Instance.new("TextLabel")
		result.Size = UDim2.fromScale(1, height)
		result.Position = UDim2.fromScale(0, y)
		result.BackgroundTransparency = 1
		result.Font = Enum.Font.GothamBold
		result.TextScaled = true
		result.TextStrokeTransparency = 0.3
		result.TextColor3 = Color3.new(1, 1, 1)
		result.Text = text
		result.Parent = gui
		return result
	end
	local face = label(0.6, 0, "")
	label(0.38, 0.62, neighbor.DisplayName)

	model:PivotTo(PlotService.getSpawnCFrame(home))
	model.Parent = Workspace
	pcall(function()
		root:SetNetworkOwner(nil) -- 옆에 온 플레이어 컴퓨터가 아니라 서버가 움직이게
	end)

	local tracks: { [string]: AnimationTrack } = {}
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	for name, id in pairs(ANIMATIONS) do
		local animation = Instance.new("Animation")
		animation.AnimationId = id
		local ok, track = pcall(function()
			return (animator :: Animator):LoadAnimation(animation)
		end)
		if ok then
			track.Looped = true
			track.Priority = Enum.AnimationPriority.Core
			tracks[name] = track
		end
	end

	body = { model = model, humanoid = humanoid, root = root, face = face, tracks = tracks, playing = nil }
	neighbor.Character = model -- 이제부터 IntrusionService 가 진짜 집주인처럼 "닿으면 잡힘"을 판정함
	return true
end

local function animate(me: Body)
	local velocity = me.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local speed = velocity.Magnitude
	local name = if speed < 0.7 then "idle" elseif speed < 11 then "walk" else "run"
	if me.playing ~= name then
		for other, track in pairs(me.tracks) do
			if other == name then
				track:Play(0.2)
			else
				track:Stop(0.2)
			end
		end
		me.playing = name
	end
	local track = me.tracks[name]
	if track and name ~= "idle" then
		track:AdjustSpeed(speed / (if name == "walk" then 9 else 16))
	end
end

----------------------------------------------------------------
-- 길찾기
----------------------------------------------------------------

local route: { PathWaypoint } = {}
local routeIndex = 1
local plannedAt = 0
local progressPos = Vector3.zero
local progressAt = 0
local stuckCount = 0

local function stopWalking(me: Body)
	route = {}
	routeIndex = 1
	me.humanoid:MoveTo(me.root.Position)
end

-- 목적지까지 길을 계산. 못 가는 곳이면 false (계산하는 동안 잠깐 기다릴 수 있음)
local function plan(me: Body, goal: Vector3): boolean
	local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
	local ok = pcall(function()
		path:ComputeAsync(me.root.Position, goal)
	end)
	plannedAt = os.clock()
	if not ok or path.Status ~= Enum.PathStatus.Success or body ~= me then
		return false
	end
	route = path:GetWaypoints()
	routeIndex = 2 -- 1번은 지금 서 있는 자리
	return true
end

-- 끼어 있으면 뛰어 보고, 계속 끼면 현관 앞으로 옮김. 끼었으면 true
local function checkStuck(me: Body): boolean
	local now = os.clock()
	if (me.root.Position - progressPos).Magnitude > 1.5 then
		progressPos = me.root.Position
		progressAt = now
		return false
	end
	if now - progressAt < 1.5 then
		return false
	end
	progressAt = now
	stuckCount += 1
	me.humanoid.Jump = true
	if stuckCount >= 5 and plot then
		stuckCount = 0
		me.model:PivotTo(PlotService.getSpawnCFrame(plot))
	end
	return true
end

-- 길을 따라 한 걸음. "arrived" 도착 | "moving" 가는 중 | "stuck" 끼어서 길을 다시 찾아야 함
local function follow(me: Body): string
	while true do
		local waypoint = route[routeIndex]
		if not waypoint then
			stuckCount = 0
			return "arrived"
		end
		local offset = waypoint.Position - me.root.Position
		if Vector3.new(offset.X, 0, offset.Z).Magnitude > 2 or math.abs(offset.Y) > 5 then
			me.humanoid:MoveTo(waypoint.Position)
			break
		end
		routeIndex += 1
		local nextPoint = route[routeIndex]
		if nextPoint and nextPoint.Action == Enum.PathWaypointAction.Jump then
			me.humanoid.Jump = true
		end
	end
	return if checkStuck(me) then "stuck" else "moving"
end

----------------------------------------------------------------
-- 도둑 알아채기
----------------------------------------------------------------

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return (character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- 두 곳 사이에 벽이 없는지. furniture = true 면 가구에 막히는 것도 봄 (곧장 걸어갈 수 있는지)
local function isClear(home: PlotService.Plot, from: Vector3, to: Vector3, furniture: boolean): boolean
	local obstacles: { Instance } = {}
	local house = home.model:FindFirstChild("House")
	if house then
		table.insert(obstacles, house)
	end
	if furniture then
		local folder = Workspace:FindFirstChild("Furniture")
		if folder then
			table.insert(obstacles, folder)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = obstacles
	return Workspace:Raycast(from, to - from, params) == nil
end

local function isConcealed(player: Player): boolean
	return HideService.isHiding(player) or player:GetAttribute("Invisible") == true -- 👻 투명 물약
end

-- alert = true 면 이미 쫓는 중이라 등 뒤도 알아챔
local function canSee(me: Body, home: PlotService.Plot, player: Player, alert: boolean): boolean
	local root = getRoot(player)
	if not root or isConcealed(player) then
		return false
	end
	local offset = root.Position - me.root.Position
	if math.abs(offset.Y) > 6 or offset.Magnitude > SIGHT then
		return false -- 다른 층이거나 너무 멂
	end
	if offset.Magnitude > HEAR and not alert and me.root.CFrame.LookVector:Dot(offset.Unit) < 0.1 then
		return false -- 등 뒤
	end
	return isClear(home, me.root.Position, root.Position, false)
end

-- 우리 집 가구를 들고 도망가는 중인지
local function isCarryingOurs(home: PlotService.Plot, player: Player): boolean
	local item = FurnitureService.getCarried(player)
	local root = getRoot(player)
	return item ~= nil and item.ownerUserId == USER_ID and root ~= nil and (root.Position - home.cframe.Position).Magnitude <= LEASH
end

-- 지금 쫓아야 하는 사람들
local function findThieves(home: PlotService.Plot): { Player }
	local thieves = IntrusionService.getIntruders(home)
	for _, player in ipairs(Players:GetPlayers()) do
		if not table.find(thieves, player) and isCarryingOurs(home, player) then
			table.insert(thieves, player)
		end
	end
	return thieves
end

----------------------------------------------------------------
-- 생각하기
----------------------------------------------------------------

type Errand = { kind: string, goal: Vector3?, item: FurnitureService.Item? } -- kind: "look" | "search"

local target: Player? = nil
local lastSeen = Vector3.zero
local seenAt = 0
local errands: { Errand } = {} -- 하던 일보다 먼저 할 일 (확인하러 가기, 조사하기)
local current: Errand? = nil
local walking = false
local pauseUntil = 0
local alertAt: number? = nil -- 이 시각에 알림벨을 확인하러 감
local away = false -- 마을에 산책 나가 있는지
local townLeft = 0
local tripAt = 0
local warnedAt: { [Player]: number } = {}
local failures = 0 -- 길을 못 찾은 횟수 (연속)

local function resetBrain()
	target = nil
	errands = {}
	current = nil
	walking = false
	alertAt = nil
	away = false
	pauseUntil = 0
	route = {}
	stuckCount = 0
	progressAt = os.clock()
	tripAt = os.clock() + randomBetween(Config.NEIGHBOR_HOME_MIN, Config.NEIGHBOR_HOME_MAX)
end

-- 집 안(가끔 마당)의 아무 곳
local function randomHomePoint(home: PlotService.Plot): Vector3
	local stage = HouseStages.get(STAGE)
	if math.random() < 0.25 then
		local front = HouseStages.houseOffsetZ(STAGE) - stage.depth / 2
		return home.cframe:PointToWorldSpace(Vector3.new(randomBetween(-26, 26), 3, randomBetween(-27, front - 3)))
	end
	local floor = if math.random() < 0.5 then 1 else math.random(1, stage.floors)
	local x = randomBetween(-stage.width / 2 + 4, stage.width / 2 - 4)
	local z = randomBetween(-stage.depth / 2 + 4, stage.depth / 2 - 4)
	return HouseStages.houseCFrame(home.cframe, STAGE):PointToWorldSpace(Vector3.new(x, (floor - 1) * stage.floorHeight + 3, z))
end

-- 현관문 바로 안쪽
local function hallPoint(home: PlotService.Plot): Vector3
	local stage = HouseStages.get(STAGE)
	return HouseStages.houseCFrame(home.cframe, STAGE):PointToWorldSpace(Vector3.new(0, 3, -stage.depth / 2 + 6))
end

-- 숨을 수 있는 우리 가구 중 near 근처(같은 층) 것을 섞어서 줌. near 가 없으면 전부
local function hideSpots(home: PlotService.Plot, near: Vector3?): { FurnitureService.Item }
	local result = {}
	for _, slot in ipairs(slots) do
		local item = slot.item
		if item.def.hideSpot and item.state == "placed" and item.plot == home then
			local offset = if near then item.model:GetPivot().Position - near else Vector3.zero
			if math.abs(offset.Y) < 7 and offset.Magnitude < 30 then
				table.insert(result, item)
			end
		end
	end
	for i = #result, 2, -1 do
		local j = math.random(1, i)
		result[i], result[j] = result[j], result[i]
	end
	return result
end

-- 가구의 네 방향 중 걸어갈 수 있는 옆자리로 길을 잡음
local function planToItem(me: Body, item: FurnitureService.Item): boolean
	local cf = item.model:GetPivot()
	local x, z = item.def.size.X / 2 + 2.5, item.def.size.Z / 2 + 2.5
	local y = 3 - item.def.size.Y / 2
	for _, offset in ipairs({ Vector3.new(0, y, -z), Vector3.new(x, y, 0), Vector3.new(-x, y, 0), Vector3.new(0, y, z) }) do
		if plan(me, cf:PointToWorldSpace(offset)) then
			return true
		end
		if body ~= me then
			return false
		end
	end
	return false
end

-- 도둑을 놓침 → 마지막으로 본 곳에 가서, 근처 숨을 곳을 두 군데까지 조사
local function startSearch(home: PlotService.Plot)
	target = nil
	current = nil
	walking = false
	errands = { { kind = "look", goal = lastSeen } }
	local spots = hideSpots(home, lastSeen)
	for i = 1, math.min(#spots, 2) do
		table.insert(errands, { kind = "search", item = spots[i] })
	end
end

local function chase(me: Body, home: PlotService.Plot, thief: Player)
	local now = os.clock()
	local root = getRoot(thief)
	if not root or not (table.find(IntrusionService.getIntruders(home), thief) or isCarryingOurs(home, thief)) then
		-- 도망쳤거나 이미 잡음
		target = nil
		current = nil
		walking = false
		pauseUntil = now + 1.5
		stopWalking(me)
		return
	end
	if canSee(me, home, thief, true) then
		seenAt = now
		lastSeen = root.Position
	elseif isConcealed(thief) or now - seenAt > 2.5 then
		startSearch(home)
		return
	end

	-- 우리 가구를 들고 있으면 부딪혀서 떨어뜨리고 제자리로 가져다 놓음
	if isCarryingOurs(home, thief) and (root.Position - me.root.Position).Magnitude <= Config.BUMP_DISTANCE then
		local item = FurnitureService.bumpBy(thief, neighbor.DisplayName)
		if item then
			for _, slot in ipairs(slots) do
				if slot.item == item then
					FurnitureService.moveTo(neighbor, item, home, slot.entry)
				end
			end
		end
	end

	me.humanoid.WalkSpeed = Config.levelWalkSpeed(thief:GetAttribute("Level") or 1) * Config.NEIGHBOR_CHASE_RATE
	local offset = root.Position - me.root.Position
	if math.abs(offset.Y) < 4 and offset.Magnitude < 25 and isClear(home, me.root.Position, root.Position, true) then
		route = {}
		me.humanoid:MoveTo(root.Position)
		checkStuck(me)
	else
		if now - plannedAt > 0.7 then
			if not plan(me, root.Position) then
				route = {} -- 걸어서 못 가는 자리 (가구 위 등) → 일단 그쪽으로 다가감
			end
			if body ~= me then
				return
			end
		end
		if #route == 0 then
			me.humanoid:MoveTo(root.Position)
			checkStuck(me)
		elseif follow(me) == "stuck" then
			plannedAt = 0
		end
	end
end

-- 다음에 할 일을 정하고 길을 잡음. 갈 수 없는 곳이면 false
local function startNext(me: Body, home: PlotService.Plot): boolean
	local now = os.clock()
	local errand = table.remove(errands, 1)
	current = errand
	if errand then
		me.humanoid.WalkSpeed = HURRY_SPEED
		if errand.item then
			return errand.item.state == "placed" and errand.item.plot == home and planToItem(me, errand.item)
		end
		return plan(me, errand.goal :: Vector3)
	end

	if not away and now >= tripAt then
		away = true
		townLeft = math.random(2, 3)
	end
	if away then
		if townLeft > 0 then
			townLeft -= 1
			me.humanoid.WalkSpeed = WALK_SPEED + 3
			return plan(me, TOWN[math.random(1, #TOWN)])
		end
		if not plan(me, hallPoint(home)) then
			return false
		end
		away = false
		tripAt = now + randomBetween(Config.NEIGHBOR_HOME_MIN, Config.NEIGHBOR_HOME_MAX)
		return true
	end

	me.humanoid.WalkSpeed = WALK_SPEED
	-- 집을 돌아다니다가 가끔 가구를 하나 조사해 봄
	if math.random() < Config.NEIGHBOR_SEARCH_CHANCE then
		local spots = hideSpots(home, nil)
		if spots[1] then
			current = { kind = "search", item = spots[1] }
			return planToItem(me, spots[1])
		end
	end
	return plan(me, randomHomePoint(home))
end

local function arrive(me: Body)
	local now = os.clock()
	local errand = current
	current = nil
	walking = false
	pauseUntil = now + (if errand then 0.8 else randomBetween(1.5, 4))
	if errand and errand.item and errand.item.state == "placed" then
		-- 들춰냈으면 도둑이 달아날 틈을 조금 줌
		if HideService.searchBy(neighbor, errand.item) then
			errands = {}
			pauseUntil = now + 1
		end
	end
end

local function think(me: Body, home: PlotService.Plot)
	local now = os.clock()

	-- 새 도둑이 눈에 띔
	if now >= pauseUntil and not target then
		for _, thief in ipairs(findThieves(home)) do
			if canSee(me, home, thief, false) then
				target = thief
				lastSeen = (getRoot(thief) :: BasePart).Position
				seenAt = now
				errands = {}
				alertAt = nil
				away = false
				route = {}
				progressAt = now
				if now - (warnedAt[thief] or -math.huge) > 8 then
					warnedAt[thief] = now
					notify(thief, string.format("%s님에게 들켰어요! 도망쳐요! 🏃", neighbor.DisplayName), "fail")
				end
				break
			end
		end
	end

	-- 알림벨을 듣고 확인하러 감
	if alertAt and now >= alertAt and not target then
		alertAt = nil
		if #IntrusionService.getIntruders(home) > 0 then
			away = false
			tripAt = math.max(tripAt, now + 30)
			current = nil
			walking = false
			pauseUntil = 0
			errands = { { kind = "look", goal = hallPoint(home) } }
		end
	end

	me.face.Text = if target then "❗" elseif current then "❓" else ""
	if now < pauseUntil then
		return
	end
	if target then
		chase(me, home, target)
		return
	end

	if not walking then
		if startNext(me, home) then
			failures = 0
			walking = true
			progressPos = me.root.Position
			progressAt = os.clock()
		else
			current = nil
			pauseUntil = os.clock() + 0.5 -- 못 가는 곳 → 잠깐 쉬고 다른 곳으로
			failures += 1
			if failures >= 12 and body == me then
				failures = 0 -- 갇혀서 아무 데도 못 감 → 현관 앞으로
				me.model:PivotTo(PlotService.getSpawnCFrame(home))
			end
		end
		return
	end
	local result = follow(me)
	if result == "arrived" then
		arrive(me)
	elseif result == "stuck" then
		walking = false
		current = nil
	end
end

----------------------------------------------------------------
-- 가구 채우기
----------------------------------------------------------------

-- 그 자리에 아무도 없는지 (사람 위에 가구가 생기지 않게)
local function isVacant(home: PlotService.Plot, slot: Slot): boolean
	local entry = slot.entry
	local center = home.cframe:PointToWorldSpace(Vector3.new(entry.x, entry.y + 3, entry.z))
	local reach = math.max(slot.item.def.size.X, slot.item.def.size.Z) / 2 + 5
	local roots: { BasePart } = {}
	if body then
		table.insert(roots, body.root)
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local root = getRoot(player)
		if root then
			table.insert(roots, root)
		end
	end
	for _, root in ipairs(roots) do
		if (root.Position - center).Magnitude < reach then
			return false
		end
	end
	return true
end

local function maintain(home: PlotService.Plot)
	local now = os.clock()
	for _, slot in ipairs(slots) do
		local item = slot.item
		local exists = item.model.Parent ~= nil
		if exists and item.state == "placed" and item.plot == home then
			slot.missingAt = nil
			-- 잡힌 도둑이 엉뚱한 데 떨어뜨린 가구는 제자리로
			local pos = home.cframe:PointToObjectSpace(item.model:GetPivot().Position)
			local moved = Vector3.new(pos.X - slot.entry.x, 0, pos.Z - slot.entry.z).Magnitude > 1
			if moved and not item.model:GetAttribute("Occupied") and isVacant(home, slot) then
				FurnitureService.moveTo(neighbor, item, home, slot.entry)
			end
		else
			local missingAt = slot.missingAt or now
			slot.missingAt = missingAt
			local wait = Config.NEIGHBOR_RESTOCK + item.def.price * Config.NEIGHBOR_RESTOCK_PER_COIN
			if now - missingAt >= wait and isVacant(home, slot) then
				if exists then
					ghosts[item] = true
				end
				local new = FurnitureService.spawnPlaced(neighbor, home, slot.entry)
				if new then
					slot.item = new
					slot.missingAt = nil
				end
			end
		end
	end

	for item in pairs(ghosts) do
		if item.model.Parent == nil or item.ownerUserId ~= USER_ID then
			ghosts[item] = nil -- 팔렸거나 다른 사람 것이 됨
		elseif item.state == "placed" and not item.model:GetAttribute("Occupied") then
			ghosts[item] = nil
			FurnitureService.remove(item)
		end
	end
end

----------------------------------------------------------------
-- 이사 오기 / 가기
----------------------------------------------------------------

local function findFreePlot(): PlotService.Plot?
	local free: PlotService.Plot? = nil
	for _, candidate in ipairs(PlotService.getAll()) do
		if candidate.owner == nil and (free == nil or candidate.index == PLOT_INDEX) then
			free = candidate
		end
	end
	return free
end

local function moveIn()
	local free = findFreePlot()
	local home = free and PlotService.assign(neighbor, free.index)
	if not home then
		return
	end
	plot = home
	HouseService.build(home)

	local stage = HouseStages.get(STAGE)
	local offsetZ = HouseStages.houseOffsetZ(STAGE)
	local entries = {}
	for _, entry in ipairs(INSIDE) do
		table.insert(entries, { id = entry[1], x = entry[3], y = (entry[2] :: number - 1) * stage.floorHeight, z = entry[4] :: number + offsetZ, r = entry[5] })
	end
	for _, entry in ipairs(YARD) do
		table.insert(entries, { id = entry[1], x = entry[2], y = 0, z = entry[3], r = entry[4] })
	end
	for _, entry in ipairs(entries) do
		local item = FurnitureCatalog.get(entry.id) and FurnitureService.spawnPlaced(neighbor, home, entry)
		if item then
			table.insert(slots, { entry = entry, item = item, missingAt = nil })
		end
	end
	resetBrain()
end

-- 집터를 비워줌 (들어온 사람에게 줄 집터가 없을 때). 비웠으면 true
function NeighborService.moveOut(): boolean
	local home = plot
	if not home then
		return false
	end
	plot = nil
	slots = {}
	ghosts = {}
	removeBody()
	resetBrain()
	FurnitureService.clearPlot(home)
	HouseService.clear(home)
	PlotService.release(neighbor)
	return true
end

function NeighborService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn
	if not Config.NEIGHBOR then
		return
	end

	local attributes: { [string]: any } = {}
	neighbor = {
		UserId = USER_ID,
		Name = "Neighbor",
		DisplayName = "심술쟁이 이웃",
		Parent = true,
		Character = nil,
		GetAttribute = function(_, name: string): any
			return attributes[name]
		end,
		SetAttribute = function(_, name: string, value: any)
			attributes[name] = value
		end,
	}
	DataService.loadTest(neighbor, { HouseStage = STAGE, Level = HouseStages.get(STAGE).level })
	moveIn()

	-- 🔔 알림벨: 투명 물약을 먹고 들어오면 못 들음 (SecurityService 와 같은 규칙)
	IntrusionService.onEnter(function(thief, enteredPlot)
		if enteredPlot == plot and thief:GetAttribute("Invisible") ~= true and not alertAt then
			alertAt = os.clock() + (if away then randomBetween(5, 10) else randomBetween(3, 6))
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		warnedAt[player] = nil
		if target == player then
			target = nil
		end
	end)

	-- 행동
	task.spawn(function()
		while true do
			task.wait(TICK)
			local home = plot
			local me = body
			if home and me and (me.model.Parent == nil or me.root.Parent == nil or me.root.Position.Y < -20) then
				removeBody() -- 맵 밖으로 떨어짐 → 다시 만듦
			elseif home and me then
				local ok, message = pcall(function()
					think(me, home)
					if body == me then
						animate(me)
					end
				end)
				if not ok then
					warn("[NeighborService]", message)
					resetBrain()
					task.wait(1)
				end
			elseif home and not spawnBody() then
				task.wait(10)
			end
		end
	end)

	-- 가구 채우기 + 자리가 나면 다시 이사 오기
	task.spawn(function()
		local freeFor = 0
		while true do
			task.wait(5)
			local home = plot
			if home then
				freeFor = 0
				maintain(home)
			else
				freeFor = if findFreePlot() then freeFor + 5 else 0
				if freeFor >= 20 then
					moveIn()
				end
			end
		end
	end)
end

return NeighborService
