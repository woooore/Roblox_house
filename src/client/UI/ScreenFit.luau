--[[
	ScreenFit: 작은 화면(휴대폰·작은 창)에서 창과 버튼이 잘리지 않게 크기를 줄임.

	- 화면마다 맨 바깥 칸에 UIScale 을 붙여서, 화면이 작을수록 같이 작아짐 (큰 화면에선 원래 크기)
	- 화면 전체를 덮는 칸(숨기 어둡게 하기 등)은 건드리지 않음
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Touch = require(script.Parent.Parent.Touch)

local ScreenFit = {}

-- 이 크기보다 작은 화면부터 줄어듦 (가장 큰 창 460 높이 + 여백)
local BASE_WIDTH, BASE_HEIGHT = 1000, 560
local MIN_SCALE = 0.5

local SCREENS = { "Hud", "Shop", "Minimap", "Decorate", "TintPicker", "MountPanel", "Attendance", "Gift", "Invite" }

-- 휴대폰: 왼쪽 아래는 이동 조작 자리라서 버튼은 아래 가운데, 돈 표시는 왼쪽 중간으로
local TOUCH_POSITIONS = {
	Stats = function(_scale: number)
		return UDim2.new(0, 12, 0.5, 0)
	end,
	Buffs = function(scale: number)
		return UDim2.new(0, 14, 0.5, 4 + 26 * scale)
	end,
	OpenShop = function(scale: number)
		return UDim2.new(0.5, -252 * scale, 1, -10)
	end,
	OpenDecorate = function(scale: number)
		return UDim2.new(0.5, -134 * scale, 1, -10)
	end,
	OpenMounts = function(scale: number)
		return UDim2.new(0.5, -16 * scale, 1, -10)
	end,
	OpenInvite = function(scale: number)
		return UDim2.new(0.5, 102 * scale, 1, -10)
	end,
}

local function currentScale(): number
	local camera = Workspace.CurrentCamera
	local size = if camera then camera.ViewportSize else Vector2.new(BASE_WIDTH, BASE_HEIGHT)
	return math.clamp(math.min(size.X / BASE_WIDTH, size.Y / BASE_HEIGHT), MIN_SCALE, 1)
end

function ScreenFit.start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local scales: { [UIScale]: GuiObject } = {}

	local function refresh()
		local scale = currentScale()
		local touch = Touch.enabled()
		for uiScale, object in pairs(scales) do
			uiScale.Scale = scale
			local place = TOUCH_POSITIONS[object.Name]
			if touch and place then
				object.Position = place(scale)
			end
		end
	end

	local function add(child: Instance)
		if not child:IsA("GuiObject") or (child.Size.X.Scale >= 1 and child.Size.Y.Scale >= 1) then
			return
		end
		local uiScale = Instance.new("UIScale")
		uiScale.Parent = child
		scales[uiScale] = child
		uiScale.Destroying:Connect(function()
			scales[uiScale] = nil
		end)
	end

	for _, name in ipairs(SCREENS) do
		task.spawn(function()
			local gui = playerGui:WaitForChild(name)
			task.wait() -- 화면이 다 만들어진 뒤에
			for _, child in ipairs(gui:GetChildren()) do
				add(child)
			end
			gui.ChildAdded:Connect(function(child)
				add(child)
				refresh()
			end)
			refresh()
		end)
	end

	local connection: RBXScriptConnection? = nil
	local function watchCamera()
		if connection then
			connection:Disconnect()
		end
		local camera = Workspace.CurrentCamera
		if camera then
			connection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
		end
		refresh()
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
	watchCamera()
end

return ScreenFit
