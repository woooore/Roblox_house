--[[
	TintPicker: 🎨 가구 색 고르기 창.

	- 내 집에 가구를 놓으면 자동으로 뜸 (그냥 두면 8초 뒤 사라짐)
	- 놓인 내 가구에 다가가서 R키 "🎨 색 바꾸기" 로도 열 수 있음
	- 조명 가구는 불빛 색도 같이 바뀜. ✨ 색은 프리미엄 인테리어 게임패스
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local Monetization = require(ReplicatedStorage.Shared.Monetization)

local player = Players.LocalPlayer

local TintPicker = {}

local AUTO_CLOSE_SECONDS = 8

function TintPicker.start()
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("FurnitureTint") :: RemoteEvent

	local gui = Instance.new("ScreenGui")
	gui.Name = "TintPicker"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 6
	gui.Parent = player:WaitForChild("PlayerGui")

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -110)
	panel.Size = UDim2.fromOffset(470, 132)
	panel.BackgroundColor3 = Color3.fromRGB(30, 30, 38)
	panel.BackgroundTransparency = 0.1
	panel.Visible = false
	panel.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = panel

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(12, 6)
	title.Size = UDim2.new(1, -60, 0, 26)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 16
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = panel

	local close = Instance.new("TextButton")
	close.Position = UDim2.new(1, -36, 0, 6)
	close.Size = UDim2.fromOffset(28, 26)
	close.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
	close.Font = Enum.Font.GothamBold
	close.TextSize = 14
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Text = "X"
	close.Parent = panel
	local closeCorner = Instance.new("UICorner")
	closeCorner.CornerRadius = UDim.new(0, 6)
	closeCorner.Parent = close

	local grid = Instance.new("Frame")
	grid.Position = UDim2.fromOffset(12, 38)
	grid.Size = UDim2.new(1, -24, 1, -46)
	grid.BackgroundTransparency = 1
	grid.Parent = panel
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.fromOffset(46, 40)
	layout.CellPadding = UDim2.fromOffset(4, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid

	local currentUid: string? = nil
	local openToken = 0

	local function hide()
		panel.Visible = false
		currentUid = nil
	end

	for i, tint in ipairs(FurnitureCatalog.TINTS) do
		local cell = Instance.new("TextButton")
		cell.LayoutOrder = i
		cell.BackgroundColor3 = tint.color
		cell.Font = Enum.Font.GothamBold
		cell.TextScaled = true
		cell.TextColor3 = Color3.new(1, 1, 1)
		cell.TextStrokeTransparency = 0.3
		cell.Text = if tint.id == "" then "기본" elseif tint.pass then "✨" else ""
		cell.Parent = grid
		local cellCorner = Instance.new("UICorner")
		cellCorner.CornerRadius = UDim.new(0, 6)
		cellCorner.Parent = cell
		cell.Activated:Connect(function()
			if not currentUid then
				return
			end
			if tint.pass and not Monetization.hasPass(player, tint.pass) then
				for _, pass in ipairs(Monetization.PASSES) do
					if pass.key == tint.pass and pass.id ~= 0 then
						MarketplaceService:PromptGamePassPurchase(player, pass.id)
					end
				end
				title.Text = "🔒 ✨ 색은 프리미엄 인테리어 게임패스 (🛒 상점)"
				return
			end
			remote:FireServer("set", currentUid, tint.id)
			openToken += 1 -- 고르는 중엔 자동으로 안 닫힘
		end)
	end

	close.Activated:Connect(hide)

	remote.OnClientEvent:Connect(function(action, uid, itemName)
		if action ~= "open" or type(uid) ~= "string" then
			return
		end
		currentUid = uid
		title.Text = string.format("🎨 %s 색 고르기", tostring(itemName))
		panel.Visible = true
		openToken += 1
		local token = openToken
		task.delay(AUTO_CLOSE_SECONDS, function()
			if openToken == token then
				hide()
			end
		end)
	end)
end

return TintPicker
