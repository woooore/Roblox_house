--[[
	DataService: 플레이어 데이터(돈, 레벨, 경험치 등) 불러오기/저장.

	- 데이터는 서버에만 있고, 클라이언트는 플레이어 Attribute(Money, Level, Xp)로 값을 봄.
	- Studio에서 API 접근이 꺼져 있으면 저장 없이 기본값으로 플레이 (경고만 출력).
	- 불러오기에 실패하면 저장하지 않음 (기존 데이터를 기본값으로 덮어쓰는 사고 방지).
	  실제 서버에서는 저장 안 되는 채로 놀거나 결제하지 않게 내보냄 → 다시 들어오면 됨.
	- 데이터 자물쇠(Lock): 한 번에 한 서버만 저장할 수 있음.
	  서버를 빨리 옮겨 다닐 때 옛날 기록을 읽어서 돈·가구가 사라지거나 복사되는 것을 막음.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)
local Languages = require(ReplicatedStorage.Shared.Languages)
local Rewards = require(ReplicatedStorage.Shared.Rewards)

export type PlayerData = {
	Money: number,
	Level: number,
	Xp: number,
	HouseStage: number,
	HouseVersion: number, -- 집 단계 체계 버전 (옛 데이터 변환용)
	LastDailyDay: number, -- 마지막으로 출석 보상 받은 날 (UTC 기준 일 번호)
	AttendDays: number, -- 10일 출석 선물을 받은 날 수 (0 ~ 10)
	LastGiftDay: number, -- 마지막으로 무료 뽑기를 한 날 (UTC 기준 일 번호)
	Mounts: { string }, -- 가진 탈것 id 목록
	OnceFlags: { [string]: boolean }, -- 계정당 한 번짜리 기록 (이스터에그 보상, 스타터 팩 등)
	Furniture: { any },
	XpBoostUntil: number, -- 경험치 부스트 끝나는 시각 (os.time)
	ShieldUntil: number, -- 도난 방지 끝나는 시각 (os.time)
	ProcessedReceipts: { string }, -- 이미 지급한 결제 영수증 (중복 지급 방지)
	HouseLook: { [string]: any }, -- 집 꾸미기: wall/roof/floor 스킨 id, stickers 목록
}

type Profile = {
	data: PlayerData,
	canSave: boolean,
	released: boolean?, -- 나가는 중 (저장하면서 자물쇠를 풂)
}

local DataService = {}

local profiles: { [Player]: Profile } = {}
local store: DataStore? = nil

local SERVER_ID = HttpService:GenerateGUID(false) -- 자물쇠에 적는 이 서버의 이름
local LOCK_TRIES, LOCK_WAIT = 8, 3 -- 다른 서버가 아직 저장 중이면 3초씩 8번까지 기다리고, 그래도 안 풀리면 넘겨받음

local function defaultData(): PlayerData
	return {
		Money = Config.STARTING_MONEY,
		Level = 1,
		Xp = 0,
		HouseStage = 0,
		HouseVersion = HouseStages.DATA_VERSION,
		LastDailyDay = 0,
		AttendDays = 0,
		LastGiftDay = 0,
		Mounts = {},
		OnceFlags = {},
		Furniture = {},
		XpBoostUntil = 0,
		ShieldUntil = 0,
		ProcessedReceipts = {},
		HouseLook = { wall = "", roof = "", floor = "", stickers = {} },
	}
end

-- 내보내기 (이 안내는 클라이언트 번역이 안 닿는 화면이라 서버에서 번역)
local function kick(player: Player, message: string)
	local language = Languages.fromLocale(player.LocaleId)
	player:Kick(if language == "ko" then message else Languages.translator(language)(message))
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
		return -- 컴퓨터 이웃 (NeighborService)
	end
	player:SetAttribute("UnlimitedMoney", if hasUnlimitedMoney() then true else nil)
	player:SetAttribute("Money", data.Money)
	player:SetAttribute("Level", data.Level)
	player:SetAttribute("Xp", data.Xp)
	player:SetAttribute("XpBoostUntil", data.XpBoostUntil)
	player:SetAttribute("ShieldUntil", data.ShieldUntil)
	player:SetAttribute("LastGiftDay", data.LastGiftDay) -- 오로라 (FreeGlow)

	-- 플레이어 목록(오른쪽 위 탭)에 레벨·코인 표시
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		local levelValue = Instance.new("IntValue")
		levelValue.Name = "Lv"
		levelValue.Parent = stats
		local moneyValue = Instance.new("IntValue")
		moneyValue.Name = "💰"
		moneyValue.Parent = stats
		stats.Parent = player
	end
	local levelStat = stats:FindFirstChild("Lv") :: IntValue
	local moneyStat = stats:FindFirstChild("💰") :: IntValue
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
		return DataStoreService:GetDataStore(Config.DATASTORE_NAME .. (if RunService:IsStudio() then "_Studio" else ""))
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
	-- 서버 종료 시 저장은 init.server.luau 에서 (가구 정리까지 끝낸 뒤 release)
end

-- 자물쇠를 잠그면서 읽기. 다른 서버가 쓰는 중이면 locked = true
local function readAndLock(player: Player, force: boolean): (boolean, any, boolean)
	local locked = false
	local ok, result = withRetries(function()
		return (store :: DataStore):UpdateAsync(keyFor(player), function(old)
			local value = if type(old) == "table" then old else {}
			local lock = value.Lock
			locked = not force and type(lock) == "table" and lock.id ~= SERVER_ID and os.time() - (lock.time or 0) < Config.LOCK_SECONDS
			if locked then
				return nil -- 아무것도 안 바꿈
			end
			value.Lock = { id = SERVER_ID, time = os.time() }
			return value, { player.UserId }
		end)
	end, 3)
	return ok, result, locked
end

-- 불러오는 사이에 나간 플레이어의 자물쇠 풀기
local function unlock(player: Player)
	pcall(function()
		(store :: DataStore):UpdateAsync(keyFor(player), function(old)
			if type(old) ~= "table" or type(old.Lock) ~= "table" or old.Lock.id ~= SERVER_ID then
				return nil
			end
			old.Lock = nil
			return old, { player.UserId }
		end)
	end)
end

-- 데이터를 불러와서 캐시에 넣음 (yield 함). 실패하면 profile 이 안 만들어짐
function DataService.load(player: Player)
	local data = defaultData()
	local canSave = false

	if store then
		local ok, result, locked = readAndLock(player, false)
		for attempt = 1, LOCK_TRIES do
			if not ok or not locked or player.Parent == nil then
				break
			end
			task.wait(LOCK_WAIT)
			ok, result, locked = readAndLock(player, attempt == LOCK_TRIES)
		end

		if ok then
			canSave = true
			if type(result) == "table" then
				-- 새로 추가된 항목은 기본값으로 채움
				for key, value in pairs(result) do
					if key ~= "Lock" then
						(data :: any)[key] = value
					end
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
		if canSave then
			unlock(player)
		end
		return -- 불러오는 사이에 나감
	end
	if not canSave and not RunService:IsStudio() then
		-- 이대로 놀면 전부 저장이 안 되므로 내보냄 (기존 기록은 그대로 있음)
		kick(player, "저장된 기록을 불러오지 못했어요. 다시 들어와 주세요!")
		return
	end

	profiles[player] = { data = data, canSave = canSave }
	syncAttributes(player, data)
	for key in pairs(data.OnceFlags) do
		player:SetAttribute(key, true)
	end
	player:SetAttribute("DataLoaded", true)
end

-- 컴퓨터 이웃의 데이터 (저장 안 함)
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
		return RunService:IsStudio() -- 실제 서버에서 저장이 안 되는 상태는 "실패"
	end
	local stolenLock = false
	local ok, err = withRetries(function()
		(store :: DataStore):UpdateAsync(keyFor(player), function(old)
			local lock = type(old) == "table" and old.Lock
			stolenLock = type(lock) ~= "table" or lock.id ~= SERVER_ID -- 불러올 때 잠갔으니 내 자물쇠가 있어야 정상
			if stolenLock then
				return nil -- 다른 서버가 넘겨받음 → 그쪽 기록을 덮어쓰지 않음
			end
			local value: any = table.clone(profile.data)
			value.Lock = if profile.released then nil else { id = SERVER_ID, time = os.time() }
			return value, { player.UserId }
		end)
		return true
	end, 3)
	if not ok then
		warn("[DataService] 저장 실패:", player.Name, err)
		return false
	end
	if stolenLock then
		warn("[DataService] 다른 서버에서 접속 중이라 저장하지 않음:", player.Name)
		profile.canSave = false
		if player.Parent then
			kick(player, "다른 서버에서 접속했어요.")
		end
		return false
	end
	return true
end

-- 실제로 저장할 수 있는 상태인지 (결제 지급 전에 확인)
function DataService.canPersist(player: Player): boolean
	local profile = profiles[player]
	return profile ~= nil and not profile.released and (profile.canSave or RunService:IsStudio())
end

function DataService.release(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.released = true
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

-- 10일 출석 선물: 하루 한 번, 계정당 열 번까지 (하루 빠져도 이어짐)
-- 반환: 받은 코인, 출석한 날 수 (오늘 이미 받았거나 다 받았으면 0)
function DataService.claimDaily(player: Player): (number, number)
	local data = DataService.get(player)
	if not data then
		return 0, 0
	end
	local today = Rewards.dayNumber(os.time())
	if data.LastDailyDay >= today or data.AttendDays >= #Rewards.ATTENDANCE then
		return 0, data.AttendDays
	end
	data.LastDailyDay = today
	data.AttendDays += 1
	local reward = Rewards.ATTENDANCE[data.AttendDays]
	if Monetization.hasPass(player, "VIP") then
		reward *= Monetization.VIP_DAILY
	end
	data.Money += reward
	syncAttributes(player, data)
	return reward, data.AttendDays
end

-- 🎁 하루 한 번 무료 뽑기. 반환: 받은 코인 (오늘 이미 뽑았으면 nil)
-- 코인은 바로 기록하지만 화면 숫자는 안 올림 → 캡슐이 열린 뒤에 refresh 를 부를 것
function DataService.claimGift(player: Player, roll: number): number?
	local data = DataService.get(player)
	local today = Rewards.dayNumber(os.time())
	if not data or data.LastGiftDay >= today then
		return nil
	end
	data.LastGiftDay = today
	local coins = Rewards.pickGift(roll).coins
	data.Money += coins
	return coins
end

-- 화면에 보이는 값을 지금 데이터로 맞춤
function DataService.refresh(player: Player)
	local data = DataService.get(player)
	if data then
		syncAttributes(player, data)
	end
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

-- 도난 방지 시간 추가 (남은 시간에 누적)
function DataService.addShield(player: Player, seconds: number)
	local data = DataService.get(player)
	if not data then
		return
	end
	data.ShieldUntil = math.max(os.time(), data.ShieldUntil or 0) + seconds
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
