--[[
	FurnitureService: 가구 생성 / 들기 / 내려놓기 / 저장 / 부딪히면 떨어뜨리기.

	가구 상태 3가지:
	- placed  : 어떤 집터 안에 놓여 있음 → 그 집 주인 것 (저장됨)
	- carried : 누군가 머리 위에 들고 있음 → 무게만큼 느려짐
	- dropped : 집터 밖 길바닥에 떨어짐 → 아무나 주울 수 있음 (5분 뒤 사라짐)

	규칙:
	- "가구는 놓인 집터의 주인 것" — 남의 집에 내려놓으면 그 사람 것이 됨
	- 들고 있는 사람에게 다른 사람(빈손)이 부딪히면 그 자리에 떨어뜨림
	- 들고 있다가 죽거나 게임을 나가면 그 자리에 떨어뜨림

	훔치기:
	- 남의 집에 놓인 가구는 E키를 꾹(무게가 무거울수록 오래) 눌러 훔칠 수 있음
	- 훔치는 순간 원래 주인의 저장 목록에서 빠지고, 주인에게 경보 알림
	- 훔친 가구(도난품)는 빨간 테두리로 표시됨
	- 내 집에 내려놓으면 훔치기 성공 → 내 것 + 경험치
	- 원래 주인 집에 떨어지면(잡히거나 부딪혀서) 주인이 되찾음
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local FurnitureBuilder = require(script.Parent.Parent.Modules.FurnitureBuilder)
local DataService = require(script.Parent.DataService)
local PlotService = require(script.Parent.PlotService)

export type Item = {
	uid: string,
	def: FurnitureCatalog.ItemDef,
	model: Model,
	prompt: ProximityPrompt,
	state: string, -- "placed" | "carried" | "dropped"
	plot: PlotService.Plot?,
	carrier: Player?,
	droppedAt: number,
	droppedBy: Player?,
	stolenFromUserId: number?, -- 도난품이면 원래 주인
	stolenFromName: string?,
	connections: { RBXScriptConnection },
}

local FurnitureService = {}

local items: { [string]: Item } = {}
local carrying: { [Player]: Item } = {}
local bumpImmuneUntil: { [Player]: number } = {}
local folder: Folder
local notify: (player: Player, message: string, kind: string?) -> () = function() end

-- 다른 서비스(HideService 등)가 끼어들 수 있는 훅
local createdHandlers: { (item: Item) -> () } = {}
local removedHandlers: { (item: Item) -> () } = {}
local pickupGuards: { (player: Player, item: Item) -> boolean } = {}

local HALF_PI = math.pi / 2

----------------------------------------------------------------
-- 내부 도우미
----------------------------------------------------------------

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

local function applySpeed(player: Player, def: FurnitureCatalog.ItemDef?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local factor = 1
	if def then
		local strength = player:GetAttribute("Strength") or Config.BASE_STRENGTH
		factor = Config.speedFactor(def.weight, strength)
	end
	if humanoid then
		humanoid.WalkSpeed = Config.BASE_WALKSPEED * factor
		humanoid.JumpPower = Config.BASE_JUMP_POWER * factor
		humanoid.JumpHeight = Config.BASE_JUMP_HEIGHT * factor
	end
	player:SetAttribute("CarryingItem", if def then def.name else nil)
	player:SetAttribute("CarrySpeed", if def then math.floor(factor * 100 + 0.5) else nil)
	if not def then
		player:SetAttribute("CarryingStolen", nil)
	end
end

local function disconnectAll(item: Item)
	for _, connection in ipairs(item.connections) do
		connection:Disconnect()
	end
	table.clear(item.connections)
end

-- 집터의 가구 목록을 주인 데이터에 반영 (저장용)
local function syncPlot(plot: PlotService.Plot?)
	if not plot or not plot.owner then
		return
	end
	local data = DataService.get(plot.owner)
	if not data then
		return
	end
	local list = {}
	for _, item in pairs(items) do
		if item.state == "placed" and item.plot == plot then
			local localCf = plot.cframe:ToObjectSpace(item.model:GetPivot())
			local _, yaw, _ = localCf:ToOrientation()
			table.insert(list, {
				id = item.def.id,
				x = math.floor(localCf.X * 10 + 0.5) / 10,
				z = math.floor(localCf.Z * 10 + 0.5) / 10,
				r = math.floor(math.deg(yaw) + 0.5),
			})
		end
	end
	data.Furniture = list
end

-- 프롬프트를 보여줄지 말지는 클라이언트(PromptFilter)가 State/OwnerUserId Attribute를 보고 정함.
-- 서버는 문구만 바꾸고, 실제 요청이 오면 여기서 다시 검사함.
local function setPrompt(item: Item, actionText: string, holdDuration: number)
	item.prompt.ActionText = actionText
	item.prompt.HoldDuration = holdDuration
end

-- 집터 기준 좌표/회전 (y는 바닥 기준으로 자동)
local function localPlotCFrame(def: FurnitureCatalog.ItemDef, x: number, z: number, yawRad: number): CFrame
	return CFrame.new(x, FurnitureBuilder.groundOffset(def), z) * CFrame.Angles(0, yawRad, 0)
end

local function placeInPlot(item: Item, plot: PlotService.Plot, localCf: CFrame)
	item.model:PivotTo(plot.cframe * localCf)
	FurnitureBuilder.setPlaced(item.model)
	item.state = "placed"
	item.plot = plot
	item.carrier = nil
	setPrompt(item, "들기", 0.3)
	item.model:SetAttribute("State", "placed")
	item.model:SetAttribute("PlotIndex", plot.index)
	item.model:SetAttribute("OwnerUserId", if plot.owner then plot.owner.UserId else nil)
	syncPlot(plot)
end

local function placeOnGround(item: Item, worldCf: CFrame, droppedBy: Player?)
	item.model:PivotTo(worldCf)
	FurnitureBuilder.setPlaced(item.model)
	item.state = "dropped"
	item.plot = nil
	item.carrier = nil
	item.droppedAt = os.clock()
	item.droppedBy = droppedBy
	setPrompt(item, "줍기", 0)
	item.model:SetAttribute("State", "dropped")
	item.model:SetAttribute("PlotIndex", nil)
	item.model:SetAttribute("OwnerUserId", nil)
end

-- 도난품 표시 (빨간 테두리)
local function setStolen(item: Item, victim: Player?)
	local existing = item.model:FindFirstChild("StolenMark")
	if victim then
		item.stolenFromUserId = victim.UserId
		item.stolenFromName = victim.DisplayName
		item.model:SetAttribute("StolenFrom", victim.UserId)
		if not existing then
			local highlight = Instance.new("Highlight")
			highlight.Name = "StolenMark"
			highlight.FillColor = Color3.fromRGB(255, 40, 40)
			highlight.FillTransparency = 0.7
			highlight.OutlineColor = Color3.fromRGB(255, 60, 60)
			highlight.DepthMode = Enum.HighlightDepthMode.Occluded
			highlight.Parent = item.model
		end
	else
		item.stolenFromUserId = nil
		item.stolenFromName = nil
		item.model:SetAttribute("StolenFrom", nil)
		if existing then
			existing:Destroy()
		end
	end
end

local function destroyItem(item: Item)
	for _, handler in ipairs(removedHandlers) do
		handler(item)
	end
	disconnectAll(item)
	items[item.uid] = nil
	item.model:Destroy()
end

----------------------------------------------------------------
-- 들기 / 내려놓기
----------------------------------------------------------------

local function startCarry(player: Player, item: Item): boolean
	local root = getRoot(player)
	if not root or carrying[player] then
		return false
	end

	local oldPlot = if item.state == "placed" then item.plot else nil

	FurnitureBuilder.setCarried(item.model)
	item.model:PivotTo(root.CFrame * CFrame.new(0, 3 + item.def.size.Y / 2, 0))

	local weld = Instance.new("WeldConstraint")
	weld.Name = "CarryWeld"
	weld.Part0 = root
	weld.Part1 = item.model.PrimaryPart
	weld.Parent = item.model.PrimaryPart

	item.state = "carried"
	item.plot = nil
	item.carrier = player
	setPrompt(item, "들기", 0.3)
	item.model:SetAttribute("State", "carried")
	item.model:SetAttribute("PlotIndex", nil)
	item.model:SetAttribute("OwnerUserId", nil)

	carrying[player] = item
	bumpImmuneUntil[player] = os.clock() + Config.BUMP_IMMUNITY
	applySpeed(player, item.def)

	-- 죽거나 캐릭터가 사라지면 떨어뜨림
	local humanoid = (player.Character :: Model):FindFirstChildOfClass("Humanoid")
	if humanoid then
		table.insert(item.connections, humanoid.Died:Connect(function()
			FurnitureService.dropCarried(player)
		end))
	end
	table.insert(item.connections, player.CharacterRemoving:Connect(function()
		FurnitureService.dropCarried(player)
	end))

	if oldPlot then
		syncPlot(oldPlot)
	end
	return true
end

-- 들고 있는 가구를 내려놓음. 서 있는 곳이 집터면 그 집에 배치, 아니면 길바닥에.
function FurnitureService.dropCarried(player: Player): Item?
	local item = carrying[player]
	if not item then
		return nil
	end
	carrying[player] = nil
	disconnectAll(item)
	local weld = item.model.PrimaryPart and item.model.PrimaryPart:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	if player.Parent then
		applySpeed(player, nil)
	end

	local def = item.def
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?

	-- 기준 위치/방향: 캐릭터가 있으면 캐릭터 앞, 없으면 가구가 있던 자리
	local origin: Vector3
	local look: Vector3
	if root then
		look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
		origin = root.Position
	else
		local pivot = item.model:GetPivot()
		look = Vector3.new(0, 0, -1)
		origin = pivot.Position
	end
	local footprint = math.max(def.size.X, def.size.Z) / 2
	local dropPos = if root then origin + look * (2 + footprint) else origin

	local standPlot = PlotService.getPlotAt(Vector3.new(origin.X, 1, origin.Z))
	if standPlot and standPlot.owner then
		-- 집터 안: 집터 격자에 맞춰 90도 단위로 회전, 집터 밖으로 안 삐져나가게
		local plot = standPlot
		local localLook = plot.cframe:VectorToObjectSpace(look)
		local yaw = math.atan2(-localLook.X, -localLook.Z) + math.pi -- 가구 앞면이 플레이어를 보도록
		yaw = math.floor(yaw / HALF_PI + 0.5) * HALF_PI
		local localPos = plot.cframe:PointToObjectSpace(dropPos)
		local limit = Config.PLOT_SIZE / 2 - footprint - 0.5
		local x = math.clamp(localPos.X, -limit, limit)
		local z = math.clamp(localPos.Z, -limit, limit)
		local owner = plot.owner :: Player
		local stolenFromId = item.stolenFromUserId
		local stolenFromName = item.stolenFromName or "누군가"
		setStolen(item, nil) -- 집터에 놓이면 더 이상 도난품 아님
		placeInPlot(item, plot, localPlotCFrame(def, x, z, yaw))

		if stolenFromId and owner.UserId == stolenFromId then
			-- 원래 주인 집으로 돌아옴
			notify(owner, string.format("%s을(를) 되찾았어요! 🎉", def.name), "success")
			if player ~= owner and player.Parent then
				notify(player, string.format("%s님 집에 %s을(를) 떨어뜨렸어요...", owner.DisplayName, def.name), "fail")
			end
		elseif stolenFromId and owner == player then
			-- 훔치기 성공!
			local xp = Config.stealXp(def.weight)
			local levels = DataService.addXp(player, xp)
			notify(player, string.format("훔치기 성공! %s님의 %s은(는) 이제 내 것 (+%d XP)", stolenFromName, def.name, xp), "success")
			if levels > 0 then
				notify(player, "레벨 업! Lv." .. tostring(player:GetAttribute("Level")), "level")
			end
			local victim = Players:GetPlayerByUserId(stolenFromId)
			if victim then
				notify(victim, string.format("😭 %s님이 당신의 %s을(를) 훔쳐갔어요...", player.DisplayName, def.name), "fail")
			end
		elseif player.Parent then
			if owner == player then
				notify(player, def.name .. "을(를) 집에 놓았어요", "success")
			else
				notify(player, string.format("%s님의 집에 놓았어요 (이제 %s님 것!)", owner.DisplayName, owner.DisplayName), "info")
			end
		end
	else
		local yaw = math.atan2(-look.X, -look.Z) + math.pi
		local worldCf = CFrame.new(dropPos.X, FurnitureBuilder.groundOffset(def), dropPos.Z) * CFrame.Angles(0, yaw, 0)
		placeOnGround(item, worldCf, player)
		if player.Parent then
			notify(player, def.name .. "을(를) 길에 내려놨어요. 다른 사람이 주워갈 수 있어요!", "info")
		end
	end
	return item
end

local function onPickupRequest(player: Player, item: Item)
	if item.state == "carried" or items[item.uid] == nil then
		return
	end
	if carrying[player] then
		notify(player, "이미 다른 물건을 들고 있어요", "fail")
		return
	end
	local victim: Player? = nil
	if item.state == "placed" then
		local plot = item.plot
		if not plot or not plot.owner then
			return
		end
		if plot.owner ~= player then
			victim = plot.owner -- 남의 집 가구 → 훔치기
		end
	elseif item.state == "dropped" then
		if item.droppedBy == player and os.clock() < item.droppedAt + Config.REPICKUP_COOLDOWN then
			notify(player, "방금 떨어뜨린 물건은 잠깐 뒤에 주울 수 있어요", "info")
			return
		end
	end
	for _, guard in ipairs(pickupGuards) do
		if not guard(player, item) then
			return
		end
	end
	if not startCarry(player, item) then
		return
	end

	local isStolenGoods = victim ~= nil or (item.stolenFromUserId ~= nil and item.stolenFromUserId ~= player.UserId)
	player:SetAttribute("CarryingStolen", isStolenGoods)
	if victim then
		setStolen(item, victim)
		notify(player, string.format("🚨 %s님의 %s을(를) 훔쳤어요! 내 집까지 들고 가서 G키!", victim.DisplayName, item.def.name), "success")
		notify(victim, string.format("🚨 %s님이 당신의 %s을(를) 훔쳐가고 있어요! 잡으세요!", player.DisplayName, item.def.name), "fail")
	elseif item.stolenFromUserId == player.UserId then
		notify(player, string.format("내 %s을(를) 찾았어요! 집에 갖다 놓으세요", item.def.name), "success")
	end
end

local function createItem(def: FurnitureCatalog.ItemDef): Item
	local model = FurnitureBuilder.build(def)
	local uid = HttpService:GenerateGUID(false)
	model:SetAttribute("Uid", uid)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = string.format("%s (무게 %d)", def.name, def.weight)
	prompt.ActionText = "들기"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("Role", "pickup")
	prompt.Parent = model.PrimaryPart

	-- 남의 집 가구용 "훔치기" (무거울수록 오래 눌러야 함)
	local stealPrompt = Instance.new("ProximityPrompt")
	stealPrompt.Name = "StealPrompt"
	stealPrompt.ObjectText = prompt.ObjectText
	stealPrompt.ActionText = "훔치기"
	stealPrompt.KeyboardKeyCode = Enum.KeyCode.E
	stealPrompt.HoldDuration = Config.stealHoldDuration(def.weight)
	stealPrompt.MaxActivationDistance = 8
	stealPrompt.RequiresLineOfSight = false
	stealPrompt:SetAttribute("Role", "steal")
	stealPrompt.Parent = model.PrimaryPart

	local item: Item = {
		uid = uid,
		def = def,
		model = model,
		prompt = prompt,
		state = "dropped",
		plot = nil,
		carrier = nil,
		droppedAt = 0,
		droppedBy = nil,
		connections = {},
	}
	items[uid] = item

	prompt.Triggered:Connect(function(player)
		onPickupRequest(player, item)
	end)
	stealPrompt.Triggered:Connect(function(player)
		onPickupRequest(player, item)
	end)

	model.Parent = folder
	for _, handler in ipairs(createdHandlers) do
		handler(item)
	end
	return item
end

----------------------------------------------------------------
-- 공개 함수
----------------------------------------------------------------

function FurnitureService.isCarrying(player: Player): boolean
	return carrying[player] ~= nil
end

-- 힘이 바뀌었을 때 들고 있는 가구 기준으로 속도 다시 계산
function FurnitureService.refreshSpeed(player: Player)
	local item = carrying[player]
	if item then
		applySpeed(player, item.def)
	end
end

-- 가구가 새로 만들어질 때마다 호출됨
function FurnitureService.onItemCreated(handler: (item: Item) -> ())
	table.insert(createdHandlers, handler)
end

-- 가구가 사라지기 직전에 호출됨
function FurnitureService.onItemRemoved(handler: (item: Item) -> ())
	table.insert(removedHandlers, handler)
end

-- 누가 가구를 들려고 할 때 호출됨. false를 반환하면 못 들게 막음
function FurnitureService.addPickupGuard(guard: (player: Player, item: Item) -> boolean)
	table.insert(pickupGuards, guard)
end

-- 새 가구를 만들어서 바로 들게 함 (마트 구매)
function FurnitureService.giveNew(player: Player, def: FurnitureCatalog.ItemDef): boolean
	if carrying[player] or not getRoot(player) then
		return false
	end
	local item = createItem(def)
	if not startCarry(player, item) then
		destroyItem(item)
		return false
	end
	return true
end

-- 저장된 가구를 집터에 다시 배치 (접속 시)
function FurnitureService.loadPlot(player: Player, plot: PlotService.Plot)
	local data = DataService.get(player)
	if not data then
		return
	end
	for _, entry in ipairs(data.Furniture) do
		local def = FurnitureCatalog.get(entry.id)
		if def then
			local item = createItem(def)
			placeInPlot(item, plot, localPlotCFrame(def, entry.x or 0, entry.z or 0, math.rad(entry.r or 0)))
		end
	end
	syncPlot(plot)
end

-- 집터의 가구를 전부 치움 (퇴장 시)
function FurnitureService.clearPlot(plot: PlotService.Plot)
	for _, item in pairs(items) do
		if item.state == "placed" and item.plot == plot then
			destroyItem(item)
		end
	end
end

function FurnitureService.onPlayerRemoving(player: Player)
	FurnitureService.dropCarried(player)
	bumpImmuneUntil[player] = nil
end

----------------------------------------------------------------
-- 초기화 + 매 틱 검사 (부딪힘, 길바닥 가구 정리)
----------------------------------------------------------------

local function checkBumps()
	local now = os.clock()
	local carriers = {}
	for carrier in pairs(carrying) do
		table.insert(carriers, carrier)
	end

	for _, carrier in ipairs(carriers) do
		local carrierRoot = getRoot(carrier)
		if carrierRoot and now >= (bumpImmuneUntil[carrier] or 0) then
			for _, other in ipairs(Players:GetPlayers()) do
				if other ~= carrier and not carrying[other] and not other:GetAttribute("Hidden") then
					local otherRoot = getRoot(other)
					if otherRoot and (otherRoot.Position - carrierRoot.Position).Magnitude <= Config.BUMP_DISTANCE then
						local item = carrying[carrier]
						local name = item and item.def.name or "물건"
						notify(carrier, string.format("%s님과 부딪혀서 %s을(를) 떨어뜨렸어요!", other.DisplayName, name), "fail")
						notify(other, string.format("%s님이 %s을(를) 떨어뜨렸어요! 주워가세요 (E)", carrier.DisplayName, name), "success")
						FurnitureService.dropCarried(carrier)
						break
					end
				end
			end
		end
	end
end

local function despawnOldDrops()
	local now = os.clock()
	for _, item in pairs(items) do
		if item.state == "dropped" and now - item.droppedAt > Config.DROPPED_DESPAWN then
			destroyItem(item)
		end
	end
end

function FurnitureService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), dropRemote: RemoteEvent)
	notify = notifyFn

	folder = Instance.new("Folder")
	folder.Name = "Furniture"
	folder.Parent = Workspace

	dropRemote.OnServerEvent:Connect(function(player)
		FurnitureService.dropCarried(player)
	end)

	local accumulator = 0
	local despawnTimer = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		despawnTimer += dt
		if accumulator >= 0.1 then
			accumulator = 0
			checkBumps()
		end
		if despawnTimer >= 5 then
			despawnTimer = 0
			despawnOldDrops()
		end
	end)
end

return FurnitureService
