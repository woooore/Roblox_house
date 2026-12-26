--[[
	Shop: 로벅스 상점 화면. 왼쪽 아래 "🛒 상점" 버튼으로 열고 닫음.
	- 낮은 가격부터 보여줌. 할인 표시는 작은 상품을 따로따로 살 때와 비교한 진짜 할인 (Monetization.worth)
	- 실제 가격은 로블록스에서 다시 확인해서 표시 (나라별 가격이 다를 수 있음)

	구매 창은 로블록스 기본 결제 창이 뜨고, 실제 지급은 서버(MonetizationService)가 함.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Monetization = require(ReplicatedStorage.Shared.Monetization)

local player = Players.LocalPlayer

local Shop = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function text(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextXAlignment = Enum.TextXAlignment.Left
	for key, value in pairs(props) do
		(l :: any)[key] = value
	end
	l.Parent = parent
	return l
end

function Shop.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Shop"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	-- 열기 버튼 (왼쪽 아래 버튼 줄)
	local openButton = Instance.new("TextButton")
	openButton.Name = "OpenShop"
	openButton.Size = UDim2.fromOffset(110, 36)
	openButton.AnchorPoint = Vector2.new(0, 1)
	openButton.Position = UDim2.new(0, 12, 1, -16)
	openButton.BackgroundColor3 = Color3.fromRGB(0, 162, 255)
	openButton.Font = Enum.Font.GothamBold
	openButton.TextSize = 18
	openButton.TextColor3 = Color3.new(1, 1, 1)
	openButton.Text = "🛒 상점"
	openButton.Parent = gui
	corner(openButton, 8)

	-- 상점 창
	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromOffset(500, 460)
	panel.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	panel.Visible = false
	panel.Parent = gui
	corner(panel, 12)

	text(panel, {
		Size = UDim2.new(1, -60, 0, 40),
		Position = UDim2.fromOffset(16, 8),
		TextSize = 24,
		Text = "🛒 상점",
	})

	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(36, 36)
	close.Position = UDim2.new(1, -46, 0, 10)
	close.BackgroundColor3 = Color3.fromRGB(70, 70, 80)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 18
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Text = "X"
	close.Parent = panel
	corner(close, 8)

	local status = text(panel, {
		Size = UDim2.new(1, -32, 0, 24),
		Position = UDim2.new(0, 16, 1, -32),
		TextSize = 14,
		TextColor3 = Color3.fromRGB(255, 214, 102),
		Text = "",
	})

	local list = Instance.new("ScrollingFrame")
	list.Size = UDim2.new(1, -32, 1, -100)
	list.Position = UDim2.fromOffset(16, 56)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local order = 0
	local passButtons: { [string]: TextButton } = {}

	local function header(title: string)
		order += 1
		text(list, {
			Size = UDim2.new(1, -10, 0, 26),
			TextSize = 18,
			TextColor3 = Color3.fromRGB(180, 180, 200),
			Text = title,
			LayoutOrder = order,
		})
	end

	local function note(message: string)
		order += 1
		text(list, {
			Size = UDim2.new(1, -10, 0, 16),
			TextSize = 12,
			Font = Enum.Font.Gotham,
			TextColor3 = Color3.fromRGB(150, 150, 170),
			Text = message,
			LayoutOrder = order,
		})
	end

	local function row(name: string, description: string, robux: number, onBuy: () -> (), worth: number?, percent: number?): (TextButton, TextLabel?)
		order += 1
		local frame = Instance.new("Frame")
		frame.Size = UDim2.new(1, -10, 0, 64)
		frame.BackgroundColor3 = Color3.fromRGB(45, 45, 56)
		frame.LayoutOrder = order
		frame.Parent = list
		corner(frame, 8)

		text(frame, {
			Size = UDim2.new(1, -150, 0, 26),
			Position = UDim2.fromOffset(12, 6),
			TextSize = 18,
			Text = name,
		})
		text(frame, {
			Size = UDim2.new(1, -150, 0, 24),
			Position = UDim2.fromOffset(12, 34),
			TextSize = 13,
			Font = Enum.Font.Gotham,
			TextColor3 = Color3.fromRGB(190, 190, 205),
			TextWrapped = true,
			Text = description,
		})

		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Size = UDim2.fromOffset(120, 40)
		button.Position = UDim2.new(1, -12, 0.5, 0)
		button.BackgroundColor3 = Color3.fromRGB(0, 176, 111)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 16
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Text = string.format("R$ %d", robux)
		button.Parent = frame
		corner(button, 8)
		button.Activated:Connect(onBuy)

		-- 할인: 버튼 위에 줄 그은 가격과 할인율
		local saleLabel: TextLabel? = nil
		if worth and percent and percent > 0 then
			button.Size = UDim2.fromOffset(120, 34)
			button.Position = UDim2.new(1, -12, 0.5, 10)
			button.BackgroundColor3 = Color3.fromRGB(226, 60, 70)
			saleLabel = text(frame, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -12, 0, 3),
				Size = UDim2.fromOffset(120, 20),
				TextSize = 14,
				TextXAlignment = Enum.TextXAlignment.Center,
				TextColor3 = Color3.fromRGB(255, 214, 102),
				RichText = true,
				Text = string.format('<s><font color="#aaaabc">R$ %d</font></s>  -%d%%', worth, percent),
			})
		end
		return button, saleLabel
	end

	-- 로블록스에 등록된 실제 가격으로 맞춤 (다르면 할인 표시는 숨김)
	local function syncPrice(button: TextButton, saleLabel: TextLabel?, id: number, infoType: Enum.InfoType, robux: number)
		if id == 0 then
			return
		end
		task.spawn(function()
			local ok, info = pcall(function()
				return MarketplaceService:GetProductInfo(id, infoType)
			end)
			local price = ok and info and info.PriceInRobux
			if type(price) == "number" and price ~= robux then
				if string.sub(button.Text, 1, 2) == "R$" then
					button.Text = string.format("R$ %d", price)
				end
				if saleLabel then
					saleLabel.Visible = false
				end
			end
		end)
	end

	-- 상품 ID 를 아직 안 넣었을 때: Studio 에서는 테스트로 바로 지급, 실제 서버에서는 "준비 중"
	local function notReady(key: string)
		if RunService:IsStudio() then
			status.Text = "(Studio 테스트) 무료로 바로 지급했어요"
			local remote = ReplicatedStorage:FindFirstChild("Remotes") and ReplicatedStorage.Remotes:FindFirstChild("StudioTestProduct")
			if remote then
				(remote :: RemoteEvent):FireServer(key)
			end
			return
		end
		status.Text = "아직 준비 중인 상품이에요 (상품 ID 미설정)"
	end

	header("영구 패스 (한 번 사면 계속)")
	for _, pass in ipairs(Monetization.byPrice(Monetization.PASSES)) do
		passButtons[pass.key] = row(pass.name, pass.description, pass.robux, function()
			if Monetization.hasPass(player, pass.key) then
				return
			end
			if pass.id == 0 then
				notReady(pass.key)
				return
			end
			status.Text = ""
			MarketplaceService:PromptGamePassPurchase(player, pass.id)
		end)
		syncPrice(passButtons[pass.key], nil, pass.id, Enum.InfoType.GamePass, pass.robux)
	end

	header("아이템 (여러 번 구매 가능)")
	note("할인율은 작은 상품을 따로따로 살 때와 비교한 거예요")
	for _, product in ipairs(Monetization.byPrice(Monetization.PRODUCTS)) do
		local onceKey = "Bought_" .. product.key
		local button, saleLabel
		button, saleLabel = row(product.name, product.description, product.robux, function()
			if product.once and player:GetAttribute(onceKey) then
				return
			end
			if product.id == 0 then
				notReady(product.key)
				return
			end
			status.Text = ""
			MarketplaceService:PromptProductPurchase(player, product.id)
		end, Monetization.worth(product), Monetization.discountPercent(product))
		syncPrice(button, saleLabel, product.id, Enum.InfoType.Product, product.robux)
		if product.once then
			local function refreshOnce()
				if player:GetAttribute(onceKey) then
					button.Text = "구매 완료 ✓"
					button.BackgroundColor3 = Color3.fromRGB(80, 80, 90)
					button.AutoButtonColor = false
					if saleLabel then
						saleLabel.Visible = false
					end
				end
			end
			player:GetAttributeChangedSignal(onceKey):Connect(refreshOnce)
			refreshOnce()
		end
	end

	-- 보유 중인 패스 표시
	local function refreshOwned()
		for key, button in pairs(passButtons) do
			if Monetization.hasPass(player, key) then
				button.Text = "보유 중 ✓"
				button.BackgroundColor3 = Color3.fromRGB(80, 80, 90)
				button.AutoButtonColor = false
			end
		end
	end
	for _, pass in ipairs(Monetization.PASSES) do
		player:GetAttributeChangedSignal("Pass_" .. pass.key):Connect(refreshOwned)
	end
	refreshOwned()

	openButton.Activated:Connect(function()
		panel.Visible = not panel.Visible
		status.Text = ""
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
end

return Shop
