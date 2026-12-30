--[[
	FurnitureService: 가구 생성 / 들기 / 내려놓기 / 저장 / 부딪히면 떨어뜨리기.

	가구 상태 3가지:
	- placed  : 어떤 집터 안에 놓여 있음 → 그 집 주인 것 (저장됨)
	- carried : 누군가 머리 위에 들고 있음 → 무게만큼 느려짐
	- dropped : 집터 밖 길바닥에 떨어짐 → 아무나 주울 수 있음 (5분 뒤 사라짐)

	소유권 (item.ownerUserId):
	- 산 사람이 주인. 내 가구는 G키로 "내 집 안에서만" 내려놓을 수 있음 (남의 집·길에선 안 됨)
	- 원래 주인 집에 갖다 놓는 것도 가능 (되돌려주기)
	- 들고 있는 사람에게 다른 사람(빈손)이 부딪히면 / 잡히면 / 죽거나 나가면 → 강제로 떨어뜨림
	  · 그 자리가 가구 주인의 집이면 → 다시 그 집에 놓임 (되찾음)
	  · 아니면 → 그 자리에 떨어짐 (길바닥 상태, 아무나 주울 수 있음)

	훔치기:
	- 남의 집에 놓인 가구는 E키를 꾹(무게가 무거울수록 오래) 눌러 훔칠 수 있음
	- 남의 가구를 줍는 것도 훔치기와 같음 (도난품)
	- 훔치는 순간 원래 주인의 저장 목록에서 빠지고, 주인에게 경보 알림
	- 도난품은 빨간 테두리로 표시됨
	- 내 집에 내려놓으면 훔치기 성공 → 주인이 나로 바뀜 + 경험치
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local FurnitureBuilder = require(ReplicatedStorage.Shared.FurnitureBuilder)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local Mounts = require(ReplicatedStorage.Shared.Mounts)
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
	ownerUserId: number?, -- 이 가구의 주인 (산 사람 / 훔치기 성공한 사람)
	ownerName: string?,
	stolen: boolean, -- 주인이 아닌 사람이 들고 있거나, 그렇게 떨어진 상태
	tint: string?, -- 🎨 고른 색 (FurnitureCatalog.TINTS id)
	connections: { RBXScriptConnection },
}

local FurnitureService = {}

local items: { [string]: Item } = {}
local carrying: { [Player]: Item } = {}
local bumpImmuneUntil: { [Player]: number } = {}
local folder: Folder
local notify: (player: Player, message: string, kind: string?) -> () = function() end
local tintRemote: RemoteEvent

-- 다른 서비스(HideService 등)가 끼어들 수 있는 훅
local createdHandlers: { (item: Item) -> () } = {}
local removedHandlers: { (item: Item) -> () } = {}
local stealStartHandlers: { (player: Player, item: Item) -> () } = {}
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

-- 훔친 가구(주인이 따로 있는 가구)만 무게만큼 느려짐.
-- 내 가구나 주인 없는 가구(🛸 UFO 가 떨어뜨린 것)는 그대로
local function isHeavyFor(player: Player, item: Item): boolean
	return item.ownerUserId ~= nil and item.ownerUserId ~= player.UserId
end

-- heavy = false 면 무게 때문에 느려지지 않음 (isHeavyFor)
local function applySpeed(player: Player, def: FurnitureCatalog.ItemDef?, heavy: boolean?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local factor = 1
	if def and heavy then
		factor = Config.speedFactor(def.weight)
	end
	if humanoid then
		local level = player:GetAttribute("Level") or 1
		local potion = if player:GetAttribute("SpeedPotion") then Config.SPEED_POTION_MULT else 1 -- ⚡ 스피드 물약
		local mount = player:GetAttribute("MountSpeed") or 1 -- 🦁 탈것
		humanoid.WalkSpeed = Config.levelWalkSpeed(level) * factor * potion * mount -- 레벨이 높을수록 빠름
		humanoid.JumpPower = Config.BASE_JUMP_POWER * factor
		humanoid.JumpHeight = Config.BASE_JUMP_HEIGHT * factor
	end
	player:SetAttribute("CarryingItem", if def then def.name else nil)
	player:SetAttribute("CarryingSellPrice", if def then Config.sellPrice(def.price) else nil)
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
				y = math.floor((localCf.Y - FurnitureBuilder.groundOffset(item.def)) * 10 + 0.5) / 10, -- 놓인 바닥 높이 (2층이면 > 0)
				z = math.floor(localCf.Z * 10 + 0.5) / 10,
				r = math.floor(math.deg(yaw) + 0.5),
				c = item.tint,
				v = item.def.variant,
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

-- 집터 기준 좌표/회전. floorY = 놓이는 바닥 높이 (1층 0, 2층은 2층 바닥 높이)
local function localPlotCFrame(def: FurnitureCatalog.ItemDef, x: number, z: number, yawRad: number, floorY: number?): CFrame
	return CFrame.new(x, (floorY or 0) + FurnitureBuilder.groundOffset(def), z) * CFrame.Angles(0, yawRad, 0)
end

-- 그 위치 아래가 2층 바닥이면 그 높이(집터 기준), 아니면 0
local function floorHeightAt(plot: PlotService.Plot, worldX: number, fromY: number, worldZ: number): number
	local house = plot.model:FindFirstChild("House")
	if not house then
		return 0
	end
	-- 바닥판만 맞도록 (창틀·띠·난간 같은 장식에 맞으면 1층으로 떨어져버림)
	local floors = {}
	for _, part in ipairs(house:GetChildren()) do
		if part.Name == "UpperFloor" or part.Name == "HouseFloor" then
			table.insert(floors, part)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = floors
	local result = Workspace:Raycast(Vector3.new(worldX, fromY, worldZ), Vector3.new(0, -20, 0), params)
	if result and result.Instance.Name == "UpperFloor" then
		return plot.cframe:PointToObjectSpace(result.Position).Y
	end
	return 0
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
	item.model:SetAttribute("OwnerUserId", item.ownerUserId)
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
	item.model:SetAttribute("WasDropped", true)
	item.model:SetAttribute("State", "dropped")
	item.model:SetAttribute("PlotIndex", nil)
	item.model:SetAttribute("OwnerUserId", nil)
end

-- 도난품 표시 (빨간 테두리)
local function setStolenMark(item: Item, stolen: boolean)
	item.stolen = stolen
	item.model:SetAttribute("Stolen", if stolen then true else nil)
	local existing = item.model:FindFirstChild("StolenMark")
	if stolen and not existing then
		local highlight = Instance.new("Highlight")
		highlight.Name = "StolenMark"
		highlight.FillColor = Color3.fromRGB(255, 40, 40)
		highlight.FillTransparency = 0.7
		highlight.OutlineColor = Color3.fromRGB(255, 60, 60)
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Parent = item.model
	elseif not stolen and existing then
		existing:Destroy()
	end
end

local function setOwner(item: Item, owner: Player)
	item.ownerUserId = owner.UserId
	item.ownerName = owner.DisplayName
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
	applySpeed(player, item.def, isHeavyFor(player, item))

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

-- 이 집에 놓인 가구 수
local function countPlaced(plot: PlotService.Plot): number
	local count = 0
	for _, item in pairs(items) do
		if item.state == "placed" and item.plot == plot then
			count += 1
		end
	end
	return count
end

-- 이 집에 놓을 수 있는 가구 수
local function furnitureLimit(plot: PlotService.Plot): number
	local owner = plot.owner
	local extra = typeof(owner) == "Instance" and Monetization.hasPass(owner :: Player, "BigHouse")
	return Config.MAX_FURNITURE + (if extra then Config.EXTRA_FURNITURE else 0)
end

-- 들고 있거나 떨어진 가구를 주인 집 마당에 돌려놓음 (주인이 나가거나 서버가 닫힐 때). 주인이 없으면 false
local function returnHome(item: Item): boolean
	local owner = if item.ownerUserId then Players:GetPlayerByUserId(item.ownerUserId) else nil
	local plot = owner and PlotService.getPlotOf(owner)
	if not plot then
		return false
	end
	local carrier = item.carrier
	if carrier then
		carrying[carrier] = nil
		if carrier.Parent then
			applySpeed(carrier, nil)
		end
	end
	disconnectAll(item)
	local weld = item.model.PrimaryPart and item.model.PrimaryPart:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	setStolenMark(item, false)
	local footprint = math.max(item.def.size.X, item.def.size.Z) / 2
	placeInPlot(item, plot, localPlotCFrame(item.def, 0, -Config.PLOT_SIZE / 2 + footprint + 1, 0))
	return true
end

-- 들고 있는 가구를 내려놓음.
-- voluntary = true : 플레이어가 G키로 내려놓음 → 내 집(또는 가구 주인 집) 안에서만 가능
-- voluntary = false: 부딪힘/잡힘/죽음/퇴장 → 무조건 그 자리에 떨어뜨림
function FurnitureService.dropCarried(player: Player, voluntary: boolean?): Item?
	local item = carrying[player]
	if not item then
		return nil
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
		look = Vector3.new(0, 0, -1)
		origin = item.model:GetPivot().Position
	end
	local footprint = math.max(def.size.X, def.size.Z) / 2
	local dropPos = if root then origin + look * (2 + footprint) else origin

	-- 어디에 놓을지 결정
	local standPlot = PlotService.getPlotAt(Vector3.new(origin.X, 1, origin.Z))
	local plotOwner = standPlot and standPlot.owner
	local canPlace = plotOwner ~= nil and (plotOwner == player or plotOwner.UserId == item.ownerUserId)

	if voluntary and not canPlace then
		if item.stolen then
			notify(player, "훔친 가구는 내 집 안에서 내려놓아야 내 것이 돼요!", "fail")
		else
			notify(player, "가구는 내 집 안에서만 내려놓을 수 있어요!", "fail")
		end
		return nil -- 계속 들고 있음
	end
	if voluntary and standPlot and countPlaced(standPlot) >= furnitureLimit(standPlot) then
		notify(player, string.format("집에 가구가 꽉 찼어요! (최대 %d개) 안 쓰는 건 판매소에 팔아보세요", furnitureLimit(standPlot)), "fail")
		return nil
	end

	-- 캐릭터에서 떼기
	carrying[player] = nil
	disconnectAll(item)
	local weld = item.model.PrimaryPart and item.model.PrimaryPart:FindFirstChild("CarryWeld")
	if weld then
		weld:Destroy()
	end
	if player.Parent then
		applySpeed(player, nil)
	end

	if canPlace and standPlot and plotOwner then
		-- 집터 안: 집터 격자에 맞춰 90도 단위로 회전, 집터 밖으로 안 삐져나가게
		local plot = standPlot
		local localLook = plot.cframe:VectorToObjectSpace(look)
		local yaw = math.atan2(-localLook.X, -localLook.Z) + math.pi -- 가구 앞면이 플레이어를 보도록
		yaw = math.floor(yaw / HALF_PI + 0.5) * HALF_PI
		local localPos = plot.cframe:PointToObjectSpace(dropPos)
		local limit = Config.PLOT_SIZE / 2 - footprint - 0.5
		local x = math.clamp(localPos.X, -limit, limit)
		local z = math.clamp(localPos.Z, -limit, limit)

		local prevOwnerId = item.ownerUserId
		local prevOwnerName = item.ownerName or "누군가"
		local wasStolen = item.stolen
		local floorY = floorHeightAt(plot, dropPos.X, origin.Y + 1, dropPos.Z)
		setOwner(item, plotOwner)
		setStolenMark(item, false)
		placeInPlot(item, plot, localPlotCFrame(def, x, z, yaw, floorY))

		if plotOwner == player and prevOwnerId ~= nil and prevOwnerId ~= player.UserId then
			-- 훔치기 성공! (탈것 타고 있으면 보너스 % 만큼 경험치 추가)
			local mountMult = Mounts.bonusMultiplier(player)
			local mountPercent = Mounts.bonusPercentOf(player)
			local xp = math.floor(Config.stealXp(def.weight) * mountMult + 0.5)
			local levels = DataService.addXp(player, xp)
			local bonusText = if mountPercent > 0 then string.format(" · 🦁 +%d%%", mountPercent) else ""
			notify(player, string.format("훔치기 성공! %s님의 %s은(는) 이제 내 것 (+%d XP%s)", prevOwnerName, def.name, xp, bonusText), "success")
			if levels > 0 then
				notify(player, string.format("레벨 업! Lv.%s", tostring(player:GetAttribute("Level"))), "level")
			end
			local victim = Players:GetPlayerByUserId(prevOwnerId)
			if victim then
				victim:SetAttribute("StolenAt", os.time()) -- 집 앞 간판이 도난 방지를 보여줌 (OfferSign)
				notify(victim, string.format("😭 %s님이 당신의 %s을(를) 훔쳐갔어요...", player.DisplayName, def.name), "fail")
			end
		elseif plotOwner ~= player then
			-- 가구 주인 집에 돌려놓음 (떨어뜨렸거나 돌려줌)
			if wasStolen then
				notify(plotOwner, string.format("%s을(를) 되찾았어요! 🎉", def.name), "success")
			end
			if player.Parent then
				notify(player, string.format("%s님 집에 %s을(를) 돌려놨어요", plotOwner.DisplayName, def.name), "info")
			end
		elseif player.Parent then
			notify(player, string.format("%s을(를) 집에 놓았어요", def.name), "success")
		end
		-- 내 집에 놓았으면 바로 🎨 색 고르기 창
		if plotOwner == player and def.tintable and player.Parent then
			tintRemote:FireClient(player, "open", item.uid, def.name)
		end
	else
		-- 강제로 떨어뜨림: 그 자리 바닥에
		local yaw = math.atan2(-look.X, -look.Z) + math.pi
		local worldCf = CFrame.new(dropPos.X, FurnitureBuilder.groundOffset(def), dropPos.Z) * CFrame.Angles(0, yaw, 0)
		placeOnGround(item, worldCf, player)
		if player.Parent then
			notify(player, string.format("%s을(를) 떨어뜨렸어요! 다른 사람이 주워갈 수 있어요", def.name), "fail")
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
	if item.state == "placed" then
		local plot = item.plot
		if not plot or not plot.owner then
			return
		end
		if plot.owner ~= player and Monetization.isShielded(plot.owner, os.time()) then
			notify(player, "🛡️ 도난 방지 중인 집이라 훔칠 수 없어요!", "fail")
			return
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

	local wasPlacedInOthersHouse = item.state == "placed" and item.plot ~= nil and item.plot.owner ~= player
	if not startCarry(player, item) then
		return
	end

	local isMine = item.ownerUserId == player.UserId
	setStolenMark(item, item.ownerUserId ~= nil and not isMine)
	player:SetAttribute("CarryingStolen", item.stolen)

	local owner = if item.ownerUserId then Players:GetPlayerByUserId(item.ownerUserId) else nil
	if wasPlacedInOthersHouse then
		notify(player, string.format("🚨 %s님의 %s을(를) 훔쳤어요! 내 집에 갖다 놓으세요 [G]", item.ownerName or "누군가", item.def.name), "success")
		if owner then
			notify(owner, string.format("🚨 %s님이 당신의 %s을(를) 훔쳐가고 있어요! 잡으세요!", player.DisplayName, item.def.name), "fail")
		end
	elseif item.state == "carried" and isMine and item.model:GetAttribute("WasDropped") then
		notify(player, string.format("내 %s을(를) 다시 주웠어요! 집에 갖다 놓으세요", item.def.name), "success")
	elseif item.stolen then
		notify(player, string.format("%s님의 %s을(를) 주웠어요! 내 집에 놓으면 내 것", item.ownerName or "누군가", item.def.name), "success")
		if owner then
			notify(owner, string.format("🚨 %s님이 떨어진 당신의 %s을(를) 주워갔어요!", player.DisplayName, item.def.name), "fail")
		end
	end
	item.model:SetAttribute("WasDropped", nil)
end

local function createItem(def: FurnitureCatalog.ItemDef, tint: string?): Item
	local model = FurnitureBuilder.build(def, tint)
	local uid = HttpService:GenerateGUID(false)
	model:SetAttribute("Uid", uid)
	model:SetAttribute("Income", FurnitureCatalog.incomeOf(def))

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
		ownerUserId = nil,
		ownerName = nil,
		stolen = false,
		tint = if FurnitureCatalog.getTint(tint) then tint else nil,
		connections = {},
	}
	items[uid] = item

	-- 내 집 가구 🎨 색 바꾸기 (색을 바꿀 수 있는 가구만)
	if def.tintable then
		local tintPrompt = Instance.new("ProximityPrompt")
		tintPrompt.Name = "TintPrompt"
		tintPrompt.ObjectText = def.name
		tintPrompt.ActionText = "🎨 색 바꾸기"
		tintPrompt.KeyboardKeyCode = Enum.KeyCode.R
		tintPrompt.HoldDuration = 0
		tintPrompt.MaxActivationDistance = 8
		tintPrompt.RequiresLineOfSight = false
		tintPrompt.UIOffset = Vector2.new(0, -80) -- E(들기)를 가운데 두고 F(조사·숨기)와 반대쪽
		tintPrompt:SetAttribute("Role", "tint")
		tintPrompt.Parent = model.PrimaryPart
		tintPrompt.Triggered:Connect(function(player)
			if item.state == "placed" and item.ownerUserId == player.UserId then
				tintRemote:FireClient(player, "open", item.uid, def.name)
			end
		end)
	end

	prompt.Triggered:Connect(function(player)
		onPickupRequest(player, item)
	end)
	stealPrompt.PromptButtonHoldBegan:Connect(function(player)
		for _, handler in ipairs(stealStartHandlers) do
			handler(player, item)
		end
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

-- 들고 있는 가구를 없애고 정보를 돌려줌 (판매소에서 팔 때)
function FurnitureService.takeCarried(player: Player): { def: FurnitureCatalog.ItemDef, stolen: boolean, ownerUserId: number? }?
	local item = carrying[player]
	if not item then
		return nil
	end
	carrying[player] = nil
	local result = {
		def = item.def,
		stolen = item.ownerUserId ~= nil and item.ownerUserId ~= player.UserId,
		ownerUserId = item.ownerUserId,
	}
	destroyItem(item)
	applySpeed(player, nil)
	return result
end

-- 레벨·물약·탈것이 바뀌었을 때 이동속도 다시 계산 (들고 있는 가구 무게 포함)
function FurnitureService.refreshSpeed(player: Player)
	local item = carrying[player]
	applySpeed(player, if item then item.def else nil, item ~= nil and isHeavyFor(player, item))
end

-- 잠깐 동안 부딪혀도 안 떨어뜨리게 함 (들고 가던 가구에서 숨은 사람이 튀어나왔을 때)
function FurnitureService.giveBumpImmunity(player: Player)
	bumpImmuneUntil[player] = os.clock() + Config.BUMP_IMMUNITY
end

-- 가구가 새로 만들어질 때마다 호출됨
function FurnitureService.onItemCreated(handler: (item: Item) -> ())
	table.insert(createdHandlers, handler)
end

-- 가구가 사라지기 직전에 호출됨
function FurnitureService.onItemRemoved(handler: (item: Item) -> ())
	table.insert(removedHandlers, handler)
end

-- 누가 남의 가구에 "훔치기" 버튼을 누르기 시작하면 호출됨 (아직 든 건 아님)
function FurnitureService.onStealStart(handler: (player: Player, item: Item) -> ())
	table.insert(stealStartHandlers, handler)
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
	setOwner(item, player)
	if not startCarry(player, item) then
		destroyItem(item)
		return false
	end
	player:SetAttribute("CarryingStolen", false)
	return true
end

-- 저장 형식({ id, x, y, z, r, c, v })의 자리 → 집터 기준 CFrame
local function entryCFrame(def: FurnitureCatalog.ItemDef, entry: { [string]: any }): CFrame
	return localPlotCFrame(def, entry.x or 0, entry.z or 0, math.rad(entry.r or 0), entry.y)
end

-- 가구를 새로 만들어서 그 자리에 놓음. 없어진 가구 id 면 nil
function FurnitureService.spawnPlaced(owner: Player, plot: PlotService.Plot, entry: { [string]: any }): Item?
	local def = FurnitureCatalog.get(entry.id, entry.v)
	if not def then
		return nil
	end
	local item = createItem(def, entry.c)
	setOwner(item, owner)
	placeInPlot(item, plot, entryCFrame(def, entry))
	return item
end

-- 주인 없는 새 가구를 길에 떨어뜨림. 먼저 주워서 집에 놓는 사람이 주인 (🛸 UFO 이벤트)
function FurnitureService.spawnDropped(def: FurnitureCatalog.ItemDef, position: Vector3)
	placeOnGround(createItem(def), CFrame.new(position.X, FurnitureBuilder.groundOffset(def), position.Z), nil)
end

-- 집터마다 놓인 가구가 초당 버는 코인의 합 (IncomeService)
function FurnitureService.incomeByPlot(): { [PlotService.Plot]: number }
	local result = {}
	for _, item in pairs(items) do
		if item.state == "placed" and item.plot then
			result[item.plot] = (result[item.plot] or 0) + FurnitureCatalog.incomeOf(item.def)
		end
	end
	return result
end

-- 저장된 가구를 집터에 다시 배치 (접속 시)
function FurnitureService.loadPlot(player: Player, plot: PlotService.Plot)
	local data = DataService.get(player)
	if not data then
		return
	end
	for _, entry in ipairs(data.Furniture) do
		FurnitureService.spawnPlaced(player, plot, entry)
	end
	syncPlot(plot)
end

-- 들고 있는 가구 (없으면 nil)
function FurnitureService.getCarried(player: Player): Item?
	return carrying[player]
end

-- 놓여 있거나 떨어진 가구를 그 집의 정해진 자리로 옮김 (NeighborService 가 되찾은 가구를 정리할 때)
function FurnitureService.moveTo(owner: Player, item: Item, plot: PlotService.Plot, entry: { [string]: any })
	if item.state == "carried" or items[item.uid] == nil then
		return
	end
	setOwner(item, owner)
	setStolenMark(item, false)
	item.model:SetAttribute("WasDropped", nil)
	placeInPlot(item, plot, entryCFrame(item.def, entry))
end

-- 가구를 없앰
function FurnitureService.remove(item: Item)
	if item.state ~= "carried" and items[item.uid] then
		destroyItem(item)
	end
end

-- 플레이어가 아닌 이웃(NeighborService)이 부딪혀서 떨어뜨리게 함. 떨어뜨린 가구를 돌려줌
function FurnitureService.bumpBy(carrier: Player, bumperName: string): Item?
	local item = carrying[carrier]
	if not item or os.clock() < (bumpImmuneUntil[carrier] or 0) then
		return nil
	end
	notify(carrier, string.format("%s님과 부딪혀서 %s을(를) 떨어뜨렸어요!", bumperName, item.def.name), "fail")
	return FurnitureService.dropCarried(carrier)
end

-- 집을 확장해서 층 높이가 달라지면, 위층 가구를 새 바닥 높이로 옮김 (안 그러면 바닥에 묻히거나 떠 있음)
function FurnitureService.refitFloors(plot: PlotService.Plot, oldHeight: number, newHeight: number)
	if oldHeight ~= newHeight then
		for _, item in pairs(items) do
			if item.state == "placed" and item.plot == plot then
				local localCf = plot.cframe:ToObjectSpace(item.model:GetPivot())
				local bottom = localCf.Y - FurnitureBuilder.groundOffset(item.def)
				local floorIndex = math.floor(bottom / oldHeight + 0.5)
				if floorIndex >= 1 then
					item.model:PivotTo(plot.cframe * (localCf + Vector3.new(0, floorIndex * (newHeight - oldHeight), 0)))
				end
			end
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
	local item = carrying[player]
	-- 내가 산 가구를 들고 나가면 사라지지 않게 내 집에 놓아둠. 훔친 가구는 그 자리에 떨어뜨림
	if not (item and item.ownerUserId == player.UserId and returnHome(item)) then
		FurnitureService.dropCarried(player)
	end
	bumpImmuneUntil[player] = nil
end

-- 서버가 닫힐 때: 들고 있거나 떨어진 가구를 전부 주인에게 돌려줌
function FurnitureService.returnAll()
	local loose = {}
	for _, item in pairs(items) do
		if item.state ~= "placed" then
			table.insert(loose, item)
		end
	end
	for _, item in ipairs(loose) do
		returnHome(item)
	end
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
						notify(other, string.format("%s님이 %s을(를) 떨어뜨렸어요! 주워가세요 [E]", carrier.DisplayName, name), "success")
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

-- 🎨 색 바꾸기 요청: 내 집에 놓인 내 가구만, ✨ 색은 게임패스 필요
local function onTintRequest(player: Player, action: any, uid: any, tintId: any)
	if action ~= "set" or type(uid) ~= "string" or type(tintId) ~= "string" then
		return
	end
	local item = items[uid]
	if not item or item.state ~= "placed" or item.ownerUserId ~= player.UserId or not item.plot or item.plot.owner ~= player then
		return
	end
	if not item.def.tintable then
		return
	end
	local tint = FurnitureCatalog.getTint(tintId)
	if tintId ~= "" and not tint then
		return
	end
	if tint and tint.pass and not Monetization.hasPass(player, tint.pass) then
		notify(player, "🔒 ✨ 색은 프리미엄 인테리어 게임패스가 필요해요 (🛒 상점)", "fail")
		return
	end
	item.tint = if tint then tint.id else nil
	FurnitureBuilder.applyTint(item.model, item.def, item.tint)
	syncPlot(item.plot)
end

function FurnitureService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), dropRemote: RemoteEvent, tintRemoteEvent: RemoteEvent)
	notify = notifyFn
	tintRemote = tintRemoteEvent
	tintRemote.OnServerEvent:Connect(onTintRequest)

	folder = Instance.new("Folder")
	folder.Name = "Furniture"
	folder.Parent = Workspace

	-- 레벨이 오르거나 다시 태어나면 이동속도 갱신
	local function watchPlayer(player: Player)
		for _, attribute in ipairs({ "Level", "SpeedPotion", "MountSpeed" }) do
			player:GetAttributeChangedSignal(attribute):Connect(function()
				FurnitureService.refreshSpeed(player)
			end)
		end
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Humanoid", 10)
			FurnitureService.refreshSpeed(player)
		end)
		if player.Character then
			FurnitureService.refreshSpeed(player)
		end
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in ipairs(Players:GetPlayers()) do
		watchPlayer(player)
	end

	dropRemote.OnServerEvent:Connect(function(player)
		FurnitureService.dropCarried(player, true) -- G키: 내 집 안에서만 가능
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
