--[[
	HideService: 남의 집 가구에 숨기 / 나오기 / 집주인이 조사해서 찾아내기.

	규칙 (docs/기획서.md 3-2):
	- 숨을 수 있는 가구(카탈로그 hideSpot 있음)에 F키 → 숨기. 한 가구에 Config.MAX_HIDERS (2) 명까지
	- 남의 집 가구에만 숨을 수 있음. 들고 있는 물건이 있으면 못 숨음
	- 숨는 동안: 투명해지고 움직일 수 없음, 집주인 몸에 닿아도 안 잡힘, 침입 수익은 계속 쌓임
	- F키(모바일은 버튼)로 나오기 → 가구 앞으로 나옴
	- 집주인이 자기 가구를 F키로 "조사"하면 → 숨어있던 도둑이 튀어나옴 (집주인 반대쪽으로)
	  → 이제 몸으로 닿아야 잡힘 (IntrusionService)
	- 집주인이 숨은 가구를 들려고 해도 똑같이 들킴
	- 다른 도둑은 사람이 숨어 있는 가구를 **사람째** 훔칠 수 있음 (안에 누가 있는지는 안 알려줌)
	  · 숨은 사람은 가구를 따라 같이 옮겨짐. 집터를 벗어나면 그때까지 모은 돈은 확정 (IntrusionService)
	  · 가는 길에 F키로 나오면 → 든 사람 뒤로 내림. 가구는 그대로 들고 감
	  · 훔친 사람 집에 놓이면 → 계속 숨어 있음. 이제 그 집 주인이 조사하면 들킴
	- 가구가 사라지면(집주인 퇴장 등) 자동으로 나옴
]]

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FurnitureBuilder = require(ReplicatedStorage.Shared.FurnitureBuilder)
local FurnitureService = require(script.Parent.FurnitureService)

type Item = FurnitureService.Item

type HideState = {
	item: Item,
	transparency: { [Instance]: number },
	collision: { [BasePart]: string }, -- 숨기 전 충돌 그룹
	displayDistance: Enum.HumanoidDisplayDistanceType?,
	itemState: string, -- 마지막으로 본 가구 상태 (바뀌면 숨은 사람에게 알려줌)
}

local HideService = {}

local hiding: { [Player]: HideState } = {}
local occupants: { [string]: { Player } } = {} -- [item uid] = 숨어있는 사람들
local notify: (player: Player, message: string, kind: string?) -> () = function() end

local HIDER_GROUP = "Hider" -- 아무것과도 안 부딪히는 충돌 그룹 (가구를 들고 가는 사람을 밀지 않게)
local FOLLOW_TICK = 0.1 -- 들려 가는 가구를 따라가는 간격
local STAND_HEIGHT = 3 -- 땅에서 HumanoidRootPart 중심까지 대략 높이

local function getAliveCharacter(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or humanoid.Health <= 0 or not root then
		return nil, nil, nil
	end
	return character, humanoid, root
end

local function setCharacterHidden(character: Model, state: HideState, hidden: boolean)
	if hidden then
		for _, descendant in ipairs(character:GetDescendants()) do
			if descendant:IsA("BasePart") or descendant:IsA("Decal") then
				state.transparency[descendant] = descendant.Transparency
				descendant.Transparency = 1
			end
			if descendant:IsA("BasePart") then
				state.collision[descendant] = descendant.CollisionGroup
				descendant.CollisionGroup = HIDER_GROUP
			end
		end
	else
		for instance, value in pairs(state.transparency) do
			if instance.Parent then
				(instance :: any).Transparency = value
			end
		end
		table.clear(state.transparency)
		for part, group in pairs(state.collision) do
			if part.Parent then
				part.CollisionGroup = group
			end
		end
		table.clear(state.collision)
	end
end

-- 가구가 놓인 바닥(floorY)에 서 있는 CFrame. 2층 가구면 2층 바닥
local function groundCFrame(position: Vector3, lookAt: Vector3, floorY: number): CFrame
	local pos = Vector3.new(position.X, floorY + STAND_HEIGHT, position.Z)
	local target = Vector3.new(lookAt.X, floorY + STAND_HEIGHT, lookAt.Z)
	if (target - pos).Magnitude < 0.01 then
		return CFrame.new(pos)
	end
	return CFrame.lookAt(pos, target)
end

-- 가구가 놓인 바닥 높이
local function floorOf(item: Item): number
	return item.model:GetPivot().Position.Y - FurnitureBuilder.groundOffset(item.def)
end

-- 이 가구에 숨어 있는 사람 수를 가구에 표시 (0명이면 nil)
local function updateOccupied(item: Item)
	local list = occupants[item.uid]
	if list and #list == 0 then
		occupants[item.uid] = nil
		list = nil
	end
	if item.model.Parent then
		item.model:SetAttribute("Occupied", if list then #list else nil)
	end
end

-- 숨은 사람 목록에서 뺌
local function release(player: Player): HideState?
	local state = hiding[player]
	if not state then
		return nil
	end
	hiding[player] = nil
	local list = occupants[state.item.uid]
	local index = list and table.find(list, player)
	if list and index then
		table.remove(list, index)
	end
	updateOccupied(state.item)
	player:SetAttribute("Hidden", nil)
	player:SetAttribute("HidingIn", nil)
	player:SetAttribute("HidingUid", nil)
	return state
end

-- 가구를 들고 가는 사람의 몸 (아무도 안 들고 있으면 nil)
local function carrierRootOf(item: Item): BasePart?
	local character = if item.state == "carried" and item.carrier then item.carrier.Character else nil
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- 들고 가는 사람의 뒤쪽 자리. 뒤가 벽이면 벽 앞까지만
local function behindCarrier(carrierRoot: BasePart, side: number): CFrame
	local look = carrierRoot.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.01 then look.Unit else Vector3.new(0, 0, -1)
	local ignore: { Instance } = {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	local furniture = Workspace:FindFirstChild("Furniture")
	if furniture then
		table.insert(ignore, furniture)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local from = carrierRoot.Position
	local offset = -look * 5 + Vector3.new(-look.Z, 0, look.X) * side
	local wall = Workspace:Raycast(from, offset, params)
	local length = if wall then math.max(0, wall.Distance - 1.5) else offset.Magnitude
	local position = from + offset.Unit * length
	return CFrame.lookAt(position, position + look)
end

-- 숨기 해제. ejectFrom을 주면 그 위치의 반대쪽으로 튀어나옴 (들켰을 때)
-- side: 여러 명이 한꺼번에 나올 때 겹치지 않게 옆으로 비키는 거리
local function unhide(player: Player, ejectFrom: Vector3?, side: number?)
	local state = release(player)
	if not state then
		return
	end
	local item = state.item
	local shift = side or 0

	local character = player.Character
	if not character then
		return
	end
	setCharacterHidden(character, state, false)

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and state.displayDistance then
		humanoid.DisplayDistanceType = state.displayDistance
	end

	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end

	-- 들려 가던 중이면 든 사람 뒤로 내림. 나오자마자 부딪힌 걸로 치지 않게 잠깐 봐줌
	local carrierRoot = carrierRootOf(item)
	if carrierRoot and item.carrier then
		FurnitureService.giveBumpImmunity(item.carrier)
		character:PivotTo(behindCarrier(carrierRoot, shift))
		root.Anchored = false
		return
	end

	local itemCf = item.model:GetPivot()
	local floorY = floorOf(item)
	local footprint = math.max(item.def.size.X, item.def.size.Z) / 2
	local exitPos: Vector3
	if ejectFrom then
		-- 집주인 반대쪽으로
		local away = (itemCf.Position - ejectFrom) * Vector3.new(1, 0, 1)
		away = if away.Magnitude > 0.01 then away.Unit else -itemCf.LookVector
		exitPos = itemCf.Position + away * (footprint + 3) + Vector3.new(-away.Z, 0, away.X) * shift
		-- 집터 밖으로 튕겨 나가면 그대로 도망 성공이 되니까 집터 안으로 제한
		if item.plot then
			local localPos = item.plot.cframe:PointToObjectSpace(exitPos)
			local limit = Config.PLOT_SIZE / 2 - 2
			exitPos = item.plot.cframe:PointToWorldSpace(Vector3.new(math.clamp(localPos.X, -limit, limit), localPos.Y, math.clamp(localPos.Z, -limit, limit)))
		end
		character:PivotTo(groundCFrame(exitPos, exitPos + away, floorY))
	else
		-- 가구 앞쪽(-Z)으로
		exitPos = (itemCf * CFrame.new(shift, 0, -(item.def.size.Z / 2 + 2.5))).Position
		character:PivotTo(groundCFrame(exitPos, exitPos + itemCf.LookVector, floorY))
	end
	root.Anchored = false
end

local function hide(player: Player, item: Item)
	if hiding[player] then
		return
	end
	if FurnitureService.isCarrying(player) then
		notify(player, "물건을 들고는 숨을 수 없어요", "fail")
		return
	end
	if Workspace:GetAttribute("CrownHolderId") == player.UserId then
		notify(player, "👑 왕관을 쓰고 있는 동안은 집에 들어가거나 숨을 수 없어요!", "fail")
		return
	end
	local plot = item.plot
	if item.state ~= "placed" or not plot or not plot.owner then
		return
	end
	if plot.owner == player then
		notify(player, "내 집에서는 숨을 필요가 없어요", "info")
		return
	end
	local inside = occupants[item.uid] or {}
	if #inside >= Config.MAX_HIDERS then
		notify(player, string.format("꽉 찼어요! 한 곳에 %d명까지만 숨을 수 있어요", Config.MAX_HIDERS), "fail")
		return
	end
	local character, humanoid, root = getAliveCharacter(player)
	if not character or not humanoid or not root then
		return
	end

	local state: HideState = {
		item = item,
		transparency = {},
		collision = {},
		displayDistance = humanoid.DisplayDistanceType,
		itemState = item.state,
	}
	hiding[player] = state
	for _, other in ipairs(inside) do
		notify(other, string.format("🤫 %s님도 여기에 숨었어요!", player.DisplayName), "info")
		notify(player, string.format("🤫 %s님이 먼저 숨어 있었어요!", other.DisplayName), "info")
	end
	table.insert(inside, player)
	occupants[item.uid] = inside
	updateOccupied(item)
	player:SetAttribute("Hidden", true)
	player:SetAttribute("HidingIn", item.def.hideSpot)
	player:SetAttribute("HidingUid", item.uid) -- 들려 갈 때 화면이 가구를 따라가게 (HideController)

	root.Anchored = true
	local itemPos = item.model:GetPivot().Position
	character:PivotTo(groundCFrame(itemPos, itemPos + item.model:GetPivot().LookVector, floorOf(item)))
	setCharacterHidden(character, state, true)
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	notify(player, string.format("%s에 숨었어요 🤫 [F] 나오기", item.def.hideSpot or "가구"), "info")
end

-- 숨은 사람을 들춰냄. 찾았으면 true
local function reveal(item: Item, finder: Player): boolean
	local hiders = table.clone(occupants[item.uid] or {}) -- 나오면서 목록이 바뀌니까 복사해 둠
	if #hiders == 0 then
		return false
	end
	local _, _, finderRoot = getAliveCharacter(finder)
	local from = if finderRoot then finderRoot.Position else item.model:GetPivot().Position
	for index, hider in ipairs(hiders) do
		unhide(hider, from, (index - (#hiders + 1) / 2) * 4)
		notify(hider, string.format("%s님에게 들켰어요! 도망쳐요! 🏃", finder.DisplayName), "fail")
		notify(finder, string.format("%s에서 %s 발견! 몸으로 닿아서 잡으세요!", item.def.hideSpot or "가구", hider.DisplayName), "success")
	end
	return true
end

-- 들썩이는 효과 (조사할 때)
local function shake(item: Item)
	local model = item.model
	local origin = model:GetPivot()
	task.spawn(function()
		for _ = 1, 4 do
			if item.state ~= "placed" or not model.Parent then
				return
			end
			model:PivotTo(origin * CFrame.new((math.random() - 0.5) * 0.3, 0, (math.random() - 0.5) * 0.3))
			task.wait(0.05)
		end
		if item.state == "placed" and model.Parent then
			model:PivotTo(origin)
		end
	end)
end

-- 집주인이 가구를 조사함. 숨은 사람을 찾았으면 true
local function search(player: Player, item: Item): boolean
	local plot = item.plot
	if item.state ~= "placed" or not plot or plot.owner ~= player then
		return false
	end
	if not getAliveCharacter(player) then
		return false
	end
	shake(item)
	if reveal(item, player) then
		return true
	end
	notify(player, string.format("%s에 아무도 없어요", item.def.hideSpot or "가구"), "info")
	return false
end

-- 컴퓨터 이웃(NeighborService)이 조사할 때
HideService.searchBy = search

local function addPrompts(item: Item)
	if not item.def.hideSpot then
		return
	end
	local root = item.model.PrimaryPart
	if not root then
		return
	end

	local hidePrompt = Instance.new("ProximityPrompt")
	hidePrompt.Name = "HidePrompt"
	hidePrompt.ActionText = "숨기"
	hidePrompt.ObjectText = item.def.hideSpot
	hidePrompt.KeyboardKeyCode = Enum.KeyCode.F
	hidePrompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	hidePrompt.HoldDuration = 0.4
	hidePrompt.MaxActivationDistance = 7
	hidePrompt.RequiresLineOfSight = false
	hidePrompt.UIOffset = Vector2.new(0, 80)
	hidePrompt:SetAttribute("Role", "hide")
	hidePrompt.Parent = root
	hidePrompt.Triggered:Connect(function(player)
		hide(player, item)
	end)

	local searchPrompt = Instance.new("ProximityPrompt")
	searchPrompt.Name = "SearchPrompt"
	searchPrompt.ActionText = "조사하기"
	searchPrompt.ObjectText = item.def.hideSpot
	searchPrompt.KeyboardKeyCode = Enum.KeyCode.F
	searchPrompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	searchPrompt.HoldDuration = 0.5
	searchPrompt.MaxActivationDistance = 8
	searchPrompt.RequiresLineOfSight = false
	searchPrompt.UIOffset = Vector2.new(0, 80)
	searchPrompt:SetAttribute("Role", "search")
	searchPrompt.Parent = root
	searchPrompt.Triggered:Connect(function(player)
		search(player, item)
	end)
end

-- 숨은 사람을 가구에 붙여서 옮김. 가구가 들리거나 떨어지면 알려줌
local function followItem(player: Player, state: HideState)
	local item = state.item
	if item.state ~= state.itemState then
		state.itemState = item.state
		if item.state == "carried" and item.carrier then
			notify(player, string.format("😱 %s님이 숨은 곳째 들고 가요! [F] 뛰어내리기", item.carrier.DisplayName), "level")
		elseif item.state == "dropped" then
			notify(player, "숨은 곳이 길에 떨어졌어요! [F] 나오기", "info")
		end
	end
	local _, _, root = getAliveCharacter(player)
	if not root then
		return
	end
	local pivot = item.model:GetPivot()
	local carrierRoot = carrierRootOf(item)
	-- 들려 가는 동안은 든 사람과 같은 자리 (침입 판정이 든 사람과 똑같이 되게)
	local target = if carrierRoot then CFrame.new(carrierRoot.Position) else groundCFrame(pivot.Position, pivot.Position + pivot.LookVector, floorOf(item))
	if (target.Position - root.Position).Magnitude > 0.5 then
		(player.Character :: Model):PivotTo(target)
	end
end

function HideService.isHiding(player: Player): boolean
	return hiding[player] ~= nil
end

-- 숨어 있는 가구 Model (안 숨어 있으면 nil)
function HideService.getHidingModel(player: Player): Model?
	local state = hiding[player]
	return state and state.item.model
end

function HideService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), exitRemote: RemoteEvent)
	notify = notifyFn

	PhysicsService:RegisterCollisionGroup(HIDER_GROUP)
	for _, group in ipairs(PhysicsService:GetRegisteredCollisionGroups()) do
		PhysicsService:CollisionGroupSetCollidable(HIDER_GROUP, group.name, false)
	end

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < FOLLOW_TICK then
			return
		end
		elapsed = 0
		for player, state in pairs(hiding) do
			followItem(player, state)
		end
	end)

	FurnitureService.onItemCreated(addPrompts)

	-- 가구가 사라지면(집주인 퇴장, 판매 등) 숨어있던 사람은 나옴
	FurnitureService.onItemRemoved(function(item)
		local hiders = table.clone(occupants[item.uid] or {})
		for index, hider in ipairs(hiders) do
			unhide(hider, nil, (index - (#hiders + 1) / 2) * 4)
			notify(hider, "숨은 곳이 사라져서 밖으로 나왔어요!", "info")
		end
	end)

	-- 집주인이 숨은 가구를 들려고 하면 들킴 (가구는 안 들림). 다른 도둑은 사람째 훔쳐 감
	FurnitureService.addPickupGuard(function(player, item)
		if hiding[player] then
			return false -- 숨어있는 동안은 아무것도 못 듦
		end
		if item.state == "placed" and item.plot and item.plot.owner == player and reveal(item, player) then
			return false
		end
		return true
	end)

	exitRemote.OnServerEvent:Connect(function(player)
		unhide(player)
	end)

	local function cleanup(player: Player)
		release(player)
	end

	Players.PlayerAdded:Connect(function(player)
		player.CharacterRemoving:Connect(function()
			cleanup(player)
		end)
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		player.CharacterRemoving:Connect(function()
			cleanup(player)
		end)
	end
	Players.PlayerRemoving:Connect(cleanup)
end

return HideService
