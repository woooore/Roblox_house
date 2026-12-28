--[[
	EventService: 🎉 토요일 이벤트 시작·끝 (일정은 src/shared/Events.luau). 한 번에 하나만 열림.

	- 👑 crown    : CrownEvent
	- 🌟 golden   : 마트 진열은 Conveyor 가 시간을 보고 스스로 바꿈
	- 🛸 ufo      : 5분마다 길 위에 UFO 가 와서 한정 가구를 떨어뜨림 (여기서 처리)
	- 🌙 blackout : 밤 고정은 DayNightService, 침입 수익은 Monetization, 한정 가구는 Conveyor
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Events = require(ReplicatedStorage.Shared.Events)
local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local FurnitureBuilder = require(ReplicatedStorage.Shared.FurnitureBuilder)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local FurnitureService = require(script.Parent.FurnitureService)
local CrownEvent = require(script.Parent.CrownEvent)

local EventService = {}

local UFO_INTERVAL = 300
local UFO_FIRST = 20 -- 시작하고 첫 UFO 까지
local UFO_HOVER = 8 -- 도착해서 떨어뜨리기까지
local UFO_HEIGHT = 34
local UFO_ITEMS = { "alien_statue", "alien_crystal", "space_bed" }
local UFO_GOLD_CHANCE = 0.15

local random = Random.new()
local active: Events.Event? = nil
local WARN_SECONDS = { 60, 600, 1800 } -- 시작 1분·10분·30분 전에 알림
local warned = ""
local nextUfo = 0

local notify: (player: Player, message: string, kind: string?) -> () = function() end

local function notifyAll(message: string, kind: string)
	for _, player in ipairs(Players:GetPlayers()) do
		notify(player, message, kind)
	end
end

local function dropFromUfo()
	local road = MapLayout.ROADS[random:NextInteger(1, #MapLayout.ROADS)]
	local spot = Vector3.new(
		road.x + random:NextNumber(-0.45, 0.45) * road.sizeX,
		0,
		road.z + random:NextNumber(-0.45, 0.45) * road.sizeZ
	)
	notifyAll("🛸 UFO가 나타났어요! 초록 빛 아래로 달려가세요!", "level")

	local ufo = FurnitureBuilder.build(FurnitureCatalog.get("ufo") :: FurnitureCatalog.ItemDef)
	ufo.Name = "EventUfo"
	FurnitureBuilder.setPlaced(ufo)
	ufo:ScaleTo(3)
	ufo:PivotTo(CFrame.new(spot + Vector3.new(0, UFO_HEIGHT, 0)))
	local beam = Instance.new("Part")
	beam.Name = "Beam"
	beam.Shape = Enum.PartType.Cylinder
	beam.Size = Vector3.new(UFO_HEIGHT, 10, 10)
	beam.CFrame = CFrame.new(spot + Vector3.new(0, UFO_HEIGHT / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	beam.Color = Color3.fromRGB(120, 255, 140)
	beam.Material = Enum.Material.Neon
	beam.Transparency = 0.65
	beam.Anchored = true
	beam.CanCollide = false
	beam.CanTouch = false
	beam.CanQuery = false
	beam.Parent = ufo
	ufo.Parent = Workspace

	task.wait(UFO_HOVER)
	local id = UFO_ITEMS[random:NextInteger(1, #UFO_ITEMS)]
	local def = FurnitureCatalog.get(id, if random:NextNumber() < UFO_GOLD_CHANCE then "gold" else nil)
	if def then
		FurnitureService.spawnDropped(def, spot)
		notifyAll(string.format("🛸 %s이(가) 떨어졌어요! 먼저 줍는 사람이 임자!", def.name), "level")
	end
	TweenService:Create(beam, TweenInfo.new(1.5), { Transparency = 1 }):Play()
	task.wait(2)
	ufo:Destroy()
end

local function stop(event: Events.Event)
	if event.id == "crown" then
		CrownEvent.stop()
	end
	notifyAll("🎉 이벤트가 끝났어요! 다음 일정은 마트 앞 📢 게시판에 있어요", "info")
end

local function start(event: Events.Event)
	notifyAll(string.format("🎉 이벤트 시작! %s", event.name), "level")
	if event.id == "crown" then
		CrownEvent.start()
	elseif event.id == "ufo" then
		nextUfo = os.clock() + UFO_FIRST
	end
end

local function check()
	local now = Workspace:GetServerTimeNow()
	local event = Events.current(now)
	if event ~= active then
		local previous = active
		active = event
		if previous then
			stop(previous)
		end
		if event then
			start(event)
		end
	end
	if active then
		if active.id == "ufo" and os.clock() >= nextUfo then
			nextUfo = os.clock() + UFO_INTERVAL
			task.spawn(dropFromUfo)
		end
		return
	end
	local upcoming, startsAt = Events.next(now)
	local left = startsAt - now
	for _, limit in ipairs(WARN_SECONDS) do
		if left <= limit then
			local key = string.format("%d/%d", startsAt, limit)
			if warned ~= key then
				warned = key
				notifyAll(string.format("⏰ %d분 뒤 이벤트 시작! %s", math.ceil(left / 60), upcoming.name), "level")
			end
			break
		end
	end
end

-- 들어온 사람에게: 지금 열려 있거나 하루 안에 열릴 이벤트 안내
function EventService.greet(player: Player)
	local now = Workspace:GetServerTimeNow()
	local event = Events.current(now)
	if event then
		notify(player, string.format("🔴 지금 이벤트 중! %s", event.name), "level")
		return
	end
	local upcoming, startsAt = Events.next(now)
	local left = math.floor(startsAt - now)
	if left <= 86400 then
		notify(player, string.format("📢 %d시간 %d분 뒤에 이벤트가 열려요! %s", left // 3600, left % 3600 // 60, upcoming.name), "level")
	end
end

function EventService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn
	CrownEvent.init(notifyFn)
	local checkTimer, stepTimer = 1, 0
	RunService.Heartbeat:Connect(function(dt)
		checkTimer += dt
		stepTimer += dt
		if checkTimer >= 1 then
			checkTimer = 0
			check()
		end
		if stepTimer >= 0.1 then
			local step = stepTimer
			stepTimer = 0
			if active and active.id == "crown" then
				CrownEvent.step(step)
			end
		end
	end)
end

return EventService
