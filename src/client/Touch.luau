--[[
	Touch: 휴대폰·태블릿(키보드 없음)용 도우미.

	- 안내 글자는 키를 [G] 처럼 대괄호로 적음 → 터치 기기에서는 그 부분을 지움 (Localizer 가 처리)
	- E/F/R 버튼(ProximityPrompt)은 로블록스가 터치 버튼으로 바꿔 줌. 꾹 누르기도 됨
	- 내려놓기·나오기는 여기서 만드는 큰 버튼을 누름 (점프 버튼 위)
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Touch = {}

function Touch.enabled(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- "들고 가서 [G] 내려놓기" → "들고 가서 내려놓기"
function Touch.stripKeys(text: string): string
	return (string.gsub(text, "%s?%[[EFGRV]%]", ""))
end

-- 점프 버튼 위의 큰 버튼 (처음엔 숨겨져 있음)
function Touch.button(text: string, color: Color3, onTap: () -> ()): TextButton
	local gui = Instance.new("ScreenGui")
	gui.Name = "TouchButton"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local button = Instance.new("TextButton")
	button.AnchorPoint = Vector2.new(1, 0.5)
	button.Position = UDim2.new(1, -20, 0.5, 10)
	button.Size = UDim2.fromOffset(140, 54)
	button.BackgroundColor3 = color
	button.Font = Enum.Font.GothamBold
	button.TextSize = 20
	button.TextColor3 = Color3.new(1, 1, 1)
	button.Text = text
	button.Visible = false
	button.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = button
	button.Activated:Connect(onTap)
	return button
end

return Touch
