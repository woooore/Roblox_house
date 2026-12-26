--[[
	MountPanel: 🦁 탈것 화면. 왼쪽 아래 "🦁 탈것" 버튼으로 열고 닫음.

	- 코인으로 사기 → 바로 탐. 산 탈것은 "타기 / 내리기" 버튼
	- 가진 탈것은 "팔기" (두 번 눌러야 팔림). 가게 진열대의 판매 버튼도 가진 사람에게만 보임
	- 단축키 V: 마지막에 탄 탈것 타기 / 내리기
	- 타고 있으면 앉는 동작(애니메이션)을 재생함 (내 캐릭터 애니메이션은 자동으로 다른 사람에게도 보임)
	- 실제 구매·타기는 서버(MountService)가 확인 후 처리
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Mounts = require(ReplicatedStorage.Shared.Mounts)
local Util = require(ReplicatedStorage.Shared.Util)

local player = Players.LocalPlayer

local MountPanel = {}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(parent: Instance, props: { [string]: any }): TextLabel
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

local function ownedList(): { string }
	local raw = player:GetAttribute("OwnedMounts")
	if type(raw) ~= "string" or raw == "" then
		return {}
	end
	return string.split(raw, ",")
end

-- 타고 있는 동안 앉는 동작 재생
local function setupRideAnimation()
	local track: AnimationTrack? = nil
	local function stop()
		if track then
			track:Stop(0.2)
			track = nil
		end
	end
	local function update()
		local riding = player:GetAttribute("Mount") ~= nil
		local character = player.Character
		if not riding or not character then
			stop()
			return
		end
		if track then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		local animate = character:FindFirstChild("Animate")
		local sitFolder = animate and animate:FindFirstChild("sit")
		local animation = sitFolder and sitFolder:FindFirstChildOfClass("Animation")
		if animator and animation then
			track = animator:LoadAnimation(animation)
			if track then
				track.Priority = Enum.AnimationPriority.Action
				track.Looped = true
				track:Play(0.2)
			end
		end
	end
	player:GetAttributeChangedSignal("Mount"):Connect(update)
	player.CharacterAdded:Connect(function()
		track = nil
		task.wait(0.5)
		update()
	end)
	update()
end

function MountPanel.start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Mount") :: RemoteEvent
	setupRideAnimation()

	local gui = Instance.new("ScreenGui")
	gui.Name = "MountPanel"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local openButton = Instance.new("TextButton")
	openButton.Name = "OpenMounts"
	openButton.Size = UDim2.fromOffset(110, 36)
	openButton.AnchorPoint = Vector2.new(0, 1)
	openButton.Position = UDim2.new(0, 248, 1, -16)
	openButton.BackgroundColor3 = Color3.fromRGB(230, 150, 40)
	openButton.Font = Enum.Font.GothamBold
	openButton.TextSize = 18
	openButton.TextColor3 = Color3.new(1, 1, 1)
	openButton.Text = "🦁 탈것"
	openButton.Parent = gui
	corner(openButton, 8)

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(1, 1)
	panel.Position = UDim2.new(1, -12, 1, -16)
	panel.Size = UDim2.fromOffset(440, 430)
	panel.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	panel.BackgroundTransparency = 0.05
	panel.Visible = false
	panel.Parent = gui
	corner(panel, 12)

	label(panel, {
		Position = UDim2.fromOffset(16, 8),
		Size = UDim2.new(1, -70, 0, 32),
		TextSize = 19,
		Text = "🦁 탈것 (코인 구매 · 속도/코인/XP UP!)",
	})
	label(panel, {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -8),
		Size = UDim2.new(1, -32, 0, 20),
		TextSize = 12,
		TextColor3 = Color3.fromRGB(190, 190, 200),
		Text = "트리 광장 탈것 가게·여기서 구매, 팔면 70% · 탈것 버튼으로 내리기 [V] · 숨으면 내림",
	})

	local close = Instance.new("TextButton")
	close.Size = UDim2.fromOffset(34, 34)
	close.Position = UDim2.new(1, -44, 0, 8)
	close.BackgroundColor3 = Color3.fromRGB(70, 70, 80)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 18
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Text = "X"
	close.Parent = panel
	corner(close, 6)

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(12, 48)
	list.Size = UDim2.new(1, -24, 1, -84)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	local rows: { [string]: TextButton } = {}
	local sellButtons: { [string]: TextButton } = {}
	local confirming: string? = nil -- "팔기"를 한 번 누른 탈것
	local confirmToken = 0
	local refresh: () -> ()
	for i, def in ipairs(Mounts.LIST) do
		local row = Instance.new("Frame")
		row.Size = UDim2.new(1, -10, 0, 54)
		row.BackgroundColor3 = Color3.fromRGB(45, 45, 55)
		row.LayoutOrder = i
		row.Parent = list
		corner(row, 8)
		label(row, {
			Position = UDim2.fromOffset(12, 4),
			Size = UDim2.new(1, -212, 0, 26),
			TextSize = 18,
			Text = string.format("%s %s", def.emoji, def.name),
		})
		label(row, {
			Position = UDim2.fromOffset(12, 30),
			Size = UDim2.new(1, -212, 0, 18),
			TextScaled = true,
			TextColor3 = Color3.fromRGB(255, 220, 120),
			Text = string.format("💰 %s · 속도·코인·XP +%d%%", Mounts.priceText(def), def.bonusPercent),
		})
		local action = Instance.new("TextButton")
		action.AnchorPoint = Vector2.new(1, 0.5)
		action.Position = UDim2.new(1, -10, 0.5, 0)
		action.Size = UDim2.fromOffset(100, 36)
		action.Font = Enum.Font.GothamBold
		action.TextSize = 16
		action.TextColor3 = Color3.new(1, 1, 1)
		action.Parent = row
		corner(action, 6)
		rows[def.id] = action

		if not def.pass then
			local sell = Instance.new("TextButton")
			sell.AnchorPoint = Vector2.new(1, 0.5)
			sell.Position = UDim2.new(1, -116, 0.5, 0)
			sell.Size = UDim2.fromOffset(84, 36)
			sell.BackgroundColor3 = Color3.fromRGB(110, 90, 60)
			sell.Font = Enum.Font.GothamBold
			sell.TextSize = 13
			sell.TextColor3 = Color3.new(1, 1, 1)
			sell.Visible = false
			sell.Parent = row
			corner(sell, 6)
			sellButtons[def.id] = sell
			sell.Activated:Connect(function()
				if confirming == def.id then
					confirming = nil
					remote:FireServer("sell", def.id)
				else
					-- 실수로 팔지 않게 한 번 더 물어봄 (3초 지나면 취소)
					confirming = def.id
					confirmToken += 1
					local token = confirmToken
					task.delay(3, function()
						if token == confirmToken then
							confirming = nil
							refresh()
						end
					end)
				end
				refresh()
			end)
		end

		action.Activated:Connect(function()
			if player:GetAttribute("Mount") == def.id then
				remote:FireServer("dismount")
			elseif table.find(ownedList(), def.id) then
				remote:FireServer("ride", def.id)
			else
				remote:FireServer("buy", def.id)
			end
		end)
	end

	-- 가게 진열대의 "이 탈것 팔기" 버튼은 가진 탈것만
	local function refreshSellPrompt(prompt: Instance)
		if prompt:IsA("ProximityPrompt") then
			prompt.Enabled = table.find(ownedList(), prompt:GetAttribute("MountId")) ~= nil
		end
	end
	CollectionService:GetInstanceAddedSignal("MountSellPrompt"):Connect(refreshSellPrompt)

	refresh = function()
		local owned = ownedList()
		for id, button in pairs(sellButtons) do
			local def = Mounts.get(id)
			button.Visible = def ~= nil and table.find(owned, id) ~= nil
			if def then
				button.Text = if confirming == id then "정말 팔기?" else string.format("팔기\n%s", Util.formatNumber(Config.sellPrice(def.price)))
			end
			button.BackgroundColor3 = if confirming == id then Color3.fromRGB(200, 60, 60) else Color3.fromRGB(110, 90, 60)
		end
		for _, prompt in ipairs(CollectionService:GetTagged("MountSellPrompt")) do
			refreshSellPrompt(prompt)
		end
		local current = player:GetAttribute("Mount")
		for id, action in pairs(rows) do
			if current == id then
				action.Text = "내리기"
				action.BackgroundColor3 = Color3.fromRGB(200, 70, 70)
			elseif table.find(owned, id) then
				action.Text = "타기"
				action.BackgroundColor3 = Color3.fromRGB(60, 170, 90)
			else
				action.Text = "사기"
				action.BackgroundColor3 = Color3.fromRGB(0, 140, 230)
			end
		end
		openButton.Text = if current then "🦁 내리기" else "🦁 탈것"
	end
	player:GetAttributeChangedSignal("OwnedMounts"):Connect(refresh)
	player:GetAttributeChangedSignal("Mount"):Connect(refresh)
	refresh()

	openButton.Activated:Connect(function()
		if player:GetAttribute("Mount") then
			remote:FireServer("dismount") -- 버튼 글자가 "내리기"일 때는 바로 내림 (휴대폰엔 V키가 없음)
			return
		end
		panel.Visible = not panel.Visible
		if panel.Visible then
			-- 다른 큰 창은 닫기 (겹치지 않게)
			local playerGui = player:FindFirstChild("PlayerGui")
			local decorate = playerGui and playerGui:FindFirstChild("Decorate")
			if decorate then
				for _, child in ipairs(decorate:GetChildren()) do
					if child:IsA("Frame") then
						child.Visible = false
					end
				end
			end
		end
	end)
	close.Activated:Connect(function()
		panel.Visible = false
	end)

	-- V키: 마지막에 탄(또는 가진 첫) 탈것 타기/내리기
	local lastRidden: string? = nil
	player:GetAttributeChangedSignal("Mount"):Connect(function()
		local current = player:GetAttribute("Mount")
		if current then
			lastRidden = current
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or input.KeyCode ~= Enum.KeyCode.V then
			return
		end
		if player:GetAttribute("Mount") then
			remote:FireServer("dismount")
			return
		end
		local owned = ownedList()
		local id = if lastRidden and table.find(owned, lastRidden) then lastRidden else owned[#owned] -- 판 탈것이면 다른 걸로
		if id then
			remote:FireServer("ride", id)
		end
	end)
end

return MountPanel
