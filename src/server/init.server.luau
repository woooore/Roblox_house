--[[
	서버 시작점. 각 서비스를 초기화하고 플레이어 접속/퇴장을 연결함.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Services = script.Services
local DataService = require(Services.DataService)
local PlotService = require(Services.PlotService)
local IntrusionService = require(Services.IntrusionService)

-- 클라이언트 통신용 RemoteEvent
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local notifyRemote = Instance.new("RemoteEvent")
notifyRemote.Name = "Notify"
notifyRemote.Parent = remotes
remotes.Parent = ReplicatedStorage

-- 화면에 알림 띄우기. kind: "info" | "success" | "fail" | "level"
local function notify(player: Player, message: string, kind: string?)
	notifyRemote:FireClient(player, message, kind or "info")
end

DataService.init()
PlotService.init()
IntrusionService.init(notify)

local function sendHome(player: Player)
	local plot = PlotService.getPlotOf(player)
	local character = player.Character
	if plot and character then
		character:PivotTo(PlotService.getSpawnCFrame(plot))
	end
end

local function onPlayerAdded(player: Player)
	player.CharacterAdded:Connect(function(character)
		-- 캐릭터가 월드에 완전히 들어온 뒤 이동
		if not character.Parent then
			character.AncestryChanged:Wait()
		end
		task.defer(sendHome, player)
	end)

	DataService.load(player)
	if player.Parent == nil then
		return
	end

	PlotService.assign(player)
	sendHome(player)
	notify(player, "환영해요! 여기가 당신의 집터예요 🐶", "info")
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

Players.PlayerRemoving:Connect(function(player)
	PlotService.release(player)
end)
