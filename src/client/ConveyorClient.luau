--[[
	ConveyorClient: 회전 가구 마트 벨트 위 가구들을 내 화면에서 그리고 움직임.

	- 위치·상품·가격은 서버 시간으로 계산 (Conveyor) → 모두가 같은 걸 봄
	- 5분마다 3칸이 새 가구로 바뀜 → 그 칸의 모델을 새로 만듦. 🆕 / 🔥 할인 표시
	- 지나가는 가구에 E키 꾹 → 서버에 "이 칸의 이 가구 살래요" 요청 (서버가 다시 확인)
	- 계산대 위에 "다음 교체까지 남은 시간" 표시
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local FurnitureBuilder = require(ReplicatedStorage.Shared.FurnitureBuilder)
local Conveyor = require(ReplicatedStorage.Shared.Conveyor)

local ConveyorClient = {}

type Slot = {
	itemId: string,
	model: Model,
	priceLabel: TextLabel,
	badge: TextLabel,
	prompt: ProximityPrompt,
}

local function makeLabel(parent: Instance, y: number, height: number, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = UDim2.fromScale(0, y)
	label.Size = UDim2.fromScale(1, height)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextStrokeTransparency = 0.3
	label.TextColor3 = color
	label.Parent = parent
	return label
end

function ConveyorClient.start()
	local buyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyConveyor") :: RemoteEvent

	local folder = Instance.new("Folder")
	folder.Name = "ConveyorItems" -- 내 화면에만 있음
	folder.Parent = Workspace

	local slots: { [number]: Slot } = {}

	local function buildSlot(slotIndex: number, itemId: string): Slot?
		local def = FurnitureCatalog.get(itemId)
		if not def then
			return nil
		end
		local model = FurnitureBuilder.build(def, nil, { noLight = true })
		model.Name = "Belt_" .. slotIndex
		for _, part in ipairs(model:GetDescendants()) do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false -- 지나가면서 사람을 밀지 않게
			end
		end
		local root = model.PrimaryPart :: BasePart

		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(160, 66)
		gui.StudsOffset = Vector3.new(0, def.size.Y / 2 + 2.4, 0)
		gui.MaxDistance = 70
		gui.Parent = root
		local badge = makeLabel(gui, 0, 0.3, Color3.fromRGB(255, 120, 120))
		local nameLabel = makeLabel(gui, 0.3, 0.35, Color3.new(1, 1, 1))
		nameLabel.Text = def.name
		local priceLabel = makeLabel(gui, 0.65, 0.35, Color3.fromRGB(255, 214, 102))

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "구매"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0.3
		prompt.MaxActivationDistance = 10
		prompt.RequiresLineOfSight = false
		prompt.Parent = root
		prompt.Triggered:Connect(function()
			buyRemote:FireServer(slotIndex, itemId)
		end)

		model.Parent = folder
		return { itemId = itemId, model = model, priceLabel = priceLabel, badge = badge, prompt = prompt }
	end

	local function refreshSlot(slotIndex: number, now: number)
		local itemId = Conveyor.itemAt(slotIndex, now)
		local slot = slots[slotIndex]
		if not slot or slot.itemId ~= itemId then
			if slot then
				slot.model:Destroy()
			end
			slot = buildSlot(slotIndex, itemId) :: Slot
			slots[slotIndex] = slot
		end
		if not slot then
			return
		end
		local def = FurnitureCatalog.get(itemId) :: FurnitureCatalog.ItemDef
		local price = Conveyor.priceAt(slotIndex, now)
		local sale = Conveyor.isSale(slotIndex, now)
		local isNew = Conveyor.isNew(slotIndex, now)
		slot.badge.Text = if sale then string.format("🔥 %d%% 할인!", math.floor(Conveyor.SALE_DISCOUNT * 100 + 0.5)) elseif isNew then "🆕 신상" else ""
		slot.priceLabel.Text = if sale
			then string.format("%s → %s", Util.formatNumber(def.price), Util.formatNumber(price))
			else string.format("%s %s", Util.formatNumber(price), Config.CURRENCY_NAME)
		slot.prompt.ObjectText = string.format("%s · %s %s · 무게 %d", def.name, Util.formatNumber(price), Config.CURRENCY_NAME, def.weight)
	end

	local start = Workspace:GetServerTimeNow()
	for slotIndex = 1, Conveyor.SLOT_COUNT do
		refreshSlot(slotIndex, start)
	end

	-- 계산대 위 교체 시간 표시
	local timerLabel: TextLabel? = nil
	task.spawn(function()
		local market = Workspace:WaitForChild("Market_sushi", 30)
		local counter = market and market:WaitForChild("Counter", 10)
		if not counter then
			return
		end
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(260, 40)
		gui.StudsOffset = Vector3.new(0, 7.5, 0)
		gui.MaxDistance = 120
		gui.Parent = counter
		timerLabel = makeLabel(gui, 0, 1, Color3.fromRGB(120, 230, 255))
	end)

	local lastEpoch = math.floor(start / Conveyor.ROTATE_SECONDS)
	local lastLabelSecond = -1
	RunService.RenderStepped:Connect(function()
		local now = Workspace:GetServerTimeNow()

		-- 5분마다 상품 교체
		local epoch = math.floor(now / Conveyor.ROTATE_SECONDS)
		if epoch ~= lastEpoch then
			lastEpoch = epoch
			for slotIndex = 1, Conveyor.SLOT_COUNT do
				refreshSlot(slotIndex, now)
			end
		end

		for slotIndex, slot in pairs(slots) do
			slot.model:PivotTo(Conveyor.slotCFrame(slotIndex, now))
		end

		local remaining = math.ceil(Conveyor.secondsToNextRotation(now))
		if timerLabel and remaining ~= lastLabelSecond then
			lastLabelSecond = remaining
			timerLabel.Text = string.format("🔄 새 가구 3개 입고까지 %d:%02d", remaining // 60, remaining % 60)
		end
	end)
end

return ConveyorClient
