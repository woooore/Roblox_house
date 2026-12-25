--[[
	DataService: 플레이어 데이터(돈, 레벨, 경험치 등) 불러오기/저장.

	- 데이터는 서버에만 있고, 클라이언트는 플레이어 Attribute(Money, Level, Xp)로 값을 봄.
	- Studio에서 API 접근이 꺼져 있으면 저장 없이 기본값으로 플레이 (경고만 출력).
	- 불러오기에 실패한 플레이어는 저장하지 않음 (기존 데이터를 기본값으로 덮어쓰는 사고 방지).
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)

export type PlayerData = {
	Money: number,
	Level: number,
	Xp: number,
	HouseStage: number,
	HouseVersion: number, -- 집 단계 체계 버전 (옛 데이터 변환용)
	LastDailyDay: number, -- 마지막으로 출석 보상 받은 날 (UTC 기준 일 번호)
	DailyStreak: number, -- 연속 출석 일수
	Mounts: { string }, -- 가진 탈것 id 목록
	OnceFlags: { [string]: boolean }, -- 계정당 한 번짜리 기록 (이스터에그 보상, 스타터 팩 등)
	Furniture: { any },
	XpBoostUntil: number, -- 경험치 부스트 끝나는 시각 (os.time)
	ProcessedReceipts: { string }, -- 이미 지급한 결제 영수증 (중복 지급 방지)
	HouseLook: { [string]: any }, -- 집 꾸미기: wall/roof/floor 스킨 id, stickers 목록
}

type Profile = {
	data: PlayerData,
	canSave: boolean,
}

local DataService = {}

local profiles: { [Player]: Profile } = {}
local store: DataStore? = nil

local function defaultData(): PlayerData
	return {
		Money = Config.STARTING_MONEY,
		Level = 1,
		Xp = 0,
		HouseStage = 0,
		HouseVersion = HouseStages.DATA_VERSION,
		LastDailyDay = 0,
		DailyStreak = 0,
		Mounts = {},
		OnceFlags = {},
		Furniture = {},
		XpBoostUntil = 0,
		ProcessedReceipts = {},
		HouseLook = { wall = "", roof = "", floor = "", stickers = {} },
	}
end

local function keyFor(player: Player): string
	return "Player_" .. player.UserId
end

-- Studio 테스트용 무제한 코인
local function hasUnlimitedMoney(): boolean
	return Config.STUDIO_UNLIMITED_MONEY and RunService:IsStudio()
end

local function syncAttributes(player: Player, data: PlayerData)
	if typeof(player) ~= "Instance" then
		return -- 테스트용 가짜 집주인 (TestHouseService)
	end
	player:SetAttribute("UnlimitedMoney", if hasUnlimitedMoney() then true else nil)
	player:SetAttribute("Money", data.Money)
	player:SetAttribute("Level", data.Level)
	player:SetAttribute("Xp", data.Xp)
	player:SetAttribute("XpBoostUntil", data.XpBoostUntil)

	-- 플레이어 목록(오른쪽 위 탭)에 레벨·코인 표시
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local levelValue = Instance.new("IntValue")
		levelValue.Name = "레벨"
		levelValue.Parent = stats
		local moneyValue = Instance.new("IntValue")
		moneyValue.Name = "코인"
		moneyValue.Parent = stats
		stats.Parent = player
	end
	local levelStat = stats:FindFirstChild("레벨") :: IntValue
	local moneyStat = stats:FindFirstChild("코인") :: IntValue
	levelStat.Value = data.Level
	moneyStat.Value = math.min(data.Money, 2 ^ 31 - 1)
end

local function withRetries<T>(fn: () -> T, tries: number): (boolean, T | string)
	local lastErr
	for attempt = 1, tries do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		if attempt < tries then
			task.wait(attempt)
		end
	end
	return false, lastErr
end

function DataService.init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore를 쓸 수 없어요. 저장 없이 진행합니다:", result)
	end

	-- 주기적 자동 저장
	task.spawn(function()
		while true do
			task.wait(Config.AUTOSAVE_INTERVAL)
			for player in pairs(profiles) do
				task.spawn(DataService.save, player)
			end
		end
	end)

	-- 서버 종료 시 전원 저장
	game:BindToClose(function()
		local pending = 0
		for player in pairs(profiles) do
			pending += 1
			task.spawn(function()
				DataService.save(player)
				pending -= 1
			end)
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < 25 do
			task.wait(0.1)
		end
	end)
end

-- 데이터를 불러와서 캐시에 넣음 (yield 함)
function DataService.load(player: Player)
	local data = defaultData()
	local canSave = false

	if store then
		local ok, result = withRetries(function()
			return (store :: DataStore):GetAsync(keyFor(player))
		end, 3)

		if ok then
			canSave = true
			if type(result) == "table" then
				-- 새로 추가된 항목은 기본값으로 채움
				for key, value in pairs(result) do
					(data :: any)[key] = value
				end
				-- 옛날(5단계 시절) 집 단계 → 지금 단계 체계로 변환
				local version = result.HouseVersion or 1
				if version < 2 then
					data.HouseStage = HouseStages.LEGACY_MAP[result.HouseStage or 0] or 0
				end
				if version < 4 and type(data.HouseLook) == "table" then
					-- 집 위치·크기가 바뀌어서 예전 스티커 자리가 안 맞음 → 스티커만 초기화
					data.HouseLook.stickers = {}
				end
				data.HouseVersion = HouseStages.DATA_VERSION
			end
		else
			warn("[DataService] 불러오기 실패, 이번 접속은 저장하지 않음:", player.Name, result)
		end
	end

	if player.Parent == nil then
		return -- 불러오는 사이에 나감
	end

	profiles[player] = { data = data, canSave = canSave }
	syncAttributes(player, data)
	for key in pairs(data.OnceFlags) do
		player:SetAttribute(key, true)
	end
	player:SetAttribute("DataLoaded", true)
end

-- 테스트용 가짜 집주인의 데이터 (저장 안 함)
function DataService.loadTest(owner: any, values: { [string]: any })
	local data = defaultData()
	for key, value in pairs(values) do
		(data :: any)[key] = value
	end
	profiles[owner] = { data = data, canSave = false }
end

-- 저장. 성공했거나 저장이 꺼진 상태(Studio 등)면 true, 실패하면 false
function DataService.save(player: Player): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	if not profile.canSave or not store then
		return true
	end
	local ok, err = withRetries(function()
		(store :: DataStore):SetAsync(keyFor(player), profile.data, { player.UserId })
		return true
	end, 3)
	if not ok then
		warn("[DataService] 저장 실패:", player.Name, err)
		return false
	end
	return true
end

function DataService.release(player: Player)
	DataService.save(player)
	profiles[player] = nil
end

function DataService.get(player: Player): PlayerData?
	local profile = profiles[player]
	return profile and profile.data
end

function DataService.addMoney(player: Player, amount: number)
	local data = DataService.get(player)
	if not data then
		return
	end
	data.Money = math.max(0, data.Money + math.floor(amount))
	syncAttributes(player, data)
end

-- 돈이 충분하면 차감하고 true, 부족하면 아무것도 안 하고 false
function DataService.trySpend(player: Player, amount: number): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	if hasUnlimitedMoney() then
		return true -- 테스트 중: 돈이 줄지 않음
	end
	if data.Money < amount then
		return false
	end
	data.Money -= amount
	syncAttributes(player, data)
	return true
end

-- 출석 보상: 하루 한 번. 연속으로 오면 보상이 커짐 (7일까지)
-- 반환: 받은 코인, 연속 일수 (오늘 이미 받았으면 0, 연속 일수)
function DataService.claimDaily(player: Player): (number, number)
	local data = DataService.get(player)
	if not data then
		return 0, 0
	end
	local today = math.floor(os.time() / 86400)
	if data.LastDailyDay == today then
		return 0, data.DailyStreak
	end
	if data.LastDailyDay == today - 1 then
		data.DailyStreak = math.min((data.DailyStreak or 0) + 1, 7)
	else
		data.DailyStreak = 1
	end
	data.LastDailyDay = today
	local reward = Config.DAILY_REWARD_BASE * data.DailyStreak + Config.DAILY_REWARD_PER_LEVEL * data.Level
	if Monetization.hasPass(player, "VIP") then
		reward *= Monetization.VIP_DAILY
	end
	data.Money += reward
	syncAttributes(player, data)
	return reward, data.DailyStreak
end

-- 계정당 한 번짜리 기록. 처음이면 true, 이미 했으면(또는 데이터가 없으면) false
-- 기록은 데이터에 저장되고, 클라이언트는 같은 이름의 Attribute 로 볼 수 있음
function DataService.markOnce(player: Player, key: string): boolean
	local data = DataService.get(player)
	if not data or data.OnceFlags[key] then
		return false
	end
	data.OnceFlags[key] = true
	player:SetAttribute(key, true)
	return true
end

-- 경험치 2배 부스트 시간 추가 (남은 시간에 누적)
function DataService.addXpBoost(player: Player, seconds: number)
	local data = DataService.get(player)
	if not data then
		return
	end
	data.XpBoostUntil = math.max(os.time(), data.XpBoostUntil or 0) + seconds
	syncAttributes(player, data)
end

-- 경험치 추가 + 레벨업 처리. 레벨업 했으면 올라간 레벨 수를 반환.
function DataService.addXp(player: Player, amount: number): number
	local data = DataService.get(player)
	if not data then
		return 0
	end
	-- 게임패스/부스트 배수 적용
	data.Xp += math.floor(amount * Monetization.xpMultiplier(player, os.time()))
	local levelsGained = 0
	while data.Xp >= Config.xpToNext(data.Level) do
		data.Xp -= Config.xpToNext(data.Level)
		data.Level += 1
		levelsGained += 1
	end
	syncAttributes(player, data)
	return levelsGained
end

return DataService
