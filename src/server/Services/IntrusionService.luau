--[[
	IntrusionService: 남의 집 침입 → 돈 벌기 / 잡히면 뺏김.

	규칙 (docs/기획서.md 3-3):
	- 남의 집 **건물 안**에 있거나, 마당에 있는 남의 가구(수영장·옷장 등)에 **숨어 있으면** 초당 (레벨 × 100) 코인이 "임시 금액"으로 쌓임
	  · 마당에 그냥 서 있는 건 안 됨. 마당 가구에서 나온 뒤에는 집터 밖까지 나가야 확정 (그 전에 잡힐 수 있음)
	- 영역 밖으로 무사히 나가면 임시 금액이 내 돈으로 확정 + 경험치
	- 집주인 몸에 닿으면 잡힘 → 임시 금액은 집주인에게, 도둑은 대문 밖으로 쫓겨남
	- 숨어있는 동안(Hidden Attribute)은 닿아도 안 잡힘 → 가구를 조사해서 꺼내야 함 (M3)
	- 침입 중 죽거나 게임을 나가면 임시 금액은 사라짐 (리셋으로 도망치기 방지)

	클라이언트에 보여주는 Attribute:
	- PendingMoney: 지금까지 쌓인 임시 금액
	- OwnerHome: 집주인도 지금 같은 집 안에 있는지 (있는 동안 경험치 2배)
	- IntrudingOwner: 침입 중인 집 주인 이름 (침입 중 아니면 nil)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)
local Mounts = require(ReplicatedStorage.Shared.Mounts)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)
local FurnitureService = require(script.Parent.FurnitureService)

type State = {
	plot: PlotService.Plot?, -- 침입 중인 집 (아니면 nil)
	pending: number,
	pendingXp: number,
	yard: boolean, -- 마당 가구에 숨어서 시작된 침입인지 (집터 밖으로 나가야 끝남)
	entered: boolean, -- 이번 침입에서 건물 안에 들어간 적 있는지 (알림벨용)
	homeNoticeAt: number, -- "집주인이 있어요" 알림을 마지막으로 띄운 시각
	cooldowns: { [number]: number }, -- [plotIndex] = 재입장 가능 시각
}

local IntrusionService = {}

local TICK = 0.1
local states: { [Player]: State } = {}
local enterHandlers: { (thief: Player, plot: PlotService.Plot) -> () } = {}
local notify: (player: Player, message: string, kind: string?) -> () = function() end

local function getState(player: Player): State
	local state = states[player]
	if not state then
		state = { plot = nil, pending = 0, pendingXp = 0, yard = false, entered = false, homeNoticeAt = -math.huge, cooldowns = {} }
		states[player] = state
	end
	return state
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- 이 집을 지키는 몸들. 컴퓨터 이웃(NeighborService)은 여러 명일 수 있음
local function getOwnerRoots(owner: any): { BasePart }
	if type(owner) == "table" then
		return owner.getRoots()
	end
	local root = getRoot(owner)
	return if root then { root } else {}
end

local function setIntruding(player: Player, state: State, plot: PlotService.Plot?)
	state.plot = plot
	state.pending = 0
	state.pendingXp = 0
	state.yard = false
	state.entered = false
	player:SetAttribute("PendingMoney", 0)
	player:SetAttribute("PendingXp", 0)
	player:SetAttribute("OwnerHome", nil)
	player:SetAttribute("IntrudingOwner", if plot and plot.owner then plot.owner.DisplayName else nil)
end

-- 무사히 나감 → 확정
local function bank(player: Player, state: State)
	local amount = math.floor(state.pending)
	local xp = math.floor(state.pendingXp)
	if amount > 0 then
		DataService.addMoney(player, amount)
		local levels = DataService.addXp(player, xp)
		notify(player, string.format("탈출 성공! +%s %s, +%d XP", Util.formatNumber(amount), Config.CURRENCY_NAME, xp), "success")
		if levels > 0 then
			notify(player, string.format("레벨 업! Lv.%s", tostring(player:GetAttribute("Level"))), "level")
		end
	end
	setIntruding(player, state, nil)
end

-- 침입 중 죽음/퇴장 → 날아감
local function forfeit(player: Player, state: State)
	if state.pending >= 1 and player.Parent then
		notify(player, "쓰러져서 훔친 돈을 잃었어요...", "fail")
	end
	setIntruding(player, state, nil)
end

-- 집주인(또는 경비견)에게 잡힘. catcherName이 있으면 "경비견" 같은 이름으로 안내
local function caught(thief: Player, state: State, owner: Player, catcherName: string?)
	local plot = state.plot :: PlotService.Plot
	local amount = math.floor(state.pending)
	local stolenXp = math.floor(state.pendingXp)

	-- 도둑이 쌓던 코인 + 경험치는 전부 집주인에게 몰수 (+ 검거 보너스 경험치)
	if amount > 0 then
		DataService.addMoney(owner, amount)
	end
	local levels = DataService.addXp(owner, stolenXp + Config.CATCH_XP)

	local byWhom = catcherName or string.format("%s님", owner.DisplayName)
	notify(thief, string.format("%s에게 잡혔어요! -%s %s, -%d XP 몰수", byWhom, Util.formatNumber(amount), Config.CURRENCY_NAME, stolenXp), "fail")
	notify(owner, string.format("%s도둑 %s 검거! +%s %s, +%d XP", if catcherName then catcherName .. " 활약! " else "", thief.DisplayName, Util.formatNumber(amount), Config.CURRENCY_NAME, stolenXp + Config.CATCH_XP), "success")
	if levels > 0 then
		notify(owner, string.format("레벨 업! Lv.%s", tostring(owner:GetAttribute("Level"))), "level")
	end

	state.cooldowns[plot.index] = os.clock() + Config.KICK_COOLDOWN
	setIntruding(thief, state, nil)

	-- 들고 있던 물건은 그 자리(집주인 집)에 떨어뜨림 → 집주인 것
	FurnitureService.dropCarried(thief)

	if thief.Character then
		thief.Character:PivotTo(PlotService.getOutsideCFrame(plot))
	end
end

local function tickPlayer(player: Player, dt: number)
	local state = getState(player)
	local root = getRoot(player)

	if not root then
		if state.plot then
			forfeit(player, state)
		end
		return
	end

	local plot = PlotService.getPlotAt(root.Position)
	local owner = plot and plot.owner
	-- 침입 = 건물 안에 있거나, 마당 가구에 숨어 있거나, 마당 가구에서 나와 아직 집터를 못 벗어남
	local hidden = player:GetAttribute("Hidden") == true
	local inBuilding = plot ~= nil and HouseStages.isInside(plot.model:GetAttribute("HouseStage") or 0, plot.cframe, root.Position)
	local escaping = plot ~= nil and state.plot == plot and state.yard
	local intrudingPlot = if plot and owner and owner ~= player and (inBuilding or hidden or escaping) then plot else nil

	-- 쿨다운 중인 집이면 대문 밖으로 밀어냄
	if intrudingPlot then
		local readyAt = state.cooldowns[intrudingPlot.index]
		if readyAt and os.clock() < readyAt and (hidden or not inBuilding) then
			intrudingPlot = nil -- 가구에 숨은 건(숨은 채로 들려 온 것도) 밀어내진 않고, 쿨다운이 끝날 때까지 안 쌓이기만 함
		elseif readyAt and os.clock() < readyAt then
			player.Character:PivotTo(PlotService.getOutsideCFrame(intrudingPlot))
			notify(player, string.format("%d초 뒤에 다시 들어갈 수 있어요", math.ceil(readyAt - os.clock())), "info")
			return
		end
	end

	-- 들어간/나온 집이 바뀜
	if intrudingPlot ~= state.plot then
		if state.plot then
			bank(player, state)
		end
		if intrudingPlot then
			setIntruding(player, state, intrudingPlot)
			if inBuilding then
				notify(player, string.format("%s님의 집에 침입! 들키지 마세요 🤫", (owner :: Player).DisplayName), "info")
			else
				notify(player, string.format("%s님의 물건에 숨어 있는 동안에도 코인·경험치가 쌓여요 🤫", (owner :: Player).DisplayName), "info")
			end
		end
	end

	if not state.plot then
		return
	end

	if inBuilding then
		state.yard = false
		if not state.entered then
			state.entered = true
			for _, handler in ipairs(enterHandlers) do
				task.spawn(handler, player, state.plot)
			end
		end
	elseif hidden then
		state.yard = true
	end
	-- 마당에 그냥 서 있는 동안에는 안 쌓임 (숨어 있거나 건물 안일 때만)
	local earning = if inBuilding or hidden then 1 else 0

	-- 돈·경험치 쌓기 (탈것 타고 있으면 보너스 % 만큼 더 빨리 쌓임)
	local level = player:GetAttribute("Level") or 1
	local nightMult = if Config.isNight(Lighting.ClockTime) then Config.NIGHT_INCOME_MULT else 1
	local mountMult = Mounts.bonusMultiplier(player)
	state.pending += Config.incomePerSecond(level) * Monetization.incomeMultiplier(player) * nightMult * mountMult * earning * dt
	-- 🔥 집주인도 집 안에 같이 있는 동안에는 경험치 2배 (숨어 있어도 적용)
	-- 마당 가구에 숨었을 때는 집주인이 집터 안 어디든 있으면 적용
	local ownerPlayer = owner :: Player
	local ownerRoots = getOwnerRoots(ownerPlayer)
	local homeStage = state.plot.model:GetAttribute("HouseStage") or 0
	local ownerHome = false
	for _, ownerRoot in ipairs(ownerRoots) do
		if inBuilding then
			ownerHome = ownerHome or HouseStages.isInside(homeStage, state.plot.cframe, ownerRoot.Position)
		elseif hidden then
			ownerHome = ownerHome or PlotService.getPlotAt(ownerRoot.Position) == state.plot
		end
	end
	local ownerMult = if ownerHome then Config.OWNER_HOME_XP_MULT else 1
	-- 집주인이 문 앞을 들락날락해도 알림이 도배되지 않게 15초에 한 번만
	if ownerHome and not player:GetAttribute("OwnerHome") and os.clock() - state.homeNoticeAt > 15 then
		state.homeNoticeAt = os.clock()
		notify(player, string.format("🔥 집주인이 집에 있어요! 경험치 %d배 — 들키지 마세요!", Config.OWNER_HOME_XP_MULT), "level")
	end
	player:SetAttribute("OwnerHome", if ownerHome then true else nil)
	state.pendingXp += Config.XP_PER_SECOND * mountMult * ownerMult * earning * dt
	player:SetAttribute("PendingMoney", math.floor(state.pending))
	player:SetAttribute("PendingXp", math.floor(state.pendingXp))

	-- 집주인에게 닿았는지
	if player:GetAttribute("Hidden") then
		return
	end
	for _, ownerRoot in ipairs(ownerRoots) do
		if (ownerRoot.Position - root.Position).Magnitude <= Config.CATCH_DISTANCE then
			caught(player, state, ownerPlayer)
			return
		end
	end
end

-- 누가 남의 집에 들어갔을 때 호출됨 (경비 시스템용)
function IntrusionService.onEnter(handler: (thief: Player, plot: PlotService.Plot) -> ())
	table.insert(enterHandlers, handler)
end

-- 이 집에 지금 침입해 있는 사람들
function IntrusionService.getIntruders(plot: PlotService.Plot): { Player }
	local result = {}
	for player, state in pairs(states) do
		if state.plot == plot and player.Parent then
			table.insert(result, player)
		end
	end
	return result
end

-- 집주인 대신 다른 것(경비견 등)이 도둑을 잡음
function IntrusionService.catchBy(thief: Player, catcherName: string)
	local state = states[thief]
	if not state or not state.plot or not state.plot.owner then
		return
	end
	caught(thief, state, state.plot.owner, catcherName)
end

function IntrusionService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < TICK then
			return
		end
		local step = accumulator
		accumulator = 0
		for _, player in ipairs(Players:GetPlayers()) do
			if player:GetAttribute("DataLoaded") then
				tickPlayer(player, step)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
end

return IntrusionService
