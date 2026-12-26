--[[
	Minimap: 오른쪽 위 마을 지도.
	- 도로, 마트(🍣), 집터(내 집 = 초록 🏠, 남의 집 = 주황, 빈 집터 = 회색), 내 위치(▲ 바라보는 방향)
	- 다른 플레이어 위치는 일부러 안 보여줌 (몰래 숨어드는 게임이라서. 경비 CCTV의 가치 유지)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Seasons = require(ReplicatedStorage.Shared.Seasons)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)

local player = Players.LocalPlayer

local Minimap = {}

local MAP_WIDTH = 260
local bounds = MapLayout.BOUNDS
local worldW = bounds.maxX - bounds.minX
local worldH = bounds.maxZ - bounds.minZ
local MAP_HEIGHT = math.floor(MAP_WIDTH * worldH / worldW)

local COLOR_MINE = Color3.fromRGB(80, 200, 90)
local COLOR_OTHER = Color3.fromRGB(240, 150, 60)
local COLOR_EMPTY = Color3.fromRGB(150, 150, 150)

local function toScale(x: number, z: number): UDim2
	return UDim2.fromScale((x - bounds.minX) / worldW, (z - bounds.minZ) / worldH)
end

local function sizeScale(sizeX: number, sizeZ: number): UDim2
	return UDim2.fromScale(sizeX / worldW, sizeZ / worldH)
end

local function box(parent: Instance, x: number, z: number, sizeX: number, sizeZ: number, color: Color3, zIndex: number): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = toScale(x, z)
	frame.Size = sizeScale(sizeX, sizeZ)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.ZIndex = zIndex
	frame.Parent = parent
	return frame
end

local function icon(parent: Instance, text: string, textSize: number, zIndex: number): TextLabel
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = textSize
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.4
	label.Text = text
	label.ZIndex = zIndex
	label.Parent = parent
	return label
end

function Minimap.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Minimap"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")

	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.AnchorPoint = Vector2.new(1, 0)
	holder.Position = UDim2.new(1, -12, 0, 12)
	holder.Size = UDim2.fromOffset(MAP_WIDTH + 8, MAP_HEIGHT + 30)
	holder.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	holder.BackgroundTransparency = 0.25
	holder.Parent = gui
	local holderCorner = Instance.new("UICorner")
	holderCorner.CornerRadius = UDim.new(0, 10)
	holderCorner.Parent = holder

	local title = icon(holder, "🗺 마을 지도", 14, 1)
	title.Size = UDim2.new(1, 0, 0, 22)

	local map = Instance.new("Frame")
	map.Name = "Map"
	map.Position = UDim2.fromOffset(4, 24)
	map.Size = UDim2.fromOffset(MAP_WIDTH, MAP_HEIGHT)
	map.BackgroundColor3 = Color3.fromRGB(110, 165, 90)
	map.ClipsDescendants = true
	map.Parent = holder
	local mapCorner = Instance.new("UICorner")
	mapCorner.CornerRadius = UDim.new(0, 6)
	mapCorner.Parent = map

	-- 도로
	for _, road in ipairs(MapLayout.ROADS) do
		box(map, road.x, road.z, road.sizeX, road.sizeZ, Color3.fromRGB(70, 70, 75), 2)
	end

	-- 마트
	for _, mart in ipairs(MapLayout.MARTS) do
		local frame = box(map, mart.x, mart.z, mart.sizeX, mart.sizeZ, Color3.fromRGB(220, 80, 70), 3)
		icon(frame, "🍣 마트", 13, 4)
	end

	-- 가구 판매소
	local shop = MapLayout.SELL_SHOP
	icon(box(map, shop.x, shop.z, shop.sizeX, shop.sizeZ, Color3.fromRGB(60, 170, 90), 3), "💵", 12, 4)

	-- 탈것 가게
	for _, area in ipairs(MapLayout.MOUNT_SHOP) do
		icon(box(map, area.x, area.z, area.sizeX, area.sizeZ, Color3.fromRGB(230, 150, 40), 3), "🦁", 12, 4)
	end

	-- 계절 광장 + 땅 색
	local plaza = MapLayout.PLAZA
	local plazaIcon = icon(box(map, plaza.x, plaza.z, plaza.sizeX, plaza.sizeZ, Color3.fromRGB(120, 150, 190), 3), "", 16, 4)
	local function refreshSeason()
		local season = Seasons.current()
		plazaIcon.Text = season.icon
		map.BackgroundColor3 = season.ground:Lerp(Color3.new(0, 0, 0), 0.12)
	end
	refreshSeason()
	Workspace:GetAttributeChangedSignal("Season"):Connect(refreshSeason)

	-- 집터
	local plotFrames: { [number]: Frame } = {}
	local plotIcons: { [number]: TextLabel } = {}
	for index, spot in ipairs(MapLayout.PLOTS) do
		local frame = box(map, spot.x, spot.z, Config.PLOT_SIZE, Config.PLOT_SIZE, COLOR_EMPTY, 3)
		frame.BackgroundTransparency = 0.15
		plotFrames[index] = frame
		plotIcons[index] = icon(frame, "", 14, 4)
	end

	local function refreshPlot(index: number, model: Instance)
		local ownerId = model:GetAttribute("OwnerUserId")
		local frame = plotFrames[index]
		if ownerId == player.UserId then
			frame.BackgroundColor3 = COLOR_MINE
			plotIcons[index].Text = "🏠"
		elseif ownerId then
			frame.BackgroundColor3 = COLOR_OTHER
			plotIcons[index].Text = ""
		else
			frame.BackgroundColor3 = COLOR_EMPTY
			plotIcons[index].Text = ""
		end
	end

	task.spawn(function()
		local plotsFolder = Workspace:WaitForChild("Plots")
		for index in ipairs(MapLayout.PLOTS) do
			task.spawn(function()
				local model = plotsFolder:WaitForChild("Plot_" .. index)
				model:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
					refreshPlot(index, model)
				end)
				refreshPlot(index, model)
			end)
		end
	end)

	-- 내 위치 화살표
	local me = Instance.new("TextLabel")
	me.Name = "Me"
	me.AnchorPoint = Vector2.new(0.5, 0.5)
	me.Size = UDim2.fromOffset(16, 16)
	me.BackgroundTransparency = 1
	me.Font = Enum.Font.GothamBlack
	me.TextSize = 16
	me.TextColor3 = Color3.new(1, 1, 1)
	me.TextStrokeTransparency = 0
	me.Text = "▲"
	me.ZIndex = 10
	me.Parent = map

	RunService.RenderStepped:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if not root then
			me.Visible = false
			return
		end
		me.Visible = true
		local pos = root.Position
		me.Position = toScale(pos.X, pos.Z)
		local look = root.CFrame.LookVector
		-- 위쪽(-Z)을 볼 때 0도, 시계 방향으로 증가
		me.Rotation = math.deg(math.atan2(look.X, -look.Z))
	end)
end

return Minimap
