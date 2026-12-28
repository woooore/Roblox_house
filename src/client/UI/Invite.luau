--[[
	Invite: 👥 친구 초대 버튼 (왼쪽 아래). 누르면 로블록스 기본 초대 창이 뜸.
	초대할 수 없는 계정(보호자 설정 등)이면 버튼이 안 보임.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")

local Config = require(ReplicatedStorage.Shared.Config)

local player = Players.LocalPlayer

local Invite = {}

function Invite.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Invite"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 5
	gui.Parent = player:WaitForChild("PlayerGui")

	local button = Instance.new("TextButton")
	button.Name = "OpenInvite"
	button.Size = UDim2.fromOffset(150, 36)
	button.AnchorPoint = Vector2.new(0, 1)
	button.Position = UDim2.new(0, 366, 1, -16)
	button.BackgroundColor3 = Color3.fromRGB(46, 160, 90)
	button.Font = Enum.Font.GothamBold
	button.TextSize = 17
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = string.format("👥 친구 초대 +%d%%", Config.FRIEND_PERCENT)
	button.Visible = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button

	button.Activated:Connect(function()
		pcall(function()
			SocialService:PromptGameInvite(player)
		end)
	end)

	local ok, canInvite = pcall(function()
		return SocialService:CanSendGameInviteAsync(player)
	end)
	button.Visible = ok and canInvite
end

return Invite
