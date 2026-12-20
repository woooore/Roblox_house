--[[
	ConveyorClient: 회전 가구 마트 벨트 위 가구들을 내 화면에서 그리고 움직임.

	- 위치는 서버 시간으로 계산 (Conveyor.slotCFrame) → 모두가 같은 위치를 봄
	- 지나가는 가구에 E키 꾹 → 서버에 "이 칸 살래요" 요청 (서버가 거리·돈 다시 확인)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local FurnitureCatalog = require(ReplicatedStorage.Shared.FurnitureCatalog)
local FurnitureBuilder = require(ReplicatedStorage.Shared.FurnitureBuilder)
local Conveyor = require(ReplicatedStorage.Shared.Conveyor)

local player = Players.LocalPlayer

local ConveyorClient = {}

local function priceTag(root: BasePart, def: FurnitureCatalog.ItemDef)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(150, 44)
	gui.StudsOffset = Vector3.new(0, def.size.Y / 2 + 1.8, 0)
	gui.MaxDistance = 60
	gui.Parent = root

	local name = Instance.new("TextLabel")
	name.Size = UDim2.fromScale(1, 0.5)
	name.BackgroundTransparency = 1
	name.Font = Enum.Font.GothamBold
	name.TextScaled = true
	name.TextStrokeTransparency = 0.3
	name.TextColor3 = Color3.new(1, 1, 1)
	name.Text = def.name
	name.Parent = gui

	local price = name:Clone()
	price.Position = UDim2.fromScale(0, 0.5)
	price.TextColor3 = Color3.fromRGB(255, 214, 102)
	price.Text = string.format("%s %s", Util.formatNumber(def.price), Config.CURRENCY_NAME)
	price.Parent = gui
end

function ConveyorClient.start()
	local buyRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BuyConveyor") :: RemoteEvent

	local folder = Instance.new("Folder")
	folder.Name = "ConveyorItems" -- 내 화면에만 있음
	folder.Parent = Workspace

	local models: { Model } = {}
	for slotIndex, itemId in ipairs(Conveyor.SLOTS) do
		local def = FurnitureCatalog.get(itemId)
		if def then
			local model = FurnitureBuilder.build(def)
			model.Name = "Belt_" .. slotIndex
			for _, part in ipairs(model:GetDescendants()) do
				if part:IsA("BasePart") then
					part.Anchored = true
					part.CanCollide = false -- 지나가면서 사람을 밀지 않게
				end
			end
			local root = model.PrimaryPart :: BasePart
			priceTag(root, def)

			local prompt = Instance.new("ProximityPrompt")
			prompt.ActionText = "구매"
			prompt.ObjectText = string.format("%s · %s %s · 무게 %d", def.name, Util.formatNumber(def.price), Config.CURRENCY_NAME, def.weight)
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.HoldDuration = 0.3
			prompt.MaxActivationDistance = 10
			prompt.RequiresLineOfSight = false
			prompt.Parent = root
			prompt.Triggered:Connect(function()
				buyRemote:FireServer(slotIndex)
			end)

			model:PivotTo(Conveyor.slotCFrame(slotIndex, Workspace:GetServerTimeNow()))
			model.Parent = folder
			models[slotIndex] = model
		end
	end

	RunService.RenderStepped:Connect(function()
		local now = Workspace:GetServerTimeNow()
		for slotIndex, model in pairs(models) do
			model:PivotTo(Conveyor.slotCFrame(slotIndex, now))
		end
	end)
end

return ConveyorClient
