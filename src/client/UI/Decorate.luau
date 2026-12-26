--[[
	Decorate: 🎨 집 꾸미기 화면. 왼쪽 "🎨 꾸미기" 버튼으로 열고 닫음.

	- 벽 / 지붕 / 바닥 색 고르기 (✨ 붙은 건 프리미엄 인테리어 게임패스)
	- 스티커: 고르면 "붙이기 모드" → 내 집 벽을 클릭/터치할 때마다 붙음
	- 실제 저장·적용은 서버(HouseService)가 권한 확인 후 처리
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local HouseSkins = require(ReplicatedStorage.Shared.HouseSkins)
local Monetization = require(ReplicatedStorage.Shared.Monetization)

local player = Players.LocalPlayer

local Decorate = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function button(parent: Instance, textValue: string, size: UDim2, color: Color3): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.BackgroundColor3 = color
	b.Font = Enum.Font.GothamBold
	b.TextSize = 14
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextStrokeTransparency = 0.5
	b.Text = textValue
	b.Parent = parent
	corner(b, 6)
	return b
end

-- 내 집터 모델 찾기
local function myPlot(): Model?
	local plots = Workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, model in ipairs(plots:GetChildren()) do
		if model:GetAttribute("OwnerUserId") == player.UserId then
			return model :: Model
		end
	end
	return nil
end

-- 잠긴 스킨을 누르면 해당 게임패스 구매 창
local function promptPass(key: string, status: TextLabel)
	for _, pass in ipairs(Monetization.PASSES) do
		if pass.key == key then
			if pass.id == 0 then
				status.Text = string.format("🔒 %s 필요 (아직 준비 중)", pass.name)
			else
				status.Text = string.format("🔒 %s 필요", pass.name)
				MarketplaceService:PromptGamePassPurchase(player, pass.id)
			end
			return
		end
	end
end

function Decorate.start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Decorate") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "Decorate"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local openButton = button(gui, "🎨 꾸미기", UDim2.fromOffset(110, 36), Color3.fromRGB(230, 120, 180))
	openButton.Name = "OpenDecorate"
	openButton.AnchorPoint = Vector2.new(0, 1)
	openButton.Position = UDim2.new(0, 130, 1, -16)
	openButton.TextSize = 18

	local panel = Instance.new("Frame")
	-- 오른쪽 아래 (왼쪽 위 채팅창·왼쪽 아래 버튼과 안 겹치게)
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(1, -12, 1, -16)
	panel.Size = UDim2.fromOffset(380, 440)
	panel.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	panel.BackgroundTransparency = 0.05
	panel.Visible = false
	panel.Parent = gui
	corner(panel, 12)

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(14, 6)
	title.Size = UDim2.new(1, -60, 0, 32)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 20
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Text = "🎨 집 꾸미기"
	title.Parent = panel

	local close = button(panel, "X", UDim2.fromOffset(30, 30), Color3.fromRGB(200, 60, 60))
	close.Position = UDim2.new(1, -40, 0, 8)

	local status = Instance.new("TextLabel")
	status.Position = UDim2.new(0, 14, 1, -28)
	status.Size = UDim2.new(1, -28, 0, 22)
	status.BackgroundTransparency = 1
	status.Font = Enum.Font.Gotham
	status.TextSize = 13
	status.TextColor3 = Color3.fromRGB(255, 214, 102)
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.Text = ""
	status.Parent = panel

	-- 탭
	local tabs = { { key = "wall", name = "벽" }, { key = "roof", name = "지붕" }, { key = "floor", name = "바닥" }, { key = "sticker", name = "스티커" } }
	local tabBar = Instance.new("Frame")
	tabBar.Position = UDim2.fromOffset(14, 44)
	tabBar.Size = UDim2.new(1, -28, 0, 32)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = panel
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabBar

	local content = Instance.new("ScrollingFrame")
	content.Position = UDim2.fromOffset(14, 84)
	content.Size = UDim2.new(1, -28, 1, -120)
	content.BackgroundTransparency = 1
	content.BorderSizePixel = 0
	content.ScrollBarThickness = 6
	content.AutomaticCanvasSize = Enum.AutomaticSize.Y
	content.CanvasSize = UDim2.new()
	content.Parent = panel
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.fromOffset(80, 60)
	grid.CellPadding = UDim2.fromOffset(6, 6)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = content

	-- 붙이기 모드 안내
	local placeHint = Instance.new("TextButton")
	placeHint.AnchorPoint = Vector2.new(0.5, 0)
	placeHint.Position = UDim2.new(0.5, 0, 0, 70)
	placeHint.Size = UDim2.fromOffset(460, 40)
	placeHint.BackgroundColor3 = Color3.fromRGB(230, 120, 180)
	placeHint.Font = Enum.Font.GothamBold
	placeHint.TextSize = 16
	placeHint.TextColor3 = Color3.new(1, 1, 1)
	placeHint.Visible = false
	placeHint.Parent = gui
	corner(placeHint, 8)

	local placing: HouseSkins.Sticker? = nil
	local currentTab = "wall"

	local function stopPlacing()
		placing = nil
		placeHint.Visible = false
	end

	local function startPlacing(sticker: HouseSkins.Sticker)
		placing = sticker
		panel.Visible = false
		placeHint.Text = string.format("%s 붙이기: 내 집 벽을 누르세요  (여기 누르면 끝)", sticker.emoji)
		placeHint.Visible = true
	end

	local function canDecorate(): boolean
		local plot = myPlot()
		if not plot then
			return false
		end
		if (plot:GetAttribute("HouseStage") or 0) < HouseSkins.MIN_STAGE then
			status.Text = "꾸미기는 오두막부터! 먼저 집 표지판에서 확장하세요"
			return false
		end
		return true
	end

	local render: () -> ()
	local function colorCell(category: string, option: HouseSkins.ColorOption, order: number)
		local unlocked = HouseSkins.canUse(player, option.pass)
		local label = if unlocked then option.name else "🔒 " .. option.name
		local cell = button(content, label, UDim2.fromOffset(80, 60), option.color)
		cell.LayoutOrder = order
		cell.TextWrapped = true
		cell.TextSize = 13
		cell.Activated:Connect(function()
			if not unlocked then
				promptPass(option.pass :: string, status)
				return
			end
			if canDecorate() then
				status.Text = string.format("%s 적용!", option.name)
				remote:FireServer("color", category, option.id)
			end
		end)
	end

	render = function()
		for _, child in ipairs(content:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if currentTab == "sticker" then
			for i, sticker in ipairs(HouseSkins.STICKERS) do
				local unlocked = HouseSkins.canUse(player, sticker.pass)
				local cell = button(content, sticker.emoji, UDim2.fromOffset(80, 60), Color3.fromRGB(60, 60, 75))
				cell.LayoutOrder = i
				cell.TextSize = 30
				if not unlocked then
					cell.Text = sticker.emoji .. "🔒"
					cell.TextTransparency = 0.4
				end
				cell.Activated:Connect(function()
					if not unlocked then
						promptPass(sticker.pass :: string, status)
						return
					end
					if canDecorate() then
						startPlacing(sticker)
					end
				end)
			end
			local undo = button(content, "↩ 하나 떼기", UDim2.fromOffset(80, 60), Color3.fromRGB(90, 90, 100))
			undo.LayoutOrder = 1000
			undo.TextWrapped = true
			undo.Activated:Connect(function()
				remote:FireServer("undoSticker")
			end)
			local clear = button(content, "🧽 모두 떼기", UDim2.fromOffset(80, 60), Color3.fromRGB(160, 70, 70))
			clear.LayoutOrder = 1001
			clear.TextWrapped = true
			clear.Activated:Connect(function()
				remote:FireServer("clearStickers")
			end)
		else
			local options = HouseSkins.options(currentTab) or {}
			for i, option in ipairs(options) do
				colorCell(currentTab, option, i)
			end
		end
	end

	local tabButtons: { [string]: TextButton } = {}
	local function selectTab(key: string)
		currentTab = key
		for k, b in pairs(tabButtons) do
			b.BackgroundColor3 = if k == key then Color3.fromRGB(230, 120, 180) else Color3.fromRGB(70, 70, 85)
		end
		status.Text = ""
		render()
	end
	for i, tab in ipairs(tabs) do
		local b = button(tabBar, tab.name, UDim2.fromOffset(80, 32), Color3.fromRGB(70, 70, 85))
		b.LayoutOrder = i
		b.Activated:Connect(function()
			selectTab(tab.key)
		end)
		tabButtons[tab.key] = b
	end
	selectTab("wall")

	-- 게임패스를 사면 잠금 해제 표시 갱신
	for _, pass in ipairs(Monetization.PASSES) do
		player:GetAttributeChangedSignal("Pass_" .. pass.key):Connect(function()
			if panel.Visible then
				render()
			end
		end)
	end

	openButton.Activated:Connect(function()
		stopPlacing()
		panel.Visible = not panel.Visible
		status.Text = ""
		if panel.Visible then
			render()
		end
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)
	placeHint.Activated:Connect(stopPlacing)

	-- 붙이기 모드: 클릭/터치한 곳이 내 집 벽이면 서버에 요청
	local function placeAt(position: Vector3)
		local plot = myPlot()
		local house = plot and plot:FindFirstChild("House")
		local camera = Workspace.CurrentCamera
		if not placing or not house or not camera then
			return
		end
		local ray = camera:ScreenPointToRay(position.X, position.Y) -- 입력 위치는 위쪽 메뉴 줄을 뺀 좌표라 Screen 기준
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { house }
		local result = Workspace:Raycast(ray.Origin, ray.Direction * 300, params)
		if result and result.Instance.Name == "Wall" then
			remote:FireServer("sticker", (placing :: HouseSkins.Sticker).id, result.Instance, { result.Position, result.Normal })
		end
	end

	-- 터치는 손을 뗄 때, 거의 안 움직였을 때만 붙임 (화면을 돌리려고 문지를 때마다 붙지 않게)
	local touches: { [InputObject]: Vector3 } = {}
	UserInputService.InputEnded:Connect(function(input)
		local start = touches[input]
		touches[input] = nil
		if start and (input.Position - start).Magnitude < 14 then
			placeAt(input.Position)
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not placing or processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			stopPlacing()
			return
		end
		if input.UserInputType == Enum.UserInputType.Touch then
			touches[input] = input.Position
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			placeAt(input.Position)
		end
	end)

	-- 다른 곳(마트 등)에 가거나 리스폰하면 붙이기 모드 해제
	player.CharacterAdded:Connect(stopPlacing)
end

return Decorate
