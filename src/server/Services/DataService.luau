--[[
	DataService: 플레이어 데이터(돈, 레벨, 경험치 등) 불러오기/저장.

	- 데이터는 서버에만 있고, 클라이언트는 플레이어 Attribute(Money, Level, Xp)로 값을 봄.
	- Studio에서 API 접근이 꺼져 있으면 저장 없이 기본값으로 플레이 (경고만 출력).
	- 불러오기에 실패한 플레이어는 저장하지 않음 (기존 데이터를 기본값으로 덮어쓰는 사고 방지).
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

export type PlayerData = {
	Money: number,
	Level: number,
	Xp: number,
	HouseStage: number,
	Furniture: { any },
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
		Furniture = {},
	}
end

local function keyFor(player: Player): string
	return "Player_" .. player.UserId
end

local function syncAttributes(player: Player, data: PlayerData)
	player:SetAttribute("Money", data.Money)
	player:SetAttribute("Level", data.Level)
	player:SetAttribute("Xp", data.Xp)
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
	player:SetAttribute("DataLoaded", true)
end

function DataService.save(player: Player)
	local profile = profiles[player]
	if not profile or not profile.canSave or not store then
		return
	end
	local ok, err = withRetries(function()
		(store :: DataStore):SetAsync(keyFor(player), profile.data, { player.UserId })
		return true
	end, 3)
	if not ok then
		warn("[DataService] 저장 실패:", player.Name, err)
	end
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
	if not data or data.Money < amount then
		return false
	end
	data.Money -= amount
	syncAttributes(player, data)
	return true
end

-- 경험치 추가 + 레벨업 처리. 레벨업 했으면 올라간 레벨 수를 반환.
function DataService.addXp(player: Player, amount: number): number
	local data = DataService.get(player)
	if not data then
		return 0
	end
	data.Xp += math.floor(amount)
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
