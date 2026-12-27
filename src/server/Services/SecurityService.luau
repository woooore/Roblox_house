--[[
	SecurityService: 집 단계별 경비 시스템.

	- 🔔 현관 알림벨 (원룸 주택~): 누가 집에 들어오면 집주인에게 알림. 도둑에게도 "딩동!" 안내
	- 📹 CCTV (2층 주택~): 들어올 때 + 15초마다 도둑 위치를 집주인 화면에 3초간 빨갛게 표시
	  숨어 있으면 숨은 가구가 표시됨. 표시는 집주인 화면에만 보임
	- 🐕 경비견 (저택): 집 안의 (숨지 않은) 도둑을 쫓아가서 닿으면 잡음 → 돈은 집주인에게
	  플레이어보다 살짝 느려서 빈손이면 도망칠 수 있지만, 무거운 가구를 들고 있으면 잡힘
	  ※ 지금은 벽을 그냥 통과함 (나중에 길찾기로 개선)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)
local PlotService = require(script.Parent.PlotService)
local HouseService = require(script.Parent.HouseService)
local IntrusionService = require(script.Parent.IntrusionService)
local HideService = require(script.Parent.HideService)
local NeighborService = require(script.Parent.NeighborService)

type Dog = {
	model: Model,
	body: BasePart,
	home: CFrame,
	plot: PlotService.Plot,
	target: Player?,
	label: TextLabel,
	barkedAt: { [Player]: number }, -- 마당 손님에게 마지막으로 짖은 시각
}

local SecurityService = {}

local notify: (player: Player, message: string, kind: string?) -> () = function() end
local cctvRemote: RemoteEvent
local lastCctv: { [Player]: number } = {}
local dogs: { [PlotService.Plot]: Dog } = {}

local DOG_HEIGHT = 1.5 -- 몸통 중심 높이

----------------------------------------------------------------
-- CCTV
----------------------------------------------------------------

local function cctvPing(owner: Player, thief: Player)
	local target: Instance? = HideService.getHidingModel(thief) or thief.Character
	if not target then
		return
	end
	lastCctv[thief] = os.clock()
	local hiding = HideService.isHiding(thief)
	local viewer = owner
	if NeighborService.isNeighbor(owner) then
		if not RunService:IsStudio() then
			return -- 컴퓨터 이웃은 CCTV 를 안 봄
		end
		viewer = thief -- Studio: 집주인 화면에 어떻게 보이는지 테스트하는 사람에게 대신 보여줌
	end
	cctvRemote:FireClient(viewer, target, Config.CCTV_SHOW_TIME)
	notify(
		owner,
		string.format("📹 CCTV: %s님 %s", thief.DisplayName, if hiding then "숨어 있는 곳 포착!" else "위치 포착!"),
		"info"
	)
end

----------------------------------------------------------------
-- 경비견
----------------------------------------------------------------

local function buildDog(plot: PlotService.Plot): Dog
	local half = Config.PLOT_SIZE / 2
	local home = plot.cframe * CFrame.new(half - 6, DOG_HEIGHT, -half + 11) -- 개집 앞

	local model = Instance.new("Model")
	model.Name = "GuardDog"

	local function part(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = home * offset
		p.Color = color
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end

	local brown = Color3.fromRGB(120, 80, 45)
	local body = part("Body", Vector3.new(1.8, 1.6, 3.2), CFrame.new(), brown)
	part("Head", Vector3.new(1.4, 1.4, 1.4), CFrame.new(0, 0.7, -2), brown)
	part("Nose", Vector3.new(0.5, 0.4, 0.5), CFrame.new(0, 0.5, -2.9), Color3.fromRGB(20, 20, 20))
	part("EarL", Vector3.new(0.3, 0.6, 0.3), CFrame.new(-0.5, 1.6, -2), Color3.fromRGB(80, 50, 30))
	part("EarR", Vector3.new(0.3, 0.6, 0.3), CFrame.new(0.5, 1.6, -2), Color3.fromRGB(80, 50, 30))
	part("Tail", Vector3.new(0.3, 0.3, 1.2), CFrame.new(0, 0.6, 1.9) * CFrame.Angles(math.rad(30), 0, 0), brown)
	for _, x in ipairs({ -0.6, 0.6 }) do
		for _, z in ipairs({ -1.1, 1.1 }) do
			part("Leg", Vector3.new(0.4, 1, 0.4), CFrame.new(x, -1.1, z), brown)
		end
	end
	model.PrimaryPart = body

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(120, 30)
	billboard.StudsOffset = Vector3.new(0, 3, 0)
	billboard.MaxDistance = 60
	billboard.Parent = body
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextStrokeTransparency = 0.3
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = "🐕 경비견"
	label.Parent = billboard

	local house = plot.model:FindFirstChild("House")
	model.Parent = house or plot.model

	return { model = model, body = body, home = home, plot = plot, target = nil, label = label, barkedAt = {} }
end

local function removeDog(plot: PlotService.Plot)
	local dog = dogs[plot]
	if dog then
		dog.model:Destroy()
		dogs[plot] = nil
	end
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return (character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function isInvisible(player: Player): boolean
	return player:GetAttribute("Invisible") == true -- 👻 투명 물약
end

-- 경비견 행동 (매 프레임)
-- 1) 집 안 도둑 → 짖으면서 쫓아가서 잡음 (집주인에게 알림)
-- 2) 마당에 온 손님 → 그 자리에서 짖어서 집주인에게 알림
-- 3) 아무도 없으면 → 집주인이 집에 있으면 졸졸 따라다님, 없으면 개집 앞에서 대기
local function updateDog(dog: Dog, dt: number)
	local plot = dog.plot
	local owner = plot.owner
	if not owner then
		return
	end
	local current = dog.model:GetPivot()

	-- 1) 가장 가까운 (숨지 않고 투명하지 않은) 도둑
	local best: Player? = nil
	local bestRoot: BasePart? = nil
	local bestDist = math.huge
	for _, thief in ipairs(IntrusionService.getIntruders(plot)) do
		if not HideService.isHiding(thief) and not isInvisible(thief) then
			local root = getRoot(thief)
			if root then
				local dist = (root.Position - current.Position).Magnitude
				if dist < bestDist then
					best, bestRoot, bestDist = thief, root, dist
				end
			end
		end
	end

	if best ~= dog.target then
		dog.target = best
		if best then
			notify(best, "🐕 멍멍! 경비견이 쫓아와요! 도망쳐요!", "fail")
			notify(owner, string.format("🐕 멍멍! 경비견이 %s님을 쫓고 있어요!", best.DisplayName), "fail")
		end
	end

	-- 2) 마당에 들어온 손님 (집 안은 아님)
	local barking = best ~= nil
	local now = os.clock()
	if not best then
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= owner and not isInvisible(other) then
				local root = getRoot(other)
				if root and PlotService.getPlotAt(root.Position) == plot then
					barking = true
					if now - (dog.barkedAt[other] or 0) > 20 then
						dog.barkedAt[other] = now
						notify(owner, string.format("🐕 멍멍! %s님이 마당에 왔어요", other.DisplayName), "info")
					end
				end
			end
		end
	end
	dog.label.Text = if barking then (if math.floor(now * 3) % 2 == 0 then "🐕 멍! 멍!" else "🐕 왈! 왈!") else "🐕 경비견"
	dog.label.TextColor3 = if barking then Color3.fromRGB(255, 120, 100) else Color3.new(1, 1, 1)

	-- 어디로 갈지
	local goal: Vector3
	local stopDistance = 0.2
	if bestRoot then
		goal = bestRoot.Position
	else
		-- 3) 집주인이 우리 집터에 있으면 따라다님
		local ownerRoot = getRoot(owner)
		if ownerRoot and PlotService.getPlotAt(ownerRoot.Position) == plot then
			goal = ownerRoot.Position
			stopDistance = 4
		else
			goal = dog.home.Position
		end
	end
	goal = Vector3.new(goal.X, dog.home.Position.Y, goal.Z)

	local delta = goal - current.Position
	local flat = Vector3.new(delta.X, 0, delta.Z)
	local distance = flat.Magnitude

	if best and bestRoot then
		local horizontal = (bestRoot.Position - current.Position) * Vector3.new(1, 0, 1)
		local sameFloor = math.abs(bestRoot.Position.Y - current.Position.Y) < 5 -- 2층에 있으면 못 잡음
		if horizontal.Magnitude <= Config.DOG_CATCH_DISTANCE and sameFloor then
			IntrusionService.catchBy(best, "🐕 경비견")
			dog.target = nil
			return
		end
	end

	if distance < stopDistance then
		return
	end

	local speed = if best then Config.DOG_SPEED else Config.DOG_SPEED * 0.7
	local step = math.min(distance - stopDistance + 0.1, speed * dt)
	local newPos = current.Position + flat.Unit * step

	-- 집터 밖으로는 안 나감
	local localPos = plot.cframe:PointToObjectSpace(newPos)
	local limit = Config.PLOT_SIZE / 2 - 2
	localPos = Vector3.new(math.clamp(localPos.X, -limit, limit), localPos.Y, math.clamp(localPos.Z, -limit, limit))
	newPos = plot.cframe:PointToWorldSpace(localPos)

	-- 통통 뛰는 느낌 (쫓을 때 더 크게)
	local bob = math.abs(math.sin(os.clock() * (if best then 12 else 8))) * (if best then 0.3 else 0.15)
	dog.model:PivotTo(CFrame.lookAt(newPos + Vector3.new(0, bob, 0), newPos + flat.Unit + Vector3.new(0, bob, 0)))
end

----------------------------------------------------------------
-- 초기화
----------------------------------------------------------------

function SecurityService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), cctvRemoteEvent: RemoteEvent)
	notify = notifyFn
	cctvRemote = cctvRemoteEvent

	-- 집에 들어옴 → 알림벨 / CCTV
	IntrusionService.onEnter(function(thief, plot)
		local owner = plot.owner
		if not owner then
			return
		end
		if isInvisible(thief) then
			return -- 👻 투명 물약: 알림벨·CCTV 에 안 걸림
		end
		local stage = HouseService.getStage(plot)
		if HouseStages.has(stage, "doorbell") then
			notify(owner, string.format("🔔 딩동! %s님이 집에 들어왔어요!", thief.DisplayName), "fail")
			notify(thief, "🔔 딩동! 집주인에게 알림이 갔어요", "info")
		end
		if HouseStages.has(stage, "cctv") then
			cctvPing(owner, thief)
		end
	end)

	-- 단계가 바뀌면 경비견 생성/제거
	HouseService.onStageChanged(function(plot, stage)
		removeDog(plot)
		-- 컴퓨터 이웃은 직접 잡으러 다니니까 경비견은 없음 (둘 다 있으면 처음 온 사람에게 너무 어려움)
		local allowed = Config.NEIGHBOR_DOG or not NeighborService.isNeighbor(plot.owner)
		if stage >= 0 and plot.owner and allowed and HouseStages.has(stage, "dog") then
			dogs[plot] = buildDog(plot)
		end
	end)

	local cctvTimer = 0
	RunService.Heartbeat:Connect(function(dt)
		-- 경비견은 매 프레임 부드럽게
		for _, dog in pairs(dogs) do
			if dog.model.Parent then
				updateDog(dog, dt)
			end
		end

		-- CCTV 주기 검사
		cctvTimer += dt
		if cctvTimer < 1 then
			return
		end
		cctvTimer = 0
		local now = os.clock()
		for _, plot in ipairs(PlotService.getAll()) do
			local owner = plot.owner
			if owner and HouseStages.has(HouseService.getStage(plot), "cctv") then
				for _, thief in ipairs(IntrusionService.getIntruders(plot)) do
					if now - (lastCctv[thief] or 0) >= Config.CCTV_INTERVAL and not isInvisible(thief) then
						cctvPing(owner, thief)
					end
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastCctv[player] = nil
	end)
end

return SecurityService
