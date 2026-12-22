--[[
	PerkService: 눈에 보이는 유료 효과.

	- 👑 VIP 패스       : 머리 위 "👑 VIP" 표시
	- 🌈 무지개 발자취  : 움직일 때 뒤로 무지개 꼬리
	- 숨거나 투명 물약을 먹으면 전부 꺼짐 (위치가 들키지 않게). 탈것의 불꽃·반짝이도 같이 꺼짐
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Monetization = require(ReplicatedStorage.Shared.Monetization)

local PerkService = {}

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 80)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 230, 120)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(80, 170, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 100, 255)),
})

local function addBadge(head: BasePart)
	local gui = Instance.new("BillboardGui")
	gui.Name = "VipBadge"
	gui.Size = UDim2.fromOffset(90, 26)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 80
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(255, 214, 80)
	label.TextStrokeTransparency = 0.2
	label.Text = "👑 VIP"
	label.Parent = gui
	gui.Parent = head
end

local function addTrail(root: BasePart)
	local top = Instance.new("Attachment")
	top.Name = "TrailTop"
	top.Position = Vector3.new(0, 0.8, 0.5)
	top.Parent = root
	local bottom = Instance.new("Attachment")
	bottom.Name = "TrailBottom"
	bottom.Position = Vector3.new(0, -0.8, 0.5)
	bottom.Parent = root
	local trail = Instance.new("Trail")
	trail.Name = "RainbowTrail"
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Color = RAINBOW
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Lifetime = 0.8
	trail.LightEmission = 0.6
	trail.Parent = root
end

-- 가진 패스에 맞게 효과를 붙이고, 숨음/투명 상태면 끔
local function refresh(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local head = character:FindFirstChild("Head") :: BasePart?
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if head and Monetization.hasPass(player, "VIP") and not head:FindFirstChild("VipBadge") then
		addBadge(head)
	end
	if root and Monetization.hasPass(player, "RainbowTrail") and not root:FindFirstChild("RainbowTrail") then
		addTrail(root)
	end

	local visible = not player:GetAttribute("Hidden") and not player:GetAttribute("Invisible")
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant.Name == "VipBadge" and descendant:IsA("BillboardGui") then
			descendant.Enabled = visible
		elseif descendant:IsA("Trail") or descendant:IsA("Fire") or descendant:IsA("Sparkles") then
			descendant.Enabled = visible
		end
	end
end

function PerkService.init()
	local function watch(player: Player)
		for _, name in ipairs({ "Pass_VIP", "Pass_RainbowTrail", "Hidden", "Invisible", "Mount" }) do
			player:GetAttributeChangedSignal(name):Connect(function()
				refresh(player)
			end)
		end
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 10)
			character:WaitForChild("HumanoidRootPart", 10)
			refresh(player)
		end)
		refresh(player)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end
end

return PerkService
