--[[
	MountService: 🦁 탈것 사기 / 팔기 / 타기 / 내리기. (가게 건물은 MountShopService)

	- 탈것은 코인으로 한 번 사면 계속 내 것 (PlayerData.Mounts 에 저장). 팔면 원래 가격의 70%
	- 타면 캐릭터 밑에 탈것 모델이 붙고 (캐릭터 안에 넣어서 투명 물약도 같이 적용됨)
	  Humanoid.HipHeight 를 올려서 등 위에 앉은 것처럼 보임
	- 이동속도는 player Attribute "MountSpeed" → FurnitureService.applySpeed 가 곱해줌
	- 가구에 숨으면 자동으로 내림

	Attribute (클라이언트 표시용):
	- Mount        : 지금 타고 있는 탈것 id
	- MountSpeed   : 속도 배수
	- OwnedMounts  : 가진 탈것 id 들 ("lion,tiger")
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Mounts = require(ReplicatedStorage.Shared.Mounts)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local Util = require(ReplicatedStorage.Shared.Util)
local DataService = require(script.Parent.DataService)

local MountService = {}

local notify: (player: Player, message: string, kind: string?) -> () = function() end
local lastRequest: { [Player]: number } = {}

local function owned(player: Player): { string }
	local data = DataService.get(player)
	if not data then
		return {}
	end
	if type(data.Mounts) ~= "table" then
		data.Mounts = {}
	end
	return data.Mounts
end

-- 가진 탈것인지 (코인으로 샀거나, 전용 게임패스가 있거나)
local function owns(player: Player, def: Mounts.MountDef): boolean
	if def.pass then
		return Monetization.hasPass(player, def.pass)
	end
	return table.find(owned(player), def.id) ~= nil
end

local function syncOwned(player: Player)
	local ids = {}
	for _, def in ipairs(Mounts.LIST) do
		if owns(player, def) then
			table.insert(ids, def.id)
		end
	end
	player:SetAttribute("OwnedMounts", table.concat(ids, ","))
end

function MountService.dismount(player: Player)
	local character = player.Character
	if character then
		local model = character:FindFirstChild("Mount")
		if model then
			model:Destroy()
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			local base = humanoid:GetAttribute("BaseHipHeight")
			if base ~= nil then
				humanoid.HipHeight = base
				humanoid:SetAttribute("BaseHipHeight", nil)
			end
		end
	end
	player:SetAttribute("Mount", nil)
	player:SetAttribute("MountSpeed", nil)
end

function MountService.ride(player: Player, id: string): boolean
	local def = Mounts.get(id)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not def or not character or not humanoid or not root or humanoid.Health <= 0 then
		return false
	end
	if player:GetAttribute("Hidden") then
		notify(player, "숨어 있을 때는 탈 수 없어요", "fail")
		return false
	end
	MountService.dismount(player)

	-- HumanoidRootPart 가운데가 등 위(seatY + 1 = 엉덩이가 등에 닿는 높이)에 오도록 HipHeight 를 올림
	-- (R6 는 다리 길이 2 만큼 따로 더해짐)
	local legs = if humanoid.RigType == Enum.HumanoidRigType.R6 then 2 else 0
	local half = root.Size.Y / 2
	humanoid:SetAttribute("BaseHipHeight", humanoid.HipHeight)
	humanoid.HipHeight = math.max(0, Mounts.seatY(def) + 1 - half - legs)

	local model = Mounts.build(def)
	-- 탈것 바닥 = 몸이 다 올라간 뒤 HumanoidRootPart 기준 (HipHeight + 몸통 반 + 다리) 아래
	-- (용접은 상대 위치로 고정되니까 올라간 뒤 기준으로 맞춰 둠)
	local groundOffset = humanoid.HipHeight + half + legs
	model:PivotTo(root.CFrame * CFrame.new(0, -groundOffset, -Mounts.SEAT_BACK))
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = model.PrimaryPart
	weld.Parent = model.PrimaryPart
	model.Parent = character

	player:SetAttribute("Mount", def.id)
	player:SetAttribute("MountSpeed", def.speed)
	return true
end

local function buyMount(player: Player, def: Mounts.MountDef)
	local list = owned(player)
	if owns(player, def) then
		MountService.ride(player, def.id)
		return
	end
	if def.pass then
		-- 로벅스 전용: 코인으로는 못 삼 → 게임패스 구매 창
		for _, pass in ipairs(Monetization.PASSES) do
			if pass.key == def.pass and pass.id ~= 0 then
				MarketplaceService:PromptGamePassPurchase(player, pass.id)
				return
			end
		end
		notify(player, string.format("%s %s은(는) 🛒 상점에서 살 수 있어요", def.emoji, def.name), "info")
		return
	end
	if not DataService.trySpend(player, def.price) then
		local money = player:GetAttribute("Money") or 0
		notify(player, string.format("%s이(가) %s 부족해요", Config.CURRENCY_NAME, Util.formatNumber(def.price - money)), "fail")
		return
	end
	table.insert(list, def.id)
	syncOwned(player)
	local xp = Config.purchaseXp(def.price)
	local levels = DataService.addXp(player, xp)
	notify(player, string.format("%s %s 구매! 이제 타고 다닐 수 있어요 (속도·침입 코인·XP +%d%%, +%d XP)", def.emoji, def.name, def.bonusPercent, xp), "success")
	if levels > 0 then
		notify(player, string.format("레벨 업! Lv.%s", tostring(player:GetAttribute("Level"))), "level")
	end
	MountService.ride(player, def.id)
end

-- 가진 탈것 팔기: 원래 가격의 Config.SELL_RATE 만큼 코인으로. 로벅스 전용 탈것은 못 팜
function MountService.sell(player: Player, id: string)
	local def = Mounts.get(id)
	if not def then
		return
	end
	if def.pass then
		notify(player, "로벅스로 산 탈것은 팔 수 없어요", "fail")
		return
	end
	local list = owned(player)
	local index = table.find(list, def.id)
	if not index then
		notify(player, "아직 없는 탈것이에요", "fail")
		return
	end
	if player:GetAttribute("Mount") == def.id then
		MountService.dismount(player)
	end
	table.remove(list, index)
	syncOwned(player)
	local price = Config.sellPrice(def.price)
	DataService.addMoney(player, price)
	notify(player, string.format("💵 탈것 %s %s 판매 완료! +%s %s", def.emoji, def.name, Util.formatNumber(price), Config.CURRENCY_NAME), "success")
end

-- 탈것 가게(E키) 등 월드 상호작용용: 없으면 코인으로 구매 후 탑승, 있으면 타기/내리기
function MountService.buyOrRide(player: Player, id: string)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < 0.4 then
		return
	end
	lastRequest[player] = now
	local def = Mounts.get(id)
	if not def then
		return
	end
	if owns(player, def) then
		if player:GetAttribute("Mount") == def.id then
			MountService.dismount(player)
			notify(player, string.format("%s %s에서 내렸어요", def.emoji, def.name), "info")
		else
			MountService.ride(player, def.id)
		end
	else
		buyMount(player, def)
	end
end

local function onRequest(player: Player, action: any, id: any)
	local now = os.clock()
	if now - (lastRequest[player] or 0) < 0.4 then
		return
	end
	lastRequest[player] = now
	if action == "dismount" then
		MountService.dismount(player)
		return
	end
	if type(id) ~= "string" then
		return
	end
	local def = Mounts.get(id)
	if not def then
		return
	end
	if action == "buy" then
		buyMount(player, def)
	elseif action == "sell" then
		MountService.sell(player, def.id)
	elseif action == "ride" then
		if not owns(player, def) then
			notify(player, "아직 없는 탈것이에요. 먼저 사세요!", "fail")
			return
		end
		if player:GetAttribute("Mount") == def.id then
			MountService.dismount(player)
		else
			MountService.ride(player, def.id)
		end
	end
end

-- 접속 후 데이터가 준비되면 호출 (가진 탈것 목록 표시용)
function MountService.loadPlayer(player: Player)
	syncOwned(player)
end

function MountService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), remote: RemoteEvent)
	notify = notifyFn
	remote.OnServerEvent:Connect(onRequest)

	local function watch(player: Player)
		-- 전용 탈것 패스를 사면 바로 목록에 추가
		for _, def in ipairs(Mounts.LIST) do
			if def.pass then
				player:GetAttributeChangedSignal("Pass_" .. def.pass):Connect(function()
					syncOwned(player)
				end)
			end
		end
		-- 가구에 숨으면 내림
		player:GetAttributeChangedSignal("Hidden"):Connect(function()
			if player:GetAttribute("Hidden") and player:GetAttribute("Mount") then
				MountService.dismount(player)
			end
		end)
		-- 다시 태어나면 탄 상태 초기화
		player.CharacterRemoving:Connect(function()
			player:SetAttribute("Mount", nil)
			player:SetAttribute("MountSpeed", nil)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return MountService
