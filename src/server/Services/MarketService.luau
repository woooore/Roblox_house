--[[
	MarketService: 마을 한가운데 🍣 회전 가구 마트.

	- 가구들이 회전초밥처럼 컨베이어 벨트 위를 계속 돌아감 (src/shared/Conveyor.luau)
	- 움직이는 가구 모델은 각자 화면(ConveyorClient)에서 그림. 지나가는 가구에 E키 → 구매 요청
	- 서버는 그 칸이 지금 정말 플레이어 근처에 있는지 시간으로 다시 계산해서 확인한 뒤 판매
	- 산 가구는 머리 위에 들고 집까지 가서 G키 (FurnitureService)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local Conveyor = require(ReplicatedStorage.Shared.Conveyor)
local DataService = require(script.Parent.DataService)
local FurnitureService = require(script.Parent.FurnitureService)

local MarketService = {}

local ROOF_HEIGHT = 18
local BUY_COOLDOWN = 0.5
local lastBuy: { [Player]: number } = {}

local notify: (player: Player, message: string, kind: string?) -> () = function() end

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	return part
end

local function addBillboard(part: BasePart, offsetY: number, lines: { string }, maxDistance: number, big: boolean)
	local gui = Instance.new("BillboardGui")
	gui.Size = if big then UDim2.fromOffset(360, 96) elseif #lines >= 3 then UDim2.fromOffset(220, 76) else UDim2.fromOffset(200, 56)
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = maxDistance
	gui.Parent = part

	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Parent = gui

	for i, text in ipairs(lines) do
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 1 / #lines, 0)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextStrokeTransparency = 0.3
		label.TextColor3 = if i == 1
			then Color3.new(1, 1, 1)
			elseif i == 2 then Color3.fromRGB(255, 214, 102)
			else Color3.fromRGB(130, 240, 190)
		label.Text = text
		label.LayoutOrder = i
		label.Parent = gui
	end
end

local function buy(player: Player, def: FurnitureCatalog.ItemDef, price: number, onSale: boolean)
	if FurnitureService.isCarrying(player) then
		notify(player, "이미 물건을 들고 있어요. 먼저 내려놓으세요 [G]", "fail")
		return
	end
	if not DataService.trySpend(player, price) then
		local money = player:GetAttribute("Money") or 0
		notify(player, string.format("%s이(가) %s 부족해요", Config.CURRENCY_NAME, Util.formatNumber(price - money)), "fail")
		return
	end
	if not FurnitureService.giveNew(player, def) then
		DataService.addMoney(player, price) -- 환불
		return
	end
	local xp = Config.purchaseXp(def.price) -- 경험치는 원래 가격 기준
	local levels = DataService.addXp(player, xp)
	notify(player, string.format("%s%s 구매! (+%d XP) 집까지 들고 가서 내려놓으세요 [G]", if onSale then "🔥 할인 " else "", def.name, xp), "success")
	if levels > 0 then
		notify(player, string.format("레벨 업! Lv.%s", tostring(player:GetAttribute("Level"))), "level")
	end
end

local function buildMart(mart: MapLayout.Mart)
	local model = Instance.new("Model")
	model.Name = "Market_" .. mart.id
	local center = Vector3.new(mart.x, 0, mart.z)
	local hx, hz = mart.sizeX / 2, mart.sizeZ / 2

	makePart({
		Name = "Floor",
		Size = Vector3.new(mart.sizeX, 0.2, mart.sizeZ),
		CFrame = CFrame.new(center + Vector3.new(0, 0.1, 0)),
		Color = Color3.fromRGB(215, 210, 200),
		Material = Enum.Material.Concrete,
		Parent = model,
	})

	-- 기둥 (모서리 + 긴 변 가운데)
	for _, offset in ipairs({
		Vector3.new(hx - 1, 0, hz - 1),
		Vector3.new(-hx + 1, 0, hz - 1),
		Vector3.new(hx - 1, 0, -hz + 1),
		Vector3.new(-hx + 1, 0, -hz + 1),
		Vector3.new(0, 0, hz - 1),
		Vector3.new(0, 0, -hz + 1),
	}) do
		makePart({
			Name = "Pillar",
			Size = Vector3.new(2, ROOF_HEIGHT, 2),
			CFrame = CFrame.new(center + offset + Vector3.new(0, ROOF_HEIGHT / 2, 0)),
			Color = Color3.fromRGB(240, 240, 240),
			Parent = model,
		})
	end

	local roof = makePart({
		Name = "Roof",
		Size = Vector3.new(mart.sizeX + 4, 1, mart.sizeZ + 4),
		CFrame = CFrame.new(center + Vector3.new(0, ROOF_HEIGHT + 0.5, 0)),
		Color = Color3.fromRGB(230, 80, 70),
		Parent = model,
	})
	addBillboard(roof, 7, { mart.name, "지나가는 가구를 코인으로 구매! [E]" }, 900, true)

	for _, x in ipairs({ -hx / 2, hx / 2 }) do
		local lightPart = makePart({
			Name = "Light",
			Size = Vector3.new(6, 0.4, 6),
			CFrame = CFrame.new(center + Vector3.new(x, ROOF_HEIGHT - 0.2, 0)),
			Color = Color3.fromRGB(255, 245, 220),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = model,
		})
		local light = Instance.new("PointLight")
		light.Range = 45
		light.Brightness = 1.5
		light.Parent = lightPart
	end

	-- 컨베이어 벨트 (검은 벨트 + 노란 테두리)
	for _, segment in ipairs(Conveyor.beltSegments()) do
		makePart({
			Name = "Belt",
			Size = segment.size,
			CFrame = CFrame.new(segment.center),
			Color = Color3.fromRGB(45, 45, 50),
			Material = Enum.Material.DiamondPlate,
			Parent = model,
		})
		makePart({
			Name = "BeltTrim",
			Size = segment.size + Vector3.new(0.6, -segment.size.Y + 0.2, 0.6),
			CFrame = CFrame.new(segment.center - Vector3.new(0, segment.size.Y / 2 - 0.1, 0)),
			Color = Color3.fromRGB(255, 200, 60),
			CanCollide = false,
			Parent = model,
		})
	end

	-- 벨트 안쪽 계산대
	local counter = makePart({
		Name = "Counter",
		Size = Vector3.new(24, 3.5, 6),
		CFrame = CFrame.new(center + Vector3.new(0, 1.75, 0)),
		Color = Color3.fromRGB(180, 130, 90),
		Material = Enum.Material.Wood,
		Parent = model,
	})
	addBillboard(counter, 4, { "🍣 회전 가구", "가구가 계속 돌아가요" }, 80, false)

	model.Parent = Workspace
end

local function onBuyRequest(player: Player, slotIndex: any, itemId: any, variant: any)
	if type(slotIndex) ~= "number" or slotIndex % 1 ~= 0 or slotIndex < 1 or slotIndex > Conveyor.SLOT_COUNT then
		return
	end
	if type(itemId) ~= "string" then
		return
	end
	local now = os.clock()
	if now - (lastBuy[player] or 0) < BUY_COOLDOWN then
		return
	end
	lastBuy[player] = now

	-- 지금(또는 방금 전 교체 직전) 그 칸에 그 가구가 있었는지
	local serverNow = Workspace:GetServerTimeNow()
	local checkTime = serverNow
	local function matches(at: number): boolean
		return Conveyor.itemAt(slotIndex, at) == itemId and Conveyor.variantAt(slotIndex, at) == variant
	end
	if not matches(serverNow) then
		checkTime = serverNow - 2
		if not matches(checkTime) then
			notify(player, "앗, 방금 다른 가구로 바뀌었어요!", "fail")
			return
		end
	end
	local def = Conveyor.defAt(slotIndex, checkTime)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not def or not root then
		return
	end

	-- 지금 그 칸이 플레이어 근처에 있는지 (서버 시간으로 다시 계산)
	local slotPos = Conveyor.slotCFrame(slotIndex, serverNow).Position
	local flat = (slotPos - root.Position) * Vector3.new(1, 0, 1)
	if flat.Magnitude > Conveyor.BUY_DISTANCE then
		notify(player, "너무 멀어요! 가구가 지나갈 때 가까이서 사세요", "fail")
		return
	end

	buy(player, def, Conveyor.priceAt(slotIndex, checkTime), Conveyor.isSale(slotIndex, checkTime))
end

function MarketService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), buyRemote: RemoteEvent)
	notify = notifyFn
	for _, mart in ipairs(MapLayout.MARTS) do
		buildMart(mart)
	end
	buyRemote.OnServerEvent:Connect(onBuyRequest)
	Players.PlayerRemoving:Connect(function(player)
		lastBuy[player] = nil
	end)
end

return MarketService
