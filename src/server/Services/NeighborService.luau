--[[
	NeighborService: 🤖 컴퓨터가 움직이는 이웃 두 명. 혼자 들어온 사람도 훔치고 숨고 도망칠 수 있게 함.

	- 빈 집터 하나에 15단계 집을 짓고 가구를 놓아둠. 진짜 플레이어처럼 걸어다니는 몸이 있음
	- 평소: 집 안(1~3층)과 마당을 돌아다니고 가끔 가구를 조사함. 1~2분마다 한 명씩 마을로 산책을 나감
	- 역할 나누기 (dispatch):
	  · 누가 우리 가구를 들면 → 가까운 한 명이 하던 일을 멈추고 어디까지든 쫓아감 (안 보여도 앎)
	  · 도둑이 자기 집터에 도착하거나 가구를 되찾으면 → 뛰어서 돌아와 하던 일을 계속함
	  · 그동안 다른 한 명은 숨을 곳을 뒤짐. 도둑이 두 명이면 한 명씩 맡음
	- 도둑이 들면(마당 가구에 숨은 것도 포함) 한 명은 마당의 숨을 곳부터 전부, 다른 한 명은 집 안을 뒤짐 (pickSpot)
	  · 이번에 이미 확인한 곳은 건너뛰고, 다 봤으면 본 지 오래된 곳부터 다시 봄
	- 훔치기 버튼을 누르기 시작하면 근처 이웃이 듣고 달려옴. 알림벨이 울려도 한 명이 확인하러 옴
	- 빈손 도둑은 눈에 보일 때만 쫓고, 놓치면 근처 숨을 곳을 세 군데까지 조사함
	- 몸에 닿으면 잡힘 (판정은 IntrusionService 가 진짜 집주인과 똑같이 함)
	- 벽에 안 막히게: 몸 너비만큼 비어 있을 때만 곧장 뛰고, 아니면 길을 찾아 문으로 돌아감.
	  걸리면 빈 쪽으로 비켜선 뒤 길을 다시 찾고, 갈 수 없는 자리면 벽을 밀지 않고 가장 가까운 곳에서 기다림
	- 도둑보다 살짝 느려서 빈손이면 도망칠 수 있고, 무거운 가구를 들면 잡힘 (Config.NEIGHBOR_CHASE_RATE)
	- 훔쳐 간 가구는 시간이 지나면 다시 채워짐 (Config.NEIGHBOR_RESTOCK)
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
local STEAL_HEAR = 40 -- 이 거리 안(같은 층)에서 훔치기 시작하면 소리를 듣고 옴
local WALK_SPEED = 11
local SEARCH_SPEED = 19 -- 도둑이 들어서 숨을 곳을 뒤질 때
local BODY_HALF = 1.3 -- 몸 너비의 절반 (팔 빼고) + 조금 여유
local ROOT_HEIGHT = 3 -- 바닥에서 몸 가운데까지
local STUCK_SECONDS = 0.8 -- 이만큼 제자리면 끼인 것
local HURRY_SPEED = 21 -- 확인하러 갈 때, 쫓다가 집으로 돌아올 때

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

-- 이웃 두 명의 생김새
type Look = { name: string, skin: Color3, shirt: Color3, pants: Color3, hat: Color3, band: Color3, mustache: boolean }
local LOOKS: { Look } = {
	{
		name = "심술쟁이 이웃", -- 집주인 (간판에 나오는 이름)
		skin = Color3.fromRGB(234, 184, 146),
		shirt = Color3.fromRGB(200, 70, 60),
		pants = Color3.fromRGB(45, 65, 120),
		hat = Color3.fromRGB(230, 200, 120),
		band = Color3.fromRGB(180, 50, 45),
		mustache = true,
	},
	{
		name = "깐깐한 이웃",
		skin = Color3.fromRGB(204, 142, 105),
		shirt = Color3.fromRGB(70, 140, 95),
		pants = Color3.fromRGB(90, 70, 55),
		hat = Color3.fromRGB(120, 85, 160),
		band = Color3.fromRGB(245, 220, 120),
		mustache = false, -- 대신 안경
	},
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
	checkedAt: number, -- 숨은 사람이 있는지 마지막으로 확인하러 간 시각
}

-- 쫓는 것보다 덜 급한 할 일: 확인하러 가기(goal) / 가구 조사하기(item)
type Errand = { goal: Vector3?, item: FurnitureService.Item? }

-- 이웃 한 명의 몸과 머릿속
type Guard = {
	look: Look,
	body: Body?,
	-- 길
	route: { PathWaypoint },
	routeIndex: number,
	plannedAt: number,
	progressPos: Vector3,
	progressAt: number,
	stuckCount: number,
	stuckAt: number, -- 마지막으로 끼인 시각
	escapeTo: Vector3, -- 끼었을 때 잠깐 비켜설 곳
	escapeUntil: number,
	pathUntil: number, -- 이때까지는 곧장 뛰지 않고 길로만 감 (방금 끼었음)
	plannedGoal: Vector3, -- 쫓으면서 마지막으로 길을 찾았을 때 도둑이 있던 자리
	failures: number, -- 길을 못 찾은 횟수 (연속)
	-- 할 일
	orders: number, -- 할 일이 새로 바뀔 때마다 1씩 커짐 (길을 계산하던 중이면 그 길은 버림)
	target: Player?, -- 쫓는 중인 도둑 (한 도둑은 한 명만 맡음)
	lastSeen: Vector3,
	seenAt: number,
	heading: Vector3, -- 마지막으로 봤을 때 도둑이 뛰어가던 방향과 속도
	errands: { Errand }, -- 돌아다니기보다 먼저 할 일
	current: Errand?,
	walking: boolean,
	pauseUntil: number,
	away: boolean, -- 마을에 산책 나가 있는지
	townLeft: number,
	tripAt: number,
}

local owner: any = nil -- 가짜 집주인 (두 이웃이 같이 사는 집)
local plot: PlotService.Plot? = nil
local guards: { Guard } = {}
local slots: { Slot } = {}
local ghosts: { [FurnitureService.Item]: boolean } = {} -- 자리를 새 가구로 채운 뒤에 되찾은 옛 가구 (돌아오면 치움)
local alertAt: number? = nil -- 이 시각에 알림벨을 확인하러 감
local sweepAt = 0 -- 이 시각 뒤에 확인한 숨을 곳은 "이번에 이미 본 곳" (새 도둑이 들 때마다 바뀜)
local yardGuard: Guard? = nil -- 이번에 마당을 맡은 이웃
local knownThieves: { [Player]: boolean } = {}
local warnedAt: { [Player]: number } = {}
local notify: (player: Player, message: string, kind: string?) -> () = function() end

function NeighborService.isNeighbor(player: any): boolean
	return owner ~= nil and player == owner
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

-- 머리에 붙이는 장식 (모자, 콧수염, 안경, 눈썹)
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

local function decorate(head: BasePart, look: Look)
	local dark = Color3.fromRGB(70, 45, 30)
	local top = head.Size.Y / 2
	local front = -head.Size.Z / 2
	local upright = CFrame.Angles(0, 0, math.pi / 2) -- 원기둥 세우기
	attach(head, Vector3.new(0.15, 2.6, 2.6), CFrame.new(0, top - 0.1, 0) * upright, look.hat, Enum.PartType.Cylinder)
	attach(head, Vector3.new(0.6, 1.4, 1.4), CFrame.new(0, top + 0.25, 0) * upright, look.hat, Enum.PartType.Cylinder)
	attach(head, Vector3.new(0.18, 1.45, 1.45), CFrame.new(0, top + 0.08, 0) * upright, look.band, Enum.PartType.Cylinder)
	if look.mustache then
		attach(head, Vector3.new(0.7, 0.16, 0.12), CFrame.new(0, -0.1, front), dark)
		attach(head, Vector3.new(0.35, 0.1, 0.1), CFrame.new(-0.22, 0.32, front) * CFrame.Angles(0, 0, math.rad(20)), dark)
		attach(head, Vector3.new(0.35, 0.1, 0.1), CFrame.new(0.22, 0.32, front) * CFrame.Angles(0, 0, math.rad(-20)), dark)
	else
		local black = Color3.fromRGB(25, 25, 30)
		for _, x in ipairs({ -0.24, 0.24 }) do -- 안경: 네모 테두리 두 개
			for _, y in ipairs({ -0.02, 0.28 }) do
				attach(head, Vector3.new(0.38, 0.06, 0.1), CFrame.new(x, y, front - 0.02), black)
			end
			for _, dx in ipairs({ -0.16, 0.16 }) do
				attach(head, Vector3.new(0.06, 0.34, 0.1), CFrame.new(x + dx, 0.13, front - 0.02), black)
			end
		end
	end
end

local function createModel(look: Look): Model?
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = look.skin
	description.LeftArmColor = look.skin
	description.RightArmColor = look.skin
	description.TorsoColor = look.shirt
	description.LeftLegColor = look.pants
	description.RightLegColor = look.pants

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

-- 집주인 몸은 하나만 등록할 수 있어서, 첫 번째로 살아 있는 이웃을 등록해 둠
local function refreshCharacter()
	owner.Character = nil
	for _, guard in ipairs(guards) do
		if guard.body then
			owner.Character = guard.body.model
			return
		end
	end
end

local function removeBody(guard: Guard)
	local old = guard.body
	guard.body = nil
	refreshCharacter()
	if old then
		old.model:Destroy()
	end
end

-- 집 현관 앞에 몸을 만듦. 못 만들면 false
local function spawnBody(guard: Guard): boolean
	local home = plot
	local model = createModel(guard.look) -- 여기서 잠깐 기다릴 수 있음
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
	local script = model:FindFirstChild("Animate")
	if script then
		script:Destroy()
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
	decorate(head, guard.look)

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
	label(0.38, 0.62, guard.look.name)

	-- 두 명이 겹치지 않게 옆으로 조금 벌려서 세움
	local side = if guard == guards[1] then -3 else 3
	model:PivotTo(PlotService.getSpawnCFrame(home) * CFrame.new(side, 0, 0))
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

	guard.body = { model = model, humanoid = humanoid, root = root, face = face, tracks = tracks, playing = nil }
	refreshCharacter()
	return true
end

local function animate(me: Body)
	local velocity = me.root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local speed = velocity.Magnitude
	local name = if speed < 0.7 then "idle" elseif speed < 13 then "walk" else "run"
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

-- 사람 몸을 뺀, 부딪히는 것만 보는 광선
local function solidParams(): RaycastParams
	local bodies: { Instance } = {}
	for _, guard in ipairs(guards) do
		if guard.body then
			table.insert(bodies, guard.body.model)
		end
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			table.insert(bodies, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = bodies
	params.RespectCanCollide = true
	return params
end

-- 곧장 걸어갈 수 있는지. 몸 너비만큼 비어 있고 중간에 바닥이 끊기지 않아야 함
-- narrow = true 면 가운데만 봄 (바로 앞에 있을 때)
local function canWalkStraight(from: Vector3, to: Vector3, narrow: boolean?): boolean
	local params = solidParams()
	local offset = to - from
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local side = if flat.Magnitude > 0.1 then flat.Unit:Cross(Vector3.yAxis) * BODY_HALF else Vector3.zero
	for _, height in ipairs({ -1.6, 1 }) do -- 낮은 가구에도, 벽에도 안 걸리게
		local start = from + Vector3.new(0, height, 0)
		if Workspace:Raycast(start, offset, params) then
			return false
		end
		if not narrow and side ~= Vector3.zero then
			for _, shoulder in ipairs({ side, -side }) do
				if Workspace:Raycast(start, shoulder, params) or Workspace:Raycast(start + shoulder, offset, params) then
					return false
				end
			end
		end
	end
	local steps = math.floor(flat.Magnitude / 5)
	for i = 1, steps do
		if not Workspace:Raycast(from + offset * (i / (steps + 1)), Vector3.new(0, -ROOT_HEIGHT - 3.5, 0), params) then
			return false -- 계단 구멍 같은 낭떠러지
		end
	end
	return true
end

-- 이 자리 바로 아래 바닥에 섰을 때의 몸 가운데 (공중에 있거나 탈것을 타도 길을 찾을 수 있게)
local function standingAt(position: Vector3): Vector3
	local hit = Workspace:Raycast(position, Vector3.new(0, -60, 0), solidParams())
	return if hit then hit.Position + Vector3.new(0, ROOT_HEIGHT, 0) else position
end

-- 목적지까지 길을 계산 (계산하는 동안 잠깐 기다릴 수 있음).
-- 못 가는 곳이거나, 기다리는 사이에 할 일이 바뀌었으면 false
local function plan(guard: Guard, me: Body, goal: Vector3, radius: number?): boolean
	local orders = guard.orders
	local path = PathfindingService:CreatePath({ AgentRadius = radius or 2, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 4 })
	local ok = pcall(function()
		path:ComputeAsync(me.root.Position, goal)
	end)
	if guard.body ~= me or guard.orders ~= orders then
		return false
	end
	guard.plannedAt = os.clock()
	if not ok or path.Status ~= Enum.PathStatus.Success then
		return false
	end
	guard.route = path:GetWaypoints()
	guard.routeIndex = 2 -- 1번은 지금 서 있는 자리
	return true
end

-- 끼었는지 확인. 끼었으면 뛰면서 비어 있는 쪽으로 잠깐 비켜섬. 계속 끼면 현관 앞으로 옮김
-- toward: 가려던 곳 (그쪽이 막힌 것이라 다른 방향을 고름)
local function checkStuck(guard: Guard, me: Body, toward: Vector3): boolean
	local now = os.clock()
	local position = me.root.Position
	if (position - guard.progressPos).Magnitude > 1.5 then
		guard.progressPos = position
		guard.progressAt = now
		if now - guard.stuckAt > 5 then
			guard.stuckCount = 0 -- 잘 가고 있음
		end
		return false
	end
	if now - guard.progressAt < STUCK_SECONDS then
		return false
	end
	guard.progressAt = now
	guard.stuckAt = now
	guard.stuckCount += 1
	guard.pathUntil = now + 2
	me.humanoid.Jump = true
	if guard.stuckCount >= 8 and plot then
		guard.stuckCount = 0
		me.model:PivotTo(PlotService.getSpawnCFrame(plot))
		return true
	end

	local offset = Vector3.new(toward.X - position.X, 0, toward.Z - position.Z)
	local forward = if offset.Magnitude > 0.1 then offset.Unit else me.root.CFrame.LookVector
	local bestScore = -math.huge
	for i = 0, 7 do
		local direction = CFrame.Angles(0, i * math.pi / 4, 0):VectorToWorldSpace(forward)
		local score = direction:Dot(forward) + math.random() * 0.8 -- 매번 같은 쪽으로만 비키지 않게
		if i ~= 0 and score > bestScore and canWalkStraight(position, position + direction * 5, true) then
			bestScore = score
			guard.escapeTo = position + direction * 5
			guard.escapeUntil = now + 0.45
		end
	end
	return true
end

-- 길을 따라 한 걸음. "arrived" 도착 | "moving" 가는 중 | "stuck" 끼어서 길을 다시 찾아야 함
local function follow(guard: Guard, me: Body): string
	local reach = math.clamp(me.humanoid.WalkSpeed * 0.12, 2, 3.5) -- 빠를수록 미리 다음 점으로
	while true do
		local waypoint = guard.route[guard.routeIndex]
		if not waypoint then
			return "arrived"
		end
		local offset = waypoint.Position - me.root.Position
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		local nextPoint = guard.route[guard.routeIndex + 1]
		local passed = distance <= reach and math.abs(offset.Y) <= 5
		if passed and distance > 1.5 and nextPoint then
			-- 모퉁이를 미리 꺾으면 벽에 걸림 → 다음 점까지 몸이 지나갈 수 있을 때만
			passed = canWalkStraight(me.root.Position, nextPoint.Position + Vector3.new(0, ROOT_HEIGHT, 0))
		end
		if not passed then
			me.humanoid:MoveTo(waypoint.Position)
			return if checkStuck(guard, me, waypoint.Position) then "stuck" else "moving"
		end
		guard.routeIndex += 1
		if nextPoint and nextPoint.Action == Enum.PathWaypointAction.Jump then
			me.humanoid.Jump = true
		end
	end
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

-- 두 곳 사이에 우리 집 벽이 없는지 (눈에 보이는지)
local function hasSight(home: PlotService.Plot, from: Vector3, to: Vector3): boolean
	local house = home.model:FindFirstChild("House")
	if not house then
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { house }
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
	return hasSight(home, me.root.Position, root.Position)
end

-- 우리 집 가구를 들고 도망가는 중인지. 자기 집터에 도착했으면 놓친 것으로 봄
local function isCarryingOurs(player: Player): boolean
	local item = FurnitureService.getCarried(player)
	if not item or item.ownerUserId ~= USER_ID then
		return false
	end
	local root = getRoot(player)
	if not root then
		return false
	end
	local under = PlotService.getPlotAt(root.Position)
	return under == nil or under.owner ~= player
end

local function isThief(home: PlotService.Plot, player: Player): boolean
	return isCarryingOurs(player) or table.find(IntrusionService.getIntruders(home), player) ~= nil
end

-- 이 도둑을 쫓는 이웃
local function chaserOf(thief: Player): Guard?
	for _, guard in ipairs(guards) do
		if guard.target == thief then
			return guard
		end
	end
	return nil
end

----------------------------------------------------------------
-- 생각하기
----------------------------------------------------------------

local function nextTrip(): number
	return os.clock() + randomBetween(Config.NEIGHBOR_HOME_MIN, Config.NEIGHBOR_HOME_MAX)
end

local function resetBrain(guard: Guard)
	guard.orders += 1
	guard.route = {}
	guard.routeIndex = 1
	guard.plannedAt = 0
	guard.progressPos = Vector3.zero
	guard.progressAt = os.clock()
	guard.stuckCount = 0
	guard.stuckAt = 0
	guard.escapeTo = Vector3.zero
	guard.escapeUntil = 0
	guard.pathUntil = 0
	guard.plannedGoal = Vector3.zero
	guard.heading = Vector3.zero
	guard.failures = 0
	guard.target = nil
	guard.errands = {}
	guard.current = nil
	guard.walking = false
	guard.pauseUntil = 0
	guard.away = false
	guard.townLeft = 0
	guard.tripAt = nextTrip()
end

-- 하던 일을 멈추고 새 할 일을 줌
local function interrupt(guard: Guard, errands: { Errand })
	guard.orders += 1
	guard.errands = errands
	guard.current = nil
	guard.walking = false
	guard.route = {}
	guard.pauseUntil = 0
	guard.away = false
end

local function startChase(guard: Guard, thief: Player)
	local now = os.clock()
	interrupt(guard, {})
	guard.target = thief
	guard.lastSeen = (getRoot(thief) :: BasePart).Position
	guard.seenAt = now
	guard.heading = Vector3.zero
	guard.plannedAt = 0
	guard.pathUntil = 0
	guard.progressPos = (guard.body :: Body).root.Position
	guard.progressAt = now
	alertAt = nil
	if now - (warnedAt[thief] or -math.huge) > 8 then
		warnedAt[thief] = now
		notify(thief, string.format("%s님에게 들켰어요! 도망쳐요! 🏃", guard.look.name), "fail")
	end
end

-- 가장 가까운 이웃. accept 가 false 를 돌려준 이웃은 뺌
local function nearestGuard(position: Vector3, accept: (guard: Guard) -> boolean): Guard?
	local best: Guard? = nil
	local bestDistance = math.huge
	for _, guard in ipairs(guards) do
		if guard.body and accept(guard) then
			local distance = (guard.body.root.Position - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = guard, distance
			end
		end
	end
	return best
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

-- 새 도둑이 들었으면 숨을 곳을 처음부터 다시 뒤짐. 마당은 지금 가까운 이웃이 맡음
local function noticeThieves(home: PlotService.Plot)
	local current: { [Player]: boolean } = {}
	local isNew = false
	for _, thief in ipairs(IntrusionService.getIntruders(home)) do
		if thief:GetAttribute("Invisible") ~= true then
			current[thief] = true
			isNew = isNew or not knownThieves[thief]
		end
	end
	knownThieves = current
	if isNew then
		sweepAt = os.clock()
		yardGuard = nearestGuard(PlotService.getSpawnCFrame(home).Position, function(candidate)
			return candidate.target == nil
		end)
		-- 한가롭게 돌아다니던 중이면 멈추고 곧 뒤지기 시작 (산책 나간 이웃은 think 에서 돌아옴)
		for _, guard in ipairs(guards) do
			if guard.body and not guard.target and not guard.away and not guard.current and #guard.errands == 0 then
				interrupt(guard, {})
				guard.pauseUntil = os.clock() + randomBetween(0.5, 1.5)
			end
		end
	end
end

-- 도둑이 들었을 때 다음에 조사할 가구.
-- 마당 담당은 마당부터, 다른 이웃은 집 안부터. 이번에 안 본 곳이 없으면 본 지 가장 오래된 곳
local function pickSpot(guard: Guard, me: Body, home: PlotService.Plot): (Slot?, boolean)
	if not yardGuard or yardGuard.target or not yardGuard.body then
		yardGuard = guard -- 맡은 이웃이 도둑을 쫓으러 갔음 → 내가 이어서 봄
	end
	local best: Slot? = nil
	local bestScore = math.huge
	local bestInYard = false
	for _, slot in ipairs(slots) do
		local item = slot.item
		if item.def.hideSpot and item.state == "placed" and item.plot == home then
			local position = item.model:GetPivot().Position
			local inYard = not HouseStages.isInside(STAGE, home.cframe, position)
			local score
			if slot.checkedAt < sweepAt then
				local offset = position - me.root.Position
				-- 가까운 곳부터. 다른 층은 멀게 치고, 순서가 뻔하지 않게 조금 섞음
				score = offset.Magnitude + math.abs(offset.Y) * 3 + randomBetween(0, 12)
				if inYard ~= (guard == yardGuard) then
					score += 1000 -- 내가 맡은 쪽이 먼저
				end
			else
				score = 1e6 + slot.checkedAt
			end
			if score < bestScore then
				best, bestScore, bestInYard = slot, score, inYard
			end
		end
	end
	return best, bestInYard and bestScore < 1000
end

-- 가구의 네 방향 중 걸어갈 수 있는 옆자리로 길을 잡음
local function planToItem(guard: Guard, me: Body, item: FurnitureService.Item): boolean
	local cf = item.model:GetPivot()
	local x, z = item.def.size.X / 2 + 2.5, item.def.size.Z / 2 + 2.5
	local y = 3 - item.def.size.Y / 2
	local orders = guard.orders
	for _, offset in ipairs({ Vector3.new(0, y, -z), Vector3.new(x, y, 0), Vector3.new(-x, y, 0), Vector3.new(0, y, z) }) do
		if plan(guard, me, cf:PointToWorldSpace(offset)) then
			return true
		end
		if guard.body ~= me or guard.orders ~= orders then
			return false
		end
	end
	return false
end

-- 도둑을 놓침 → 마지막으로 본 곳에 가서, 근처 숨을 곳을 몇 군데 조사
local function startSearch(guard: Guard, home: PlotService.Plot, thief: Player)
	local spots = hideSpots(home, guard.lastSeen)
	-- 눈앞에서 숨었으면 어디로 들어갔는지 눈치챌 때도 있음
	local hidingIn = HideService.getHidingModel(thief)
	if hidingIn and os.clock() - guard.seenAt < 1 and math.random() < Config.NEIGHBOR_GUESS_CHANCE then
		for index, item in ipairs(spots) do
			if item.model == hidingIn then
				spots[1], spots[index] = spots[index], spots[1]
				break
			end
		end
	end
	-- 숨은 게 아니라 뛰어가다 사라졌으면, 뛰어가던 쪽으로 조금 더 가서 봄
	local goal = standingAt(guard.lastSeen)
	if not hidingIn and guard.heading.Magnitude > 4 then
		for _, length in ipairs({ 14, 9, 5 }) do
			local further = goal + guard.heading.Unit * length
			if canWalkStraight(goal, further) then
				goal = further
				break
			end
		end
	end
	local errands: { Errand } = { { goal = goal } }
	for i = 1, math.min(#spots, 3) do
		table.insert(errands, { item = spots[i] })
	end
	guard.target = nil
	interrupt(guard, errands)
end

-- 쫓던 일이 끝남 (잡았거나, 도둑이 자기 집에 가져갔거나, 되찾음) → 멀리 나와 있으면 뛰어서 돌아감
local function endChase(guard: Guard, me: Body, home: PlotService.Plot)
	guard.target = nil
	me.humanoid:MoveTo(me.root.Position)
	local far = PlotService.getPlotAt(me.root.Position) ~= home
	interrupt(guard, if far then { { goal = hallPoint(home) } } else {})
	guard.pauseUntil = os.clock() + 0.6
	guard.tripAt = math.max(guard.tripAt, os.clock() + 30)
end

-- 도둑이 있는 곳까지 길을 잡음. 도둑이 갈 곳 → 지금 자리 → (가구 위처럼 못 가는 자리면) 바로 옆 순서로 해 봄
local function planToThief(guard: Guard, me: Body, stand: Vector3, heading: Vector3): boolean
	local orders = guard.orders
	local goals: { { any } } = {}
	local ahead = stand + heading * 0.5
	if heading.Magnitude > 4 and canWalkStraight(stand, ahead) then
		table.insert(goals, { ahead })
	end
	table.insert(goals, { stand })
	table.insert(goals, { stand, 1.2 }) -- 가구 사이처럼 좁은 틈
	for _, side in ipairs({ Vector3.new(5, 0, 0), Vector3.new(-5, 0, 0), Vector3.new(0, 0, 5), Vector3.new(0, 0, -5) }) do
		table.insert(goals, { standingAt(stand + side) })
	end
	for _, goal in ipairs(goals) do
		if plan(guard, me, goal[1], goal[2]) then
			return true
		end
		if guard.body ~= me or guard.orders ~= orders then
			return false
		end
	end
	return false
end

local function chase(guard: Guard, me: Body, home: PlotService.Plot, thief: Player)
	local now = os.clock()
	local orders = guard.orders
	local root = getRoot(thief)
	if not root or not isThief(home, thief) then
		endChase(guard, me, home)
		return
	end
	local carrying = isCarryingOurs(thief)
	if isConcealed(thief) then
		startSearch(guard, home, thief)
		return
	elseif carrying or canSee(me, home, thief, true) then
		guard.seenAt = now -- 우리 가구를 들고 있으면 안 보여도 어디 있는지 앎
		guard.lastSeen = root.Position
		guard.heading = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	elseif now - guard.seenAt > 3 then
		startSearch(guard, home, thief)
		return
	end

	me.humanoid.WalkSpeed = Config.levelWalkSpeed(thief:GetAttribute("Level") or 1) * Config.NEIGHBOR_CHASE_RATE
	local here = me.root.Position
	local stand = standingAt(root.Position)
	local offset = stand - here
	local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
	if now >= guard.pathUntil and math.abs(offset.Y) < 4 and distance < 40 and canWalkStraight(here, stand, distance < 6) then
		-- 지금 자리가 아니라 도둑이 갈 자리로 앞질러 감 (그 사이에 벽이 없을 때만)
		local ahead = stand + guard.heading * math.clamp(distance / 40, 0, 0.6)
		guard.route = {}
		guard.plannedAt = 0
		me.humanoid:MoveTo(if canWalkStraight(here, ahead, distance < 6) then ahead else stand)
		if root.Position.Y - here.Y > 2 and distance < 6 then
			me.humanoid.Jump = true -- 도둑이 위로 뛰면 같이 뜀
		end
		if distance > 2.5 then
			checkStuck(guard, me, stand)
		end
		return
	end

	-- 벽이 가로막음 → 문으로 돌아가는 길을 찾음. 도둑이 움직였거나 길이 끝났을 때만 다시 계산
	local finished = guard.route[guard.routeIndex] == nil
	local wait = if finished or (stand - guard.plannedGoal).Magnitude > 4 then 0.6 else 2.5
	if now - guard.plannedAt > wait then
		guard.plannedGoal = stand
		if not planToThief(guard, me, stand, guard.heading) then
			if guard.body ~= me or guard.orders ~= orders then
				return
			end
			guard.plannedAt = os.clock() -- 전에 찾은 길이 남아 있으면 그 길로 마저 감
		end
	end
	if guard.route[guard.routeIndex] == nil then
		me.humanoid:MoveTo(me.root.Position) -- 갈 수 없는 자리 → 벽을 밀지 않고 여기서 지켜봄
		guard.progressAt = os.clock()
	elseif follow(guard, me) == "stuck" then
		guard.plannedAt = 0
	end
end

-- 우리 가구를 든 도둑과 부딪히면 떨어뜨리고 제자리로 가져다 놓음
local function recover(guard: Guard, me: Body, home: PlotService.Plot)
	for _, thief in ipairs(Players:GetPlayers()) do
		local root = getRoot(thief)
		if root and isCarryingOurs(thief) and (root.Position - me.root.Position).Magnitude <= Config.BUMP_DISTANCE then
			local item = FurnitureService.bumpBy(thief, guard.look.name)
			if item then
				local slotted = false
				for _, slot in ipairs(slots) do
					if slot.item == item then
						slotted = true
						FurnitureService.moveTo(owner, item, home, slot.entry)
					end
				end
				if not slotted then
					FurnitureService.remove(item) -- 그 자리는 이미 새 가구로 채워졌음
				end
			end
		end
	end
end

-- 두 이웃이 일을 나눔: 가구를 들고 도망가는 도둑마다 가까운 이웃 한 명이 하던 일을 멈추고 쫓아감
local function dispatch()
	for _, thief in ipairs(Players:GetPlayers()) do
		if isCarryingOurs(thief) and not isConcealed(thief) and not chaserOf(thief) then
			local position = (getRoot(thief) :: BasePart).Position
			local guard = nearestGuard(position, function(candidate)
				return candidate.target == nil
			end) or nearestGuard(position, function(candidate)
				return not isCarryingOurs(candidate.target :: Player) -- 빈손 도둑을 쫓던 이웃이 이쪽으로
			end)
			if guard then
				startChase(guard, thief)
			end
		end
	end
end

-- 다른 이웃이 도둑을 쫓는 중이거나 누가 집에 들어와 있는지 → 남은 이웃은 숨을 곳을 열심히 뒤짐
local function isEmergency(home: PlotService.Plot): boolean
	for _, guard in ipairs(guards) do
		if guard.target then
			return true
		end
	end
	for _, thief in ipairs(IntrusionService.getIntruders(home)) do
		if thief:GetAttribute("Invisible") ~= true then
			return true
		end
	end
	return false
end

local function isSomeoneAway(): boolean
	for _, guard in ipairs(guards) do
		if guard.away then
			return true
		end
	end
	return false
end

-- 다음에 할 일을 정하고 길을 잡음. 갈 수 없는 곳이면 false
local function startNext(guard: Guard, me: Body, home: PlotService.Plot): boolean
	local now = os.clock()
	local errand = table.remove(guard.errands, 1)
	guard.current = errand
	if errand then
		me.humanoid.WalkSpeed = HURRY_SPEED
		if errand.item then
			return errand.item.state == "placed" and errand.item.plot == home and planToItem(guard, me, errand.item)
		end
		return plan(guard, me, errand.goal :: Vector3)
	end

	local emergency = isEmergency(home)
	-- 산책은 한 번에 한 명만 (한 명은 집을 지킴)
	if not emergency and not guard.away and now >= guard.tripAt and not isSomeoneAway() then
		guard.away = true
		guard.townLeft = math.random(2, 3)
	end
	if guard.away then
		me.humanoid.WalkSpeed = WALK_SPEED + 3
		if guard.townLeft > 0 then
			guard.townLeft -= 1
			return plan(guard, me, TOWN[math.random(1, #TOWN)])
		end
		if not plan(guard, me, hallPoint(home)) then
			return false
		end
		guard.away = false
		guard.tripAt = nextTrip()
		return true
	end

	me.humanoid.WalkSpeed = if emergency then SEARCH_SPEED else WALK_SPEED
	if emergency then
		local slot, yardDuty = pickSpot(guard, me, home)
		if slot and (yardDuty or math.random() < Config.NEIGHBOR_ALERT_SEARCH_CHANCE) then
			slot.checkedAt = now -- 갈 수 없는 곳이어도 여기서 막히지 않게 미리 적어 둠
			guard.current = { item = slot.item }
			return planToItem(guard, me, slot.item)
		end
	elseif math.random() < Config.NEIGHBOR_SEARCH_CHANCE then -- 평소에도 가끔 하나씩 조사해 봄
		local spots = hideSpots(home, nil)
		if spots[1] then
			guard.current = { item = spots[1] }
			return planToItem(guard, me, spots[1])
		end
	end
	return plan(guard, me, randomHomePoint(home))
end

local function arrive(guard: Guard, me: Body, home: PlotService.Plot)
	local now = os.clock()
	local errand = guard.current
	guard.current = nil
	guard.walking = false
	guard.pauseUntil = now + (if errand or isEmergency(home) then 0.6 else randomBetween(1.5, 3.5))
	if errand and errand.item and errand.item.state == "placed" then
		owner.Character = me.model -- 조사하는 이웃 쪽에서 반대편으로 튀어나오게
		if HideService.searchBy(owner, errand.item) then
			guard.errands = {}
			guard.pauseUntil = now + 0.8 -- 들춰냈으면 도둑이 달아날 틈을 조금 줌
		end
		refreshCharacter()
	end
end

local function think(guard: Guard, me: Body, home: PlotService.Plot)
	local now = os.clock()
	recover(guard, me, home)
	noticeThieves(home)
	dispatch()

	-- 빈손 도둑이 눈에 띔 (다른 이웃이 이미 쫓고 있으면 맡기고 하던 일을 함)
	if now >= guard.pauseUntil and not guard.target then
		for _, thief in ipairs(IntrusionService.getIntruders(home)) do
			if not chaserOf(thief) and canSee(me, home, thief, false) then
				startChase(guard, thief)
				break
			end
		end
	end

	-- 알림벨을 듣고 가까운 한 명이 확인하러 감
	if alertAt and now >= alertAt then
		alertAt = nil
		if #IntrusionService.getIntruders(home) > 0 then
			local goal = hallPoint(home)
			local free = nearestGuard(goal, function(candidate)
				return candidate ~= yardGuard and candidate.target == nil and #candidate.errands == 0
			end)
			if free then
				interrupt(free, { { goal = goal } })
			end
		end
	end

	me.face.Text = if guard.target then "❗" elseif guard.current then "❓" else ""
	if now < guard.pauseUntil then
		return
	end
	if now < guard.escapeUntil then
		me.humanoid:MoveTo(guard.escapeTo) -- 끼어서 비켜서는 중
		return
	end
	if guard.target then
		chase(guard, me, home, guard.target)
		return
	end

	if guard.away and isEmergency(home) then
		interrupt(guard, { { goal = hallPoint(home) } }) -- 산책하다가도 집에 일이 생기면 바로 돌아옴
		guard.tripAt = nextTrip()
	end
	if not guard.walking then
		local orders = guard.orders
		if startNext(guard, me, home) then
			guard.failures = 0
			guard.walking = true
			guard.progressPos = me.root.Position
			guard.progressAt = os.clock()
		elseif guard.body == me and guard.orders == orders then
			guard.current = nil
			guard.pauseUntil = os.clock() + 0.3 -- 못 가는 곳 → 잠깐 쉬고 다른 곳으로
			guard.failures += 1
			if guard.failures >= 12 then
				guard.failures = 0 -- 갇혀서 아무 데도 못 감 → 현관 앞으로
				me.model:PivotTo(PlotService.getSpawnCFrame(home))
			end
		end
		return
	end
	local result = follow(guard, me)
	if result == "arrived" then
		arrive(guard, me, home)
	elseif result == "stuck" then
		-- 하던 일을 잊지 않고 길만 다시 찾음 (여러 번 끼면 포기하고 다른 일)
		if guard.current and guard.stuckCount < 4 then
			table.insert(guard.errands, 1, guard.current)
		end
		guard.walking = false
		guard.current = nil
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
	for _, guard in ipairs(guards) do
		if guard.body then
			table.insert(roots, guard.body.root)
		end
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
				FurnitureService.moveTo(owner, item, home, slot.entry)
			end
		else
			local missingAt = slot.missingAt or now
			slot.missingAt = missingAt
			if now - missingAt >= Config.NEIGHBOR_RESTOCK and isVacant(home, slot) then
				if exists then
					ghosts[item] = true
				end
				local new = FurnitureService.spawnPlaced(owner, home, slot.entry)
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
	local home = free and PlotService.assign(owner, free.index)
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
		local item = FurnitureCatalog.get(entry.id) and FurnitureService.spawnPlaced(owner, home, entry)
		if item then
			table.insert(slots, { entry = entry, item = item, missingAt = nil, checkedAt = 0 })
		end
	end
	alertAt = nil
	for _, guard in ipairs(guards) do
		resetBrain(guard)
	end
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
	knownThieves = {}
	yardGuard = nil
	for _, guard in ipairs(guards) do
		removeBody(guard)
		resetBrain(guard)
	end
	FurnitureService.clearPlot(home)
	HouseService.clear(home)
	PlotService.release(owner)
	return true
end

local function runGuard(guard: Guard)
	while true do
		task.wait(TICK)
		local home = plot
		local me = guard.body
		if home and me and (me.model.Parent == nil or me.root.Parent == nil or me.root.Position.Y < -20) then
			removeBody(guard) -- 맵 밖으로 떨어짐 → 다시 만듦
		elseif home and me then
			local ok, message = pcall(function()
				think(guard, me, home)
				if guard.body == me then
					animate(me)
				end
			end)
			if not ok then
				warn("[NeighborService]", message)
				resetBrain(guard)
				task.wait(1)
			end
		elseif home and not spawnBody(guard) then
			task.wait(10)
		end
	end
end

function NeighborService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn
	if not Config.NEIGHBOR then
		return
	end

	local attributes: { [string]: any } = {}
	owner = {
		UserId = USER_ID,
		Name = "Neighbor",
		DisplayName = LOOKS[1].name,
		Parent = true,
		Character = nil,
		GetAttribute = function(_, name: string): any
			return attributes[name]
		end,
		SetAttribute = function(_, name: string, value: any)
			attributes[name] = value
		end,
		-- 이 집을 지키는 몸 전부 (IntrusionService 가 누구에게 닿아도 잡힌 것으로 봄)
		getRoots = function(): { BasePart }
			local roots = {}
			for _, guard in ipairs(guards) do
				if guard.body then
					table.insert(roots, guard.body.root)
				end
			end
			return roots
		end,
	}
	for _, look in ipairs(LOOKS) do
		local guard: any = { look = look, orders = 0, lastSeen = Vector3.zero, seenAt = 0 }
		resetBrain(guard)
		table.insert(guards, guard)
	end
	DataService.loadTest(owner, { HouseStage = STAGE, Level = HouseStages.get(STAGE).level })
	moveIn()

	-- 🔔 알림벨: 투명 물약을 먹고 들어오면 못 들음 (SecurityService 와 같은 규칙)
	IntrusionService.onEnter(function(thief, enteredPlot)
		if enteredPlot == plot and thief:GetAttribute("Invisible") ~= true and not alertAt then
			alertAt = os.clock() + randomBetween(1.5, 3.5)
		end
	end)
	-- 훔치기 버튼을 누르기 시작하면, 근처에 있던 이웃이 소리를 듣고 바로 달려옴
	FurnitureService.onStealStart(function(thief, item)
		if not plot or item.plot ~= plot or isConcealed(thief) then
			return
		end
		local position = item.model:GetPivot().Position
		local guard = nearestGuard(position, function(candidate)
			local offset = (candidate.body :: Body).root.Position - position
			return candidate.target == nil and offset.Magnitude < STEAL_HEAR and math.abs(offset.Y) < 8
		end)
		if guard then
			interrupt(guard, { { goal = (getRoot(thief) or item.model.PrimaryPart :: BasePart).Position } })
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		warnedAt[player] = nil
		for _, guard in ipairs(guards) do
			if guard.target == player then
				guard.target = nil
			end
		end
	end)

	for _, guard in ipairs(guards) do
		task.spawn(runGuard, guard)
	end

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
