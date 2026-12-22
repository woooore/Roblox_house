--[[
	EasterEggService: 🦆 비밀 이스터에그 "잠자는 황금 오리".

	찾는 법 (게임 안에서는 안 알려줌):
	1. 마을 북서쪽 끝, 나무에 둘러싸인 돌판 위에 작은 오리가 있음 (MapLayout.SECRET)
	2. 낮에는 "Zzz..." 자고 있음. 밤(19시~6시)이 되면 눈이 빛남
	3. 밤에 돌판 위에서 점프 5번 → 한 번 뛸 때마다 "꽥!"
	4. 오리가 거대해지면서 동전이 터지고, 계정당 딱 한 번 Config.EGG_REWARD 코인

	- 점프는 서버가 캐릭터 높이로 셈 (클라이언트가 속일 수 있는 신호는 안 씀)
	- 이미 받은 사람도 연출은 다시 볼 수 있음 (영상 찍기용). 코인은 안 줌
]]

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local Util = require(ReplicatedStorage.Shared.Util)
local DataService = require(script.Parent.DataService)

type Visit = {
	baseY: number, -- 돌판에 서 있을 때 높이
	airborne: boolean,
	count: number,
	lastJump: number,
}

local EasterEggService = {}

local FLAG = "Egg_GoldenDuck" -- 계정당 한 번 기록 이름
local PLATE_RADIUS = 7
local JUMPS_NEEDED = 5
local JUMP_TIMEOUT = 4 -- 이 시간 안에 다시 안 뛰면 처음부터 (초)
local BIG_SCALE = 6
local GOLD = Color3.fromRGB(255, 205, 50)

local notify: (player: Player, message: string, kind: string?) -> () = function() end
local visits: { [Player]: Visit } = {}
local busy = false -- 거대 오리 연출 중

local center = Vector3.new(MapLayout.SECRET.x, 0, MapLayout.SECRET.z)
local duckBase = CFrame.lookAt(center + Vector3.new(0, 0.4, 0), Vector3.new(0, 0.4, 0)) -- 마을 쪽을 봄

local folder: Folder
local duck: Model
local eyes: { BasePart } = {}
local bubble: TextLabel
local burst: ParticleEmitter
local sound: Sound

local function makePart(parent: Instance, props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

local function buildDuck()
	duck = Instance.new("Model")
	duck.Name = "Duck"
	local ball = Enum.PartType.Ball
	local body = makePart(duck, {
		Name = "Body",
		Shape = ball,
		Size = Vector3.new(2, 2, 2),
		CFrame = duckBase * CFrame.new(0, 0.9, 0),
		Color = GOLD,
	})
	makePart(duck, { Name = "Head", Shape = ball, Size = Vector3.new(1.3, 1.3, 1.3), CFrame = duckBase * CFrame.new(0, 2.2, -0.5), Color = GOLD })
	makePart(duck, { Name = "Beak", Size = Vector3.new(0.6, 0.2, 0.6), CFrame = duckBase * CFrame.new(0, 2.1, -1.3), Color = Color3.fromRGB(255, 120, 30) })
	makePart(duck, { Name = "Tail", Size = Vector3.new(0.7, 0.3, 0.7), CFrame = duckBase * CFrame.new(0, 1.3, 1) * CFrame.Angles(math.rad(35), 0, 0), Color = GOLD })
	for _, x in ipairs({ -1, 1 }) do
		makePart(duck, { Name = "Wing", Size = Vector3.new(0.3, 0.8, 1.2), CFrame = duckBase * CFrame.new(x * 0.95, 1, 0.1), Color = Color3.fromRGB(240, 180, 40) })
		table.insert(eyes, makePart(duck, { Name = "Eye", Shape = ball, Size = Vector3.new(0.25, 0.25, 0.25), CFrame = duckBase * CFrame.new(x * 0.35, 2.4, -1.05), Color = Color3.new(0, 0, 0) }))
	end
	duck.WorldPivot = duckBase -- 발밑 기준으로 커지고 통통 튐

	local gui = Instance.new("BillboardGui")
	gui.Name = "Bubble"
	gui.Size = UDim2.fromOffset(200, 50)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
	gui.MaxDistance = 40
	gui.AlwaysOnTop = true -- 거대해져도 글자가 몸에 안 가려지게
	bubble = Instance.new("TextLabel")
	bubble.Size = UDim2.fromScale(1, 1)
	bubble.BackgroundTransparency = 1
	bubble.Font = Enum.Font.GothamBlack
	bubble.TextScaled = true
	bubble.TextColor3 = Color3.new(1, 1, 1)
	bubble.TextStrokeTransparency = 0.2
	bubble.Text = ""
	bubble.Parent = gui
	gui.Parent = body

	burst = Instance.new("ParticleEmitter")
	burst.Enabled = false
	burst.Color = ColorSequence.new(GOLD)
	burst.LightEmission = 1
	burst.Size = NumberSequence.new(1.5, 0)
	burst.Lifetime = NumberRange.new(1, 2.5)
	burst.Speed = NumberRange.new(15, 35)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Parent = body

	sound = Instance.new("Sound")
	sound.SoundId = "rbxasset://sounds/electronicpingshort.wav" -- 로블록스 기본 내장음 (따로 업로드 필요 없음)
	sound.Volume = 1
	sound.RollOffMaxDistance = 120
	sound.Parent = body

	duck.Parent = folder
end

local function setAwake(awake: boolean)
	for _, eye in ipairs(eyes) do
		eye.Color = if awake then Color3.fromRGB(120, 255, 255) else Color3.new(0, 0, 0)
		eye.Material = if awake then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
	if not busy then
		bubble.Text = if awake then "..." else "Zzz..."
	end
end

local function ping(speed: number)
	sound.PlaybackSpeed = speed
	sound:Play()
end

-- 오리가 살짝 폴짝 + 꽥
local function hop(count: number)
	bubble.Text = string.rep("꽥", count) .. "!"
	ping(0.8 + count * 0.2)
	burst:Emit(count * 4)
	task.spawn(function()
		for step = 1, 8 do
			if busy then
				return
			end
			duck:PivotTo(duckBase * CFrame.new(0, math.sin(step / 8 * math.pi) * (0.5 + count * 0.3), 0))
			task.wait(0.03)
		end
	end)
end

local function spawnCoins()
	for _ = 1, 30 do
		local coin = makePart(folder, {
			Name = "Coin",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 1.4, 1.4),
			CFrame = CFrame.new(center + Vector3.new(0, 9, 0)) * CFrame.Angles(math.random() * 6, math.random() * 6, 0),
			Color = GOLD,
			Material = Enum.Material.Neon,
			Anchored = false,
			CanTouch = false,
		})
		coin.AssemblyLinearVelocity = Vector3.new(math.random(-35, 35), math.random(50, 85), math.random(-35, 35))
		Debris:AddItem(coin, 4) -- 충돌이 없어서 땅으로 스며들며 사라짐
	end
end

local function reward(player: Player)
	if DataService.markOnce(player, FLAG) then
		DataService.addMoney(player, Config.EGG_REWARD)
		task.spawn(DataService.save, player) -- 한 번뿐이라 바로 저장
		notify(player, string.format("🦆 비밀 발견! 황금 오리가 %s %s을(를) 줬어요!", Util.formatNumber(Config.EGG_REWARD), Config.CURRENCY_NAME), "level")
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player then
				notify(other, string.format("🦆 %s님이 마을의 비밀을 발견했어요...!", player.DisplayName), "level")
			end
		end
	else
		notify(player, "🦆 꽥! (선물은 계정당 한 번만 받을 수 있어요)", "info")
	end
end

local function finale(player: Player)
	busy = true
	bubble.Text = "꽥꽥!!!"
	-- 점점 거대해짐
	for step = 1, 30 do
		local t = step / 30
		duck:ScaleTo(1 + (BIG_SCALE - 1) * t * t)
		duck:PivotTo(duckBase * CFrame.Angles(0, t * t * math.pi * 4, 0))
		if step % 5 == 0 then
			ping(0.6 + t * 1.6)
		end
		task.wait(0.04)
	end
	burst:Emit(150)
	spawnCoins()
	ping(0.5)
	if player.Parent then
		reward(player)
	end
	-- 거대한 채로 통통
	for step = 1, 90 do
		duck:PivotTo(duckBase * CFrame.new(0, math.abs(math.sin(step / 10)) * 4, 0) * CFrame.Angles(0, step / 14, 0))
		if step % 30 == 0 then
			spawnCoins()
		end
		task.wait(0.04)
	end
	-- 다시 작아짐
	for step = 1, 15 do
		duck:ScaleTo(BIG_SCALE + (1 - BIG_SCALE) * step / 15)
		task.wait(0.03)
	end
	duck:ScaleTo(1)
	duck:PivotTo(duckBase)
	busy = false
	setAwake(Config.isNight(Lighting.ClockTime))
end

local function checkPlayer(player: Player, night: boolean)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local offset = if root then root.Position - center else nil
	if not root or not offset or not night or Vector2.new(offset.X, offset.Z).Magnitude > PLATE_RADIUS then
		visits[player] = nil
		return
	end

	local y = root.Position.Y
	local visit = visits[player]
	if not visit then
		visits[player] = { baseY = y, airborne = false, count = 0, lastJump = 0 }
		return
	end
	if y < visit.baseY then
		visit.baseY = y
	end
	if visit.count > 0 and os.clock() - visit.lastJump > JUMP_TIMEOUT then
		visit.count = 0
		bubble.Text = "..."
	end

	local height = y - visit.baseY
	if visit.airborne then
		if height < 1 then
			visit.airborne = false
		end
	elseif height > 2 then
		visit.airborne = true
		visit.count += 1
		visit.lastJump = os.clock()
		if visit.count >= JUMPS_NEEDED then
			visit.count = 0
			task.spawn(finale, player)
		else
			hop(visit.count)
		end
	end
end

function EasterEggService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn

	folder = Instance.new("Folder")
	folder.Name = "OldStone" -- 이름으로 들키지 않게
	makePart(folder, {
		Name = "Plate",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.4, PLATE_RADIUS * 2, PLATE_RADIUS * 2),
		CFrame = CFrame.new(center + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = Color3.fromRGB(125, 125, 120),
		Material = Enum.Material.Cobblestone,
		CanCollide = true,
	})
	buildDuck()
	folder.Parent = Workspace

	local wasNight: boolean? = nil
	local timer = 0
	RunService.Heartbeat:Connect(function(dt)
		timer += dt
		if timer < 0.05 then
			return
		end
		timer = 0
		local night = Config.isNight(Lighting.ClockTime)
		if night ~= wasNight then
			wasNight = night
			setAwake(night)
		end
		if busy then
			return
		end
		for _, player in ipairs(Players:GetPlayers()) do
			if player:GetAttribute("DataLoaded") and not busy then
				checkPlayer(player, night)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		visits[player] = nil
	end)
end

return EasterEggService
