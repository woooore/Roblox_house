--[[
	IncomeLabels: 가까이 있는 가구 위에 "+12/s" (초당 버는 코인) 표시.
	내 화면에서만, 가장 가까운 몇 개만 → 가구가 많아도 느려지지 않음.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Util = require(ReplicatedStorage.Shared.Util)

local player = Players.LocalPlayer

local IncomeLabels = {}

local MAX_LABELS = 10
local MAX_DISTANCE = 26
local COLORS = {
	gold = Color3.fromRGB(255, 205, 60),
	rainbow = Color3.fromRGB(255, 130, 240),
}
local NORMAL = Color3.fromRGB(150, 255, 170)

function IncomeLabels.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "IncomeLabels"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local pool: { { board: BillboardGui, label: TextLabel } } = {}
	for _ = 1, MAX_LABELS do
		local board = Instance.new("BillboardGui")
		board.Size = UDim2.fromOffset(90, 22)
		board.Enabled = false
		board.Parent = gui
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextStrokeTransparency = 0.3
		label.Parent = board
		table.insert(pool, { board = board, label = label })
	end

	local folder = Workspace:WaitForChild("Furniture")
	while true do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local near: { { model: Model, distance: number } } = {}
		if root then
			for _, model in ipairs(folder:GetChildren()) do
				local part = model:IsA("Model") and model.PrimaryPart
				if part and model:GetAttribute("Income") and model:GetAttribute("State") ~= "carried" then
					local distance = (part.Position - root.Position).Magnitude
					if distance <= MAX_DISTANCE then
						table.insert(near, { model = model, distance = distance })
					end
				end
			end
			table.sort(near, function(a, b)
				return a.distance < b.distance
			end)
		end
		for index, entry in ipairs(pool) do
			local item = near[index]
			entry.board.Enabled = item ~= nil
			if item then
				local part = item.model.PrimaryPart :: BasePart
				entry.board.Adornee = part
				entry.board.StudsOffsetWorldSpace = Vector3.new(0, part.Size.Y / 2 + 0.8, 0)
				entry.label.Text = string.format("💰+%s/s", Util.formatNumber(item.model:GetAttribute("Income")))
				entry.label.TextColor3 = COLORS[item.model:GetAttribute("Variant") or ""] or NORMAL
			end
		end
		task.wait(0.3)
	end
end

return IncomeLabels
