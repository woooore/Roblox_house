--[[
	HideService: 남의 집 가구에 숨기 / 나오기 / 집주인이 조사해서 찾아내기.

	규칙 (docs/기획서.md 3-2):
	- 숨을 수 있는 가구(카탈로그 hideSpot 있음)에 F키 → 숨기. 한 가구에 한 명만
	- 남의 집 가구에만 숨을 수 있음. 들고 있는 물건이 있으면 못 숨음
	- 숨는 동안: 투명해지고 움직일 수 없음, 집주인 몸에 닿아도 안 잡힘, 침입 수익은 계속 쌓임
	- F키(모바일은 버튼)로 나오기 → 가구 앞으로 나옴
	- 집주인이 자기 가구를 F키로 "조사"하면 → 숨어있던 도둑이 튀어나옴 (집주인 반대쪽으로)
	  → 이제 몸으로 닿아야 잡힘 (IntrusionService)
	- 집주인이 숨은 가구를 들려고 해도 똑같이 들킴 (다른 도둑은 숨은 사람이 있는 가구를 못 훔침)
	- 가구가 사라지면(집주인 퇴장 등) 자동으로 나옴
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FurnitureBuilder = require(ReplicatedStorage.Shared.FurnitureBuilder)
local FurnitureService = require(script.Parent.FurnitureService)

type Item = FurnitureService.Item

type HideState = {
	item: Item,
	transparency: { [Instance]: number },
	displayDistance: Enum.HumanoidDisplayDistanceType?,
}

local HideService = {}

local hiding: { [Player]: HideState } = {}
local occupants: { [string]: Player } = {} -- [item uid] = 숨어있는 사람
local notify: (player: Player, message: string, kind: string?) -> () = function() end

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
		end
	else
		for instance, value in pairs(state.transparency) do
			if instance.Parent then
				(instance :: any).Transparency = value
			end
		end
		table.clear(state.transparency)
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

-- 숨기 해제. ejectFrom을 주면 그 위치의 반대쪽으로 튀어나옴 (들켰을 때)
local function unhide(player: Player, ejectFrom: Vector3?)
	local state = hiding[player]
	if not state then
		return
	end
	hiding[player] = nil
	local item = state.item
	if occupants[item.uid] == player then
		occupants[item.uid] = nil
	end
	if item.model.Parent then
		item.model:SetAttribute("Occupied", nil)
	end

	player:SetAttribute("Hidden", nil)
	player:SetAttribute("HidingIn", nil)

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

	local itemCf = item.model:GetPivot()
	local floorY = itemCf.Position.Y - FurnitureBuilder.groundOffset(item.def)
	local footprint = math.max(item.def.size.X, item.def.size.Z) / 2
	local exitPos: Vector3
	if ejectFrom then
		-- 집주인 반대쪽으로
		local away = (itemCf.Position - ejectFrom) * Vector3.new(1, 0, 1)
		away = if away.Magnitude > 0.01 then away.Unit else -itemCf.LookVector
		exitPos = itemCf.Position + away * (footprint + 3)
		-- 집터 밖으로 튕겨 나가면 그대로 도망 성공이 되니까 집터 안으로 제한
		if item.plot then
			local localPos = item.plot.cframe:PointToObjectSpace(exitPos)
			local limit = Config.PLOT_SIZE / 2 - 2
			exitPos = item.plot.cframe:PointToWorldSpace(Vector3.new(math.clamp(localPos.X, -limit, limit), localPos.Y, math.clamp(localPos.Z, -limit, limit)))
		end
		character:PivotTo(groundCFrame(exitPos, exitPos + away, floorY))
	else
		-- 가구 앞쪽(-Z)으로
		exitPos = (itemCf * CFrame.new(0, 0, -(item.def.size.Z / 2 + 2.5))).Position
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
	if occupants[item.uid] then
		notify(player, "누가 이미 숨어 있어요!", "fail")
		return
	end
	local character, humanoid, root = getAliveCharacter(player)
	if not character or not humanoid or not root then
		return
	end

	local state: HideState = {
		item = item,
		transparency = {},
		displayDistance = humanoid.DisplayDistanceType,
	}
	hiding[player] = state
	occupants[item.uid] = player
	item.model:SetAttribute("Occupied", true)
	player:SetAttribute("Hidden", true)
	player:SetAttribute("HidingIn", item.def.hideSpot)

	root.Anchored = true
	local itemPos = item.model:GetPivot().Position
	character:PivotTo(groundCFrame(itemPos, itemPos + item.model:GetPivot().LookVector, itemPos.Y - FurnitureBuilder.groundOffset(item.def)))
	setCharacterHidden(character, state, true)
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None

	notify(player, string.format("%s에 숨었어요 🤫 [F] 나오기", item.def.hideSpot or "가구"), "info")
end

-- 숨은 사람을 들춰냄. 찾았으면 true
local function reveal(item: Item, finder: Player): boolean
	local hider = occupants[item.uid]
	if not hider then
		return false
	end
	local _, _, finderRoot = getAliveCharacter(finder)
	local from = if finderRoot then finderRoot.Position else item.model:GetPivot().Position
	unhide(hider, from)
	notify(hider, string.format("%s님에게 들켰어요! 도망쳐요! 🏃", finder.DisplayName), "fail")
	notify(finder, string.format("%s에서 %s 발견! 몸으로 닿아서 잡으세요!", item.def.hideSpot or "가구", hider.DisplayName), "success")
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

	FurnitureService.onItemCreated(addPrompts)

	-- 가구가 사라지면 숨어있던 사람은 나옴
	FurnitureService.onItemRemoved(function(item)
		local hider = occupants[item.uid]
		if hider then
			unhide(hider)
		end
	end)

	-- 집주인이 숨은 가구를 들려고 하면 들킴 (가구는 안 들림)
	FurnitureService.addPickupGuard(function(player, item)
		if hiding[player] then
			return false -- 숨어있는 동안은 아무것도 못 듦
		end
		if occupants[item.uid] then
			if item.plot and item.plot.owner == player then
				reveal(item, player) -- 집주인이면 숨은 도둑 발견
			else
				notify(player, "누가 안에 숨어 있어서 못 훔쳐요", "fail")
			end
			return false
		end
		return true
	end)

	exitRemote.OnServerEvent:Connect(function(player)
		unhide(player)
	end)

	local function cleanup(player: Player)
		local state = hiding[player]
		if state then
			hiding[player] = nil
			if occupants[state.item.uid] == player then
				occupants[state.item.uid] = nil
			end
			if state.item.model.Parent then
				state.item.model:SetAttribute("Occupied", nil)
			end
			player:SetAttribute("Hidden", nil)
			player:SetAttribute("HidingIn", nil)
		end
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
