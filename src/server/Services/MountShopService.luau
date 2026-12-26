--[[
	MountShopService: 🦁 탈것 가게. 계절 광장(크리스마스 트리) 양옆에 진열대가 있음.

	- 진열대에서 E키: 코인으로 사기 / 이미 가졌으면 타기·내리기
	- 진열대에서 R키 꾹: 가진 탈것을 Config.SELL_RATE (70%) 가격에 팔기
	  (판매 버튼은 가진 사람에게만 보임 — MountPanel 이 "MountId" Attribute 를 보고 숨김)
	- 위치는 src/shared/MapLayout.luau 의 MOUNT_SHOP, 사고파는 처리는 MountService
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local Mounts = require(ReplicatedStorage.Shared.Mounts)
local Util = require(ReplicatedStorage.Shared.Util)
local MountService = require(script.Parent.MountService)

local MountShopService = {}

local SPACING = 14 -- 진열대 사이 거리 (가격표가 안 겹치게 넓게)
local GOLD = Color3.fromRGB(245, 200, 80)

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

local function billboard(part: BasePart, offsetY: number, size: UDim2, maxDistance: number, lines: { { any } })
	local gui = Instance.new("BillboardGui")
	gui.Size = size
	gui.StudsOffset = Vector3.new(0, offsetY, 0)
	gui.MaxDistance = maxDistance
	gui.Parent = part
	for i, line in ipairs(lines) do
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1 / #lines)
		label.Position = UDim2.fromScale(0, (i - 1) / #lines)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextStrokeTransparency = 0.3
		label.Text = line[1]
		label.TextColor3 = line[2]
		label.Parent = gui
	end
end

-- cf: 진열대 바닥 가운데 (앞 = 트리 쪽)
local function buildStand(parent: Instance, def: Mounts.MountDef, cf: CFrame)
	local stand = makePart(parent, {
		Name = "MountStand_" .. def.id,
		Size = Vector3.new(8, 0.8, 8),
		CFrame = cf * CFrame.new(0, 0.6, 0),
		Color = Color3.fromRGB(58, 58, 72),
	})
	makePart(parent, {
		Name = "StandTrim",
		Size = Vector3.new(8.3, 0.12, 8.3),
		CFrame = cf * CFrame.new(0, 1, 0),
		Color = GOLD,
		Material = Enum.Material.Neon,
		CanCollide = false,
	})

	-- 진열용 모델 (고정)
	local display = Mounts.build(def)
	display.Name = "MountDisplay_" .. def.id
	for _, descendant in ipairs(display:GetDescendants()) do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
		elseif descendant:IsA("WeldConstraint") then
			descendant:Destroy()
		end
	end
	display:PivotTo(cf * CFrame.new(0, 1.06, 0))
	display.Parent = parent

	billboard(stand, Mounts.seatY(def) + 5, UDim2.fromOffset(200, 78), 70, {
		{ string.format("%s %s", def.emoji, def.name), Color3.new(1, 1, 1) },
		{ "💰 " .. Mounts.priceText(def), Color3.fromRGB(255, 214, 102) },
		{ string.format("⚡ 속도·코인·XP +%d%%", def.bonusPercent), Color3.fromRGB(130, 240, 190) },
	})

	local buyPrompt = Instance.new("ProximityPrompt")
	buyPrompt.ObjectText = string.format("%s %s · %s", def.emoji, def.name, Mounts.priceText(def))
	buyPrompt.ActionText = if def.pass then "로벅스 구매 / 타기" else "코인 구매 / 타기"
	buyPrompt.KeyboardKeyCode = Enum.KeyCode.E
	buyPrompt.HoldDuration = 0.3
	buyPrompt.MaxActivationDistance = 9
	buyPrompt.RequiresLineOfSight = false
	buyPrompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	buyPrompt.Parent = stand
	buyPrompt.Triggered:Connect(function(player)
		MountService.buyOrRide(player, def.id)
	end)

	if not def.pass then
		local sellPrompt = Instance.new("ProximityPrompt")
		sellPrompt.ObjectText = string.format("💵 %s %s", Util.formatNumber(Config.sellPrice(def.price)), Config.CURRENCY_NAME)
		sellPrompt.ActionText = "이 탈것 팔기"
		sellPrompt.KeyboardKeyCode = Enum.KeyCode.R
		sellPrompt.GamepadKeyCode = Enum.KeyCode.ButtonY
		sellPrompt.HoldDuration = 1.5 -- 실수로 팔지 않게 길게
		sellPrompt.MaxActivationDistance = 9
		sellPrompt.RequiresLineOfSight = false
		sellPrompt.UIOffset = Vector2.new(0, 80) -- E 버튼과 안 겹치게
		sellPrompt:SetAttribute("MountId", def.id)
		CollectionService:AddTag(sellPrompt, "MountSellPrompt")
		sellPrompt.Parent = stand
		sellPrompt.Triggered:Connect(function(player)
			MountService.sell(player, def.id)
		end)
	end
end

function MountShopService.init()
	local model = Instance.new("Model")
	model.Name = "MountShop"

	-- 싼 것부터 남쪽 줄, 나머지는 북쪽 줄
	local first = math.floor(#Mounts.LIST / #MapLayout.MOUNT_SHOP)
	local index = 1
	for row, area in ipairs(MapLayout.MOUNT_SHOP) do
		-- 트리(광장 가운데)를 바라보게
		local center = Vector3.new(area.x, 0, area.z)
		local base = CFrame.lookAt(center, Vector3.new(area.x, 0, MapLayout.PLAZA.z))

		makePart(model, {
			Name = "Carpet",
			Size = Vector3.new(area.sizeX, 0.2, area.sizeZ),
			CFrame = base * CFrame.new(0, 0.1, 0),
			Color = Color3.fromRGB(240, 195, 105),
		})
		-- 뒤쪽 간판
		for _, x in ipairs({ -12, 12 }) do
			makePart(model, {
				Name = "SignPost",
				Size = Vector3.new(0.8, 14, 0.8),
				CFrame = base * CFrame.new(x, 7, area.sizeZ / 2 - 1),
				Color = Color3.fromRGB(110, 75, 45),
				Material = Enum.Material.Wood,
			})
		end
		local sign = makePart(model, {
			Name = "Sign",
			Size = Vector3.new(26, 3.5, 0.6),
			CFrame = base * CFrame.new(0, 13, area.sizeZ / 2 - 1),
			Color = Color3.fromRGB(230, 145, 40),
		})
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.CanvasSize = Vector2.new(780, 105)
			gui.Parent = sign
			local label = Instance.new("TextLabel")
			label.Size = UDim2.fromScale(1, 1)
			label.BackgroundTransparency = 1
			label.Font = Enum.Font.GothamBlack
			label.TextScaled = true
			label.TextColor3 = Color3.new(1, 1, 1)
			label.Text = "🦁 탈것 가게"
			label.Parent = gui
		end
		local light = Instance.new("PointLight")
		light.Range = 40
		light.Brightness = 1.2
		light.Color = Color3.fromRGB(255, 230, 180)
		light.Parent = sign

		local count = if row < #MapLayout.MOUNT_SHOP then first else #Mounts.LIST - index + 1
		for slot = 1, count do
			local def = Mounts.LIST[index]
			buildStand(model, def, base * CFrame.new((slot - (count + 1) / 2) * SPACING, 0, -1))
			index += 1
		end
	end

	model.Parent = Workspace
end

return MountShopService
