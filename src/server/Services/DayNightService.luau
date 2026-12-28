--[[
	DayNightService: 🌞 낮 / 🌙 밤.

	- Config.DAY_LENGTH_MINUTES 분마다 하루가 지나감 (기본 12분)
	- 밤(19시~6시)에는 어두워지고 가로등이 켜짐 → 집 안 조명(스탠드 등)이 빛남
	- 밤에는 침입 수익 1.5배 (IntrusionService 가 Config.isNight 로 확인)
	- Lighting.ClockTime 은 자동으로 모든 클라이언트에 복제됨
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Events = require(ReplicatedStorage.Shared.Events)

local DayNightService = {}

local START_HOUR = 9 -- 서버 시작 시각 (아침 9시)

local function setStreetLights(on: boolean)
	local town = Workspace:FindFirstChild("Town")
	if not town then
		return
	end
	for _, descendant in ipairs(town:GetDescendants()) do
		if descendant:IsA("PointLight") then
			descendant.Enabled = on
		elseif descendant:IsA("BasePart") and descendant.Name == "LampHead" then
			descendant.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
	end
end

function DayNightService.init()
	Lighting.ClockTime = START_HOUR
	-- 밤에도 너무 깜깜하지 않게
	Lighting.OutdoorAmbient = Color3.fromRGB(110, 110, 130)
	Lighting.Brightness = 2

	local hoursPerSecond = 24 / (Config.DAY_LENGTH_MINUTES * 60)
	local lightsOn: boolean? = nil
	RunService.Heartbeat:Connect(function(dt)
		-- 🌙 대정전 이벤트: 한밤중에 멈추고 가로등도 꺼짐
		local blackout = Events.isActive("blackout", Workspace:GetServerTimeNow())
		Lighting.ClockTime = if blackout then 0 else (Lighting.ClockTime + dt * hoursPerSecond) % 24
		local lights = Config.isNight(Lighting.ClockTime) and not blackout
		if lights ~= lightsOn then
			lightsOn = lights
			setStreetLights(lights)
		end
	end)
end

return DayNightService
