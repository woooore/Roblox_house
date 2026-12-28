--[[
	SeasonClient: 내 화면에만 보이는 계절 효과.

	- ❄️ 겨울·크리스마스: 눈이 내림
	- 🌸 봄: 벚꽃잎 / 🍁 가을: 낙엽이 흩날림
	- 🌻 여름: 밤에 반딧불이
	- 🎄 전구 깜빡임 ("TwinkleLight" 태그)
	- 지붕 밑에 들어가면 멈춤 (집 안에 눈이 내리지 않게)
]]

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Seasons = require(ReplicatedStorage.Shared.Seasons)

local player = Players.LocalPlayer

local SeasonClient = {}

local FLAKE_COUNT = 40 -- 흩날리는 꽃잎/낙엽 수
local FLAKE_RADIUS = 45
local SOFT_DOT = "rbxasset://textures/particles/smoke_main.dds" -- 로블록스에 들어있는 부드러운 점

type Flake = {
	part: Part,
	position: Vector3,
	fall: number,
	phase: number,
	spin: number,
}

local function makeEmitter(name: string, size: Vector3): (Part, ParticleEmitter)
	local holder = Instance.new("Part")
	holder.Name = name
	holder.Anchored = true
	holder.CanCollide = false
	holder.CanQuery = false
	holder.CanTouch = false
	holder.Transparency = 1
	holder.Size = size
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SOFT_DOT
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Enabled = false
	emitter.Parent = holder
	return holder, emitter
end

-- 머리 위에 지붕이 있는지 (나뭇잎처럼 안 부딪히는 건 무시)
local function isCovered(position: Vector3): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
	params.RespectCanCollide = true
	return Workspace:Raycast(position, Vector3.new(0, 80, 0), params) ~= nil
end

SeasonClient.isCovered = isCovered -- EventScene 도 씀

function SeasonClient.start()
	local folder = Instance.new("Folder")
	folder.Name = "SeasonEffects"
	folder.Parent = Workspace

	local snowPart, snow = makeEmitter("Snow", Vector3.new(110, 1, 110))
	snow.Rate = 160 -- 눈의 양 (1초에 내리는 눈송이 수)
	snow.Lifetime = NumberRange.new(6, 8)
	snow.Speed = NumberRange.new(7, 11)
	snow.SpreadAngle = Vector2.new(14, 14)
	snow.Size = NumberSequence.new(0.55)
	snow.Transparency = NumberSequence.new(0.05)
	snow.Color = ColorSequence.new(Color3.new(1, 1, 1))
	snow.LightEmission = 0.4
	snow.LightInfluence = 0.4
	snowPart.Parent = folder

	local bugPart, bugs = makeEmitter("Fireflies", Vector3.new(70, 8, 70))
	bugs.Rate = 10
	bugs.Lifetime = NumberRange.new(4, 6)
	bugs.Speed = NumberRange.new(0.5, 1.5)
	bugs.SpreadAngle = Vector2.new(180, 180)
	bugs.Size = NumberSequence.new(0.45)
	bugs.Color = ColorSequence.new(Color3.fromRGB(215, 255, 110))
	bugs.LightEmission = 1
	bugs.LightInfluence = 0
	bugs.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0),
		NumberSequenceKeypoint.new(0.7, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	bugPart.Parent = folder

	local random = Random.new()
	local flakes: { Flake } = {}
	local season = Seasons.current()
	local covered = false

	-- 카메라 주변 아무 곳에 다시 띄움
	local function respawn(flake: Flake, origin: Vector3, anyHeight: boolean)
		flake.position = Vector3.new(
			origin.X + random:NextNumber(-FLAKE_RADIUS, FLAKE_RADIUS),
			math.max(origin.Y, 5) + (if anyHeight then random:NextNumber(-5, 22) else random:NextNumber(14, 22)),
			origin.Z + random:NextNumber(-FLAKE_RADIUS, FLAKE_RADIUS)
		)
	end

	local function setSeason()
		season = Seasons.current()
		for _, flake in ipairs(flakes) do
			flake.part:Destroy()
		end
		table.clear(flakes)
		snow:Clear()
		bugs:Clear()
		local colors = season.falling
		local camera = Workspace.CurrentCamera
		if not colors or not camera then
			return
		end
		for i = 1, FLAKE_COUNT do
			local p = Instance.new("Part")
			p.Name = "Flake"
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Size = Vector3.new(0.55, 0.05, 0.4)
			p.Color = colors[i % #colors + 1]
			p.Material = Enum.Material.SmoothPlastic
			p.Parent = folder
			local flake: Flake = {
				part = p,
				position = Vector3.zero,
				fall = random:NextNumber(2.5, 4.5),
				phase = random:NextNumber(0, math.pi * 2),
				spin = random:NextNumber(1, 2.5),
			}
			respawn(flake, camera.CFrame.Position, true)
			table.insert(flakes, flake)
		end
	end
	setSeason()
	Workspace:GetAttributeChangedSignal("Season"):Connect(setSeason)

	RunService.RenderStepped:Connect(function(dt)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local origin = camera.CFrame.Position
		if season.snow then
			snowPart.CFrame = CFrame.new(origin + Vector3.new(0, 30, 0))
		elseif season.fireflies then
			bugPart.CFrame = CFrame.new(origin.X, 5, origin.Z)
		end
		if #flakes == 0 then
			return
		end

		local now = os.clock()
		local parts: { BasePart }, cframes: { CFrame } = {}, {}
		for _, flake in ipairs(flakes) do
			flake.position += Vector3.new(1.2 + math.sin(now + flake.phase) * 1.8, -flake.fall, math.cos(now * 0.8 + flake.phase) * 1.8) * dt
			local offset = flake.position - origin
			if flake.position.Y < 0.2 or math.abs(offset.X) > FLAKE_RADIUS + 5 or math.abs(offset.Z) > FLAKE_RADIUS + 5 then
				respawn(flake, origin, false)
			end
			local turn = now * flake.spin + flake.phase
			table.insert(parts, flake.part)
			-- 지붕 밑이면 안 보이는 곳으로 치움
			table.insert(cframes, if covered then CFrame.new(0, -200, 0) else CFrame.new(flake.position) * CFrame.Angles(turn, turn * 0.7, math.sin(turn)))
		end
		Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
	end)

	-- 지붕 확인 + 켜고 끄기
	task.spawn(function()
		while true do
			local camera = Workspace.CurrentCamera
			local character = player.Character
			local head = character and character:FindFirstChild("Head")
			covered = (camera ~= nil and isCovered(camera.CFrame.Position)) or (head ~= nil and head:IsA("BasePart") and isCovered(head.Position))
			local snowing = season.snow and not covered
			if snow.Enabled and not snowing then
				snow:Clear() -- 이미 떠 있는 눈도 바로 치움
			end
			snow.Enabled = snowing
			local glowing = season.fireflies and not covered and Config.isNight(Lighting.ClockTime)
			if bugs.Enabled and not glowing then
				bugs:Clear()
			end
			bugs.Enabled = glowing
			task.wait(0.2)
		end
	end)

	-- 전구 깜빡임: 색을 하나씩 돌림
	local original: { [BasePart]: Color3 } = {}
	CollectionService:GetInstanceRemovedSignal("TwinkleLight"):Connect(function(instance)
		original[instance :: BasePart] = nil
	end)
	task.spawn(function()
		local step = 0
		while true do
			task.wait(0.7)
			step += 1
			for i, instance in ipairs(CollectionService:GetTagged("TwinkleLight")) do
				local bulb = instance :: BasePart
				local base = original[bulb]
				if not base then
					base = bulb.Color
					original[bulb] = base
				end
				bulb.Color = if (i + step) % 3 == 0 then base:Lerp(Color3.new(0, 0, 0), 0.65) else base
			end
		end
	end)
end

return SeasonClient
