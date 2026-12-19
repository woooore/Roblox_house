--[[
	MarketService: 마을 양쪽 끝 마트 2곳 + 가구 진열대 + 구매 처리.
	- 🛋 가구 마트(서쪽): 생활 가구 / 💎 가전·명품관(동쪽): 비싼 가전·명품
	- 어느 마트에서 뭘 파는지는 FurnitureCatalog 의 shop 값

	- 진열대 앞에서 E키 → 돈이 충분하면 차감하고 새 가구를 머리 위에 들게 됨
	- 그대로 집까지 걸어가서 G키로 내려놓으면 내 가구
	- 가는 도중 다른 사람과 부딪히면 떨어뜨림 (FurnitureService)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local FurnitureBuilder = require(script.Parent.Parent.Modules.FurnitureBuilder)
local DataService = require(script.Parent.DataService)
local FurnitureService = require(script.Parent.FurnitureService)

local MarketService = {}

local MARKET_SIZE = 72
local ROOF_HEIGHT = 14
local SPACING_X = 15
local SPACING_Z = 16
local COLUMNS = 4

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
	gui.Size = if big then UDim2.fromOffset(320, 90) else UDim2.fromOffset(180, 56)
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
		label.TextColor3 = if i == 1 then Color3.new(1, 1, 1) else Color3.fromRGB(255, 214, 102)
		label.Text = text
		label.LayoutOrder = i
		label.Parent = gui
	end
end

local function buy(player: Player, def: FurnitureCatalog.ItemDef)
	if FurnitureService.isCarrying(player) then
		notify(player, "이미 물건을 들고 있어요. 먼저 내려놓으세요 (G)", "fail")
		return
	end
	local money = player:GetAttribute("Money") or 0
	if money < def.price then
		notify(player, string.format("%s이(가) %s 부족해요", Config.CURRENCY_NAME, Util.formatNumber(def.price - money)), "fail")
		return
	end
	if not DataService.trySpend(player, def.price) then
		return
	end
	if not FurnitureService.giveNew(player, def) then
		DataService.addMoney(player, def.price) -- 환불
		return
	end
	local xp = Config.purchaseXp(def.price)
	local levels = DataService.addXp(player, xp)
	notify(player, string.format("%s 구매! (+%d XP) 집까지 들고 가서 G키로 내려놓으세요", def.name, xp), "success")
	if levels > 0 then
		notify(player, "레벨 업! Lv." .. tostring(player:GetAttribute("Level")), "level")
	end
end

local function buildStand(parent: Instance, def: FurnitureCatalog.ItemDef, position: Vector3)
	local pedestal = makePart({
		Name = "Stand_" .. def.id,
		Size = Vector3.new(11, 0.6, 11),
		CFrame = CFrame.new(position + Vector3.new(0, 0.3, 0)),
		Color = Color3.fromRGB(230, 230, 235),
		Material = Enum.Material.SmoothPlastic,
		Parent = parent,
	})

	local display = FurnitureBuilder.build(def)
	display.Name = "Display_" .. def.id
	display:PivotTo(CFrame.new(position + Vector3.new(0, 0.6 + def.size.Y / 2, 0)))
	FurnitureBuilder.setPlaced(display)
	display.Parent = parent

	addBillboard(pedestal, def.size.Y + 3, {
		def.name,
		string.format("%s %s", Util.formatNumber(def.price), Config.CURRENCY_NAME),
	}, 70, false)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "구매"
	prompt.ObjectText = string.format("%s · %s %s · 무게 %d", def.name, Util.formatNumber(def.price), Config.CURRENCY_NAME, def.weight)
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = pedestal
	prompt.Triggered:Connect(function(player)
		buy(player, def)
	end)
end

local function buildMarket(mart: MapLayout.Mart)
	local market = Instance.new("Model")
	market.Name = "Market_" .. mart.id

	local half = MARKET_SIZE / 2
	local center = Vector3.new(mart.x, 0, mart.z)

	makePart({
		Name = "Floor",
		Size = Vector3.new(MARKET_SIZE, 0.2, MARKET_SIZE),
		CFrame = CFrame.new(center + Vector3.new(0, 0.1, 0)),
		Color = Color3.fromRGB(200, 195, 185),
		Material = Enum.Material.Concrete,
		Parent = market,
	})

	for _, corner in ipairs({ Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) }) do
		makePart({
			Name = "Pillar",
			Size = Vector3.new(2, ROOF_HEIGHT, 2),
			CFrame = CFrame.new(center + corner * (half - 1) + Vector3.new(0, ROOF_HEIGHT / 2, 0)),
			Color = Color3.fromRGB(240, 240, 240),
			Parent = market,
		})
	end

	local roofColor = if mart.shop == "luxury" then Color3.fromRGB(120, 70, 170) else Color3.fromRGB(220, 70, 60)
	local roof = makePart({
		Name = "Roof",
		Size = Vector3.new(MARKET_SIZE + 2, 1, MARKET_SIZE + 2),
		CFrame = CFrame.new(center + Vector3.new(0, ROOF_HEIGHT + 0.5, 0)),
		Color = roofColor,
		Parent = market,
	})
	addBillboard(roof, 6, { mart.name, "가구 팔아요" }, 800, true)

	local light = Instance.new("PointLight")
	light.Range = 40
	light.Brightness = 1.5
	light.Parent = roof

	-- 이 마트에서 파는 가구만
	local stock = {}
	for _, def in ipairs(FurnitureCatalog.list) do
		if def.shop == mart.shop then
			table.insert(stock, def)
		end
	end

	local columns = math.min(COLUMNS, #stock)
	local rows = math.ceil(#stock / math.max(columns, 1))
	for i, def in ipairs(stock) do
		local col = (i - 1) % columns
		local row = math.floor((i - 1) / columns)
		local x = (col - (columns - 1) / 2) * SPACING_X
		local z = (row - (rows - 1) / 2) * SPACING_Z
		buildStand(market, def, center + Vector3.new(x, 0.2, z))
	end

	market.Parent = Workspace
end

function MarketService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn
	for _, mart in ipairs(MapLayout.MARTS) do
		buildMarket(mart)
	end
end

return MarketService
