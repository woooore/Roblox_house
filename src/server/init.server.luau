--[[
	서버 시작점. 각 서비스를 초기화하고 플레이어 접속/퇴장을 연결함.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Services = script.Services
local DataService = require(Services.DataService)
local PlotService = require(Services.PlotService)
local TownService = require(Services.TownService)
local SeasonService = require(Services.SeasonService)
local FurnitureService = require(Services.FurnitureService)
local MarketService = require(Services.MarketService)
local IntrusionService = require(Services.IntrusionService)
local HideService = require(Services.HideService)
local HouseService = require(Services.HouseService)
local SecurityService = require(Services.SecurityService)
local MonetizationService = require(Services.MonetizationService)
local PotionService = require(Services.PotionService)
local DayNightService = require(Services.DayNightService)
local MountService = require(Services.MountService)
local MountShopService = require(Services.MountShopService)
local SellService = require(Services.SellService)
local PerkService = require(Services.PerkService)
local EasterEggService = require(Services.EasterEggService)
local NeighborService = require(Services.NeighborService)
local GiftService = require(Services.GiftService)
local IncomeService = require(Services.IncomeService)
local FriendService = require(Services.FriendService)
local EventService = require(Services.EventService)

-- 클라이언트 통신용 RemoteEvent
local remotes = Instance.new("Folder")
remotes.Name = "Remotes"

local function makeRemote(name: string): RemoteEvent
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = remotes
	return remote
end

local notifyRemote = makeRemote("Notify") -- 서버 → 클라: 알림 띄우기
local dropRemote = makeRemote("DropItem") -- 클라 → 서버: 들고 있는 가구 내려놓기
local exitHideRemote = makeRemote("ExitHide") -- 클라 → 서버: 숨은 곳에서 나오기
local cctvRemote = makeRemote("CctvPing") -- 서버 → 집주인: CCTV에 찍힌 도둑 표시
local buyRemote = makeRemote("BuyConveyor") -- 클라 → 서버: 회전 마트 벨트 위 가구 구매
local decorateRemote = makeRemote("Decorate") -- 클라 → 서버: 집 꾸미기 (색 바꾸기, 스티커)
local tintRemote = makeRemote("FurnitureTint") -- 양방향: 가구 🎨 색 고르기 창 열기 / 색 바꾸기
local studioTestRemote = makeRemote("StudioTestProduct") -- Studio 테스트용 상품 바로 지급
local mountRemote = makeRemote("Mount") -- 클라 → 서버: 🦁 탈것 사기/팔기/타기/내리기
local attendanceRemote = makeRemote("Attendance") -- 서버 → 클라: 📅 출석 달력 띄우기
local giftRemote = makeRemote("Gift") -- 서버 → 클라: 🎁 뽑기 결과 / 서버 전체 알림
remotes.Parent = ReplicatedStorage

-- 화면에 알림 띄우기. kind: "info" | "success" | "fail" | "level"
local function notify(player: Player, message: string, kind: string?)
	if NeighborService.isNeighbor(player) then
		-- 컴퓨터 이웃은 화면이 없음. Studio 에서만 집주인이 받을 알림을 테스트하는 사람에게 보여줌
		if RunService:IsStudio() then
			notifyRemote:FireAllClients(string.format("👀 [집주인 화면] %s", message), "info")
		end
		return
	end
	notifyRemote:FireClient(player, message, kind or "info")
end

DataService.init()
TownService.init()
PlotService.init()
FurnitureService.init(notify, dropRemote, tintRemote)
HideService.init(notify, exitHideRemote) -- loadPlot 전에 초기화해야 가구에 숨기 프롬프트가 붙음
MarketService.init(notify, buyRemote)
SellService.init(notify)
SeasonService.init() -- 마을·집터·판매소가 다 지어진 뒤에
IntrusionService.init(notify)
HouseService.init(notify, decorateRemote)
SecurityService.init(notify, cctvRemote)
PotionService.init(notify)
MonetizationService.init(notify, studioTestRemote)
DayNightService.init()
MountService.init(notify, mountRemote)
MountShopService.init()
PerkService.init()
EasterEggService.init()
GiftService.init(notify, giftRemote)
IncomeService.init()
FriendService.init(notify)
EventService.init(notify)
NeighborService.init(notify) -- 플레이어가 집터를 받기 전에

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
	if player.Parent == nil or not DataService.get(player) then
		return
	end
	MonetizationService.loadPasses(player)
	if player.Parent == nil or not DataService.get(player) then
		return -- 확인하는 사이에 나감 (집터를 주면 주인 없는 집이 계속 남음)
	end
	MountService.loadPlayer(player)

	local plot = PlotService.assign(player)
	if not plot and NeighborService.moveOut() then
		plot = PlotService.assign(player) -- 컴퓨터 이웃이 이사 가면서 비운 집터
	end
	if not plot then
		-- 서버 최대 인원이 집터(12)보다 많을 때: 자리가 날 때까지 기다림
		notify(player, "지금은 빈 집터가 없어요. 자리가 나면 바로 집을 드릴게요!", "info")
		while not plot do
			task.wait(3)
			if player.Parent == nil or not DataService.get(player) then
				return
			end
			plot = PlotService.assign(player)
		end
	end
	if plot then
		FurnitureService.loadPlot(player, plot)
		HouseService.build(plot)
		player:SetAttribute("HouseStage", HouseService.getStage(plot))
	end
	sendHome(player)
	notify(player, "환영해요! 여기가 당신의 집이에요 🏠 마을 가운데 마트에서 가구를, 그 옆 광장에서 🦁 탈것을 코인으로 사보세요", "info")

	EventService.greet(player)

	-- 📅 10일 출석 선물 (받은 날에만 달력을 띄움)
	local reward, days = DataService.claimDaily(player)
	if reward > 0 then
		attendanceRemote:FireClient(player, days, reward)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, player)
end

local leaving: { [Player]: boolean } = {}
local function onPlayerLeaving(player: Player)
	if leaving[player] then
		return
	end
	leaving[player] = true
	FurnitureService.onPlayerRemoving(player)
	local plot = PlotService.getPlotOf(player)
	if plot then
		FurnitureService.clearPlot(plot)
		HouseService.clear(plot)
	end
	PlotService.release(player)
	-- 가구 정리가 끝난 뒤 저장 (순서 중요)
	DataService.release(player)
	leaving[player] = nil
end
Players.PlayerRemoving:Connect(onPlayerLeaving)

-- 서버가 닫힐 때(업데이트 등): 들고 있던 가구를 주인에게 돌려주고 전원 저장
game:BindToClose(function()
	FurnitureService.returnAll()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerLeaving, player)
	end
	local started = os.clock()
	while next(leaving) and os.clock() - started < 25 do
		task.wait(0.1)
	end
end)
