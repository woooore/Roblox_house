--[[
	SellService: 💵 가구 판매소 (마트 동쪽 옆).

	- 가구를 들고 가서 E키를 꾹 → 원래 가격의 Config.SELL_RATE (70%) 코인
	- 훔친 가구도 팔 수 있음! 대신 팔면 원래 주인이 되찾을 수 없고, 훔치기 경험치는 안 줌
	  (경험치를 원하면 내 집에 놓기, 코인을 원하면 팔기)
	- 위치는 src/shared/MapLayout.luau 의 SELL_SHOP
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local Util = require(ReplicatedStorage.Shared.Util)
local DataService = require(script.Parent.DataService)
local FurnitureService = require(script.Parent.FurnitureService)

local SellService = {}

local ROOF_HEIGHT = 16
local GREEN = Color3.fromRGB(60, 170, 90)

local notify: (player: Player, message: string, kind: string?) -> () = function() end

local function makePart(parent: Instance, props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

local function sell(player: Player)
	if not FurnitureService.isCarrying(player) then
		notify(player, "팔 가구를 들고 오세요! 가구 앞에서 들기 버튼을 누르면 돼요 [E]", "info")
		return
	end
	local sold = FurnitureService.takeCarried(player)
	if not sold then
		return
	end
	local price = Config.sellPrice(sold.def.price)
	DataService.addMoney(player, price)
	notify(player, string.format(if sold.stolen then "💵 훔친 %s 판매 완료! +%s %s" else "💵 %s 판매 완료! +%s %s", sold.def.name, Util.formatNumber(price), Config.CURRENCY_NAME), "success")

	local victim = if sold.stolen and sold.ownerUserId then Players:GetPlayerByUserId(sold.ownerUserId) else nil
	if victim then
		notify(victim, string.format("😭 %s님이 훔쳐간 당신의 %s을(를) 팔아버렸어요...", player.DisplayName, sold.def.name), "fail")
	end
end

local function buildShop()
	local shop = MapLayout.SELL_SHOP
	local center = Vector3.new(shop.x, 0, shop.z)
	local hx, hz = shop.sizeX / 2, shop.sizeZ / 2
	local model = Instance.new("Model")
	model.Name = "SellShop"

	makePart(model, {
		Name = "Floor",
		Size = Vector3.new(shop.sizeX, 0.2, shop.sizeZ),
		CFrame = CFrame.new(center + Vector3.new(0, 0.1, 0)),
		Color = Color3.fromRGB(205, 220, 205),
		Material = Enum.Material.Concrete,
	})
	for _, x in ipairs({ -1, 1 }) do
		for _, z in ipairs({ -1, 1 }) do
			makePart(model, {
				Name = "Pillar",
				Size = Vector3.new(1.4, ROOF_HEIGHT, 1.4),
				CFrame = CFrame.new(center + Vector3.new(x * (hx - 1), ROOF_HEIGHT / 2, z * (hz - 1))),
				Color = Color3.fromRGB(245, 245, 240),
			})
		end
	end
	local roof = makePart(model, {
		Name = "Roof",
		Size = Vector3.new(shop.sizeX + 2, 1, shop.sizeZ + 2),
		CFrame = CFrame.new(center + Vector3.new(0, ROOF_HEIGHT + 0.5, 0)),
		Color = GREEN,
	})
	local roofLight = Instance.new("PointLight")
	roofLight.Range = 40
	roofLight.Brightness = 1.2
	roofLight.Color = Color3.fromRGB(255, 240, 210)
	roofLight.Parent = makePart(model, {
		Name = "Light",
		Size = Vector3.new(5, 0.3, 5),
		CFrame = CFrame.new(center + Vector3.new(0, ROOF_HEIGHT - 0.2, 0)),
		Color = Color3.fromRGB(255, 245, 220),
		Material = Enum.Material.Neon,
		CanCollide = false,
	})
	-- 지붕 위 커다란 금화
	makePart(model, {
		Name = "BigCoin",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(1, 8, 8),
		CFrame = CFrame.new(center + Vector3.new(0, ROOF_HEIGHT + 5, 0)),
		Color = Color3.fromRGB(255, 205, 60),
		Material = Enum.Material.Metal,
		CanCollide = false,
	})

	-- 가운데 저울판: 여기 가까이 와서 E키
	local pad = makePart(model, {
		Name = "SellPad",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.3, 12, 12),
		CFrame = CFrame.new(center + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = GREEN,
		Material = Enum.Material.Neon,
	})
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = string.format("💵 원래 가격의 %d%%", math.floor(Config.SELL_RATE * 100 + 0.5))
	prompt.ActionText = "들고 있는 가구 팔기"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.8 -- 실수로 팔지 않게 꾹
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad
	prompt.Triggered:Connect(sell)

	-- 간판
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(300, 80)
	gui.StudsOffset = Vector3.new(0, 12, 0)
	gui.MaxDistance = 500
	gui.Parent = roof
	for i, text in ipairs({ "💵 가구 판매소", string.format("가구를 들고 오면 %d%% 가격에 삽니다", math.floor(Config.SELL_RATE * 100 + 0.5)) }) do
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 0.5)
		label.Position = UDim2.fromScale(0, (i - 1) * 0.5)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextStrokeTransparency = 0.3
		label.TextColor3 = if i == 1 then Color3.new(1, 1, 1) else Color3.fromRGB(150, 255, 170)
		label.Text = text
		label.Parent = gui
	end

	model.Parent = Workspace
end

function SellService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn
	buildShop()
end

return SellService
