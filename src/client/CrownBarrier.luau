--[[
	CrownBarrier: 👑 왕관을 쓴 사람은 집(내 집도 남의 집도)에 못 들어감. 내 화면에서 집마다 투명한 벽을 세움.
	- 왕관을 쓴 사람에게만 보이고 부딪힘. 왕관이 없어지면 바로 사라짐
	- 벽을 뚫고 들어가도 서버(CrownEvent)가 밖으로 되돌려 놓음
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HouseStages = require(ReplicatedStorage.Shared.HouseStages)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)

local player = Players.LocalPlayer

local CrownBarrier = {}

local WALL_HEIGHT = 80 -- 지붕 위로도 못 올라가게
local RED = Color3.fromRGB(255, 70, 70)

local walls: { [number]: { stage: number, model: Model } } = {}

local function build(index: number, stageNumber: number): Model
	local stage = HouseStages.get(stageNumber)
	local base = HouseStages.houseCFrame(MapLayout.plotCFrame(MapLayout.PLOTS[index]), stageNumber)
	local model = Instance.new("Model")
	model.Name = "CrownBarrier"
	local function box(height: number, transparency: number, solid: boolean): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = solid
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(stage.width + 1.6, height, stage.depth + 1.6)
		p.CFrame = base * CFrame.new(0, height / 2, 0)
		p.Color = RED
		p.Transparency = transparency
		p.Parent = model
		return p
	end
	box(WALL_HEIGHT, 1, true)
	local visible = box(HouseStages.totalHeight(stage) + 0.5, 0.8, false)

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(110, 50)
	gui.MaxDistance = 90
	gui.AlwaysOnTop = true
	gui.StudsOffsetWorldSpace = base.LookVector * (stage.depth / 2 + 1)
	gui.Parent = visible
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Text = "🚫👑"
	label.Parent = gui

	model.Parent = Workspace
	return model
end

local function refresh(plots: Instance)
	local wearing = Workspace:GetAttribute("CrownHolderId") == player.UserId
	for index in ipairs(MapLayout.PLOTS) do
		local plot = plots:FindFirstChild("Plot_" .. index)
		local stage = if wearing and plot and plot:GetAttribute("OwnerUserId") then plot:GetAttribute("HouseStage") else nil
		local wall = walls[index]
		if wall and wall.stage ~= stage then
			wall.model:Destroy()
			walls[index] = nil
			wall = nil
		end
		if stage and not wall then
			walls[index] = { stage = stage, model = build(index, stage) }
		end
	end
end

function CrownBarrier.start()
	local plots = Workspace:WaitForChild("Plots")
	Workspace:GetAttributeChangedSignal("CrownHolderId"):Connect(function()
		refresh(plots)
	end)
	-- 쓰고 있는 동안 누가 들어오거나 집을 키우는 것도 반영
	while true do
		refresh(plots)
		task.wait(1)
	end
end

return CrownBarrier
