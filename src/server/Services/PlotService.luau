--[[
	PlotService: 맵 중앙을 둘러싼 집터(플롯) 12개를 만들고 플레이어에게 배정.

	- 접속하면 빈 플롯 하나 배정, 나가면 플롯 비움(집이 사라짐).
	- 플롯의 앞쪽(-Z 방향)은 맵 중앙(마트 자리)을 바라봄.
	- 지금은 "공터 + 개집" 상태만 있음. 집 확장(HouseStage)은 M5에서.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

export type Plot = {
	index: number,
	cframe: CFrame, -- 바닥 윗면 중앙
	model: Model,
	owner: Player?,
}

local PlotService = {}

local plots: { Plot } = {}

local COLOR_GRASS = Color3.fromRGB(106, 168, 79)
local COLOR_BORDER_EMPTY = Color3.fromRGB(200, 200, 200)
local COLOR_BORDER_OWNED = Color3.fromRGB(255, 214, 102)

local function makePart(props: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in pairs(props) do
		(part :: any)[key] = value
	end
	return part
end

local function buildDogHouse(parent: Instance, base: CFrame)
	local model = Instance.new("Model")
	model.Name = "DogHouse"

	makePart({
		Name = "Body",
		Size = Vector3.new(6, 5, 6),
		CFrame = base * CFrame.new(0, 2.5, 0),
		Color = Color3.fromRGB(150, 100, 60),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "Roof",
		Size = Vector3.new(7.5, 1, 7.5),
		CFrame = base * CFrame.new(0, 5.5, 0),
		Color = Color3.fromRGB(170, 50, 50),
		Parent = model,
	})
	makePart({
		Name = "Door",
		Size = Vector3.new(2.5, 3, 0.2),
		CFrame = base * CFrame.new(0, 1.5, -3),
		Color = Color3.fromRGB(20, 20, 20),
		CanCollide = false,
		Parent = model,
	})

	model.Parent = parent
end

local function buildSign(parent: Instance, base: CFrame)
	local sign = makePart({
		Name = "Sign",
		Size = Vector3.new(12, 4, 0.5),
		CFrame = base,
		Color = Color3.fromRGB(240, 230, 210),
		Material = Enum.Material.Wood,
		Parent = parent,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.CanvasSize = Vector2.new(600, 200)
	gui.Parent = sign

	local label = Instance.new("TextLabel")
	label.Name = "OwnerLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(60, 40, 20)
	label.Text = "빈 집터"
	label.Parent = gui
end

local function buildPlot(index: number): Plot
	local angle = (index - 1) / Config.PLOT_COUNT * math.pi * 2
	local position = Vector3.new(math.cos(angle), 0, math.sin(angle)) * Config.PLOT_RING_RADIUS
	-- 앞쪽(-Z, LookVector)이 맵 중앙을 바라보도록
	local cframe = CFrame.lookAt(position, Vector3.zero)
	local half = Config.PLOT_SIZE / 2

	local model = Instance.new("Model")
	model.Name = "Plot_" .. index
	model:SetAttribute("PlotIndex", index)

	makePart({
		Name = "Floor",
		Size = Vector3.new(Config.PLOT_SIZE, 1, Config.PLOT_SIZE),
		CFrame = cframe * CFrame.new(0, -0.5 + 0.05, 0),
		Color = COLOR_GRASS,
		Material = Enum.Material.Grass,
		Parent = model,
	})

	-- 테두리 (집 영역 표시)
	local borders = Instance.new("Folder")
	borders.Name = "Borders"
	borders.Parent = model
	for _, offset in ipairs({
		{ CFrame.new(0, 0.3, -half), Vector3.new(Config.PLOT_SIZE, 0.6, 1) },
		{ CFrame.new(0, 0.3, half), Vector3.new(Config.PLOT_SIZE, 0.6, 1) },
		{ CFrame.new(-half, 0.3, 0), Vector3.new(1, 0.6, Config.PLOT_SIZE) },
		{ CFrame.new(half, 0.3, 0), Vector3.new(1, 0.6, Config.PLOT_SIZE) },
	}) do
		makePart({
			Name = "Border",
			Size = offset[2],
			CFrame = cframe * offset[1],
			Color = COLOR_BORDER_EMPTY,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = borders,
		})
	end

	buildSign(model, cframe * CFrame.new(0, 4, -half - 2))
	buildDogHouse(model, cframe * CFrame.new(half - 10, 0, half - 10))

	local plotsFolder = Workspace:FindFirstChild("Plots")
	if not plotsFolder then
		plotsFolder = Instance.new("Folder")
		plotsFolder.Name = "Plots"
		plotsFolder.Parent = Workspace
	end
	model.Parent = plotsFolder

	return {
		index = index,
		cframe = cframe,
		model = model,
		owner = nil,
	}
end

local function refreshVisuals(plot: Plot)
	local label = plot.model:FindFirstChild("OwnerLabel", true) :: TextLabel?
	if label then
		label.Text = if plot.owner then plot.owner.DisplayName .. "의 집" else "빈 집터"
	end
	local borders = plot.model:FindFirstChild("Borders")
	if borders then
		for _, border in ipairs(borders:GetChildren()) do
			(border :: Part).Color = if plot.owner then COLOR_BORDER_OWNED else COLOR_BORDER_EMPTY
		end
	end
	plot.model:SetAttribute("OwnerUserId", if plot.owner then plot.owner.UserId else nil)
end

function PlotService.init()
	for i = 1, Config.PLOT_COUNT do
		table.insert(plots, buildPlot(i))
	end
end

function PlotService.assign(player: Player): Plot?
	for _, plot in ipairs(plots) do
		if plot.owner == nil then
			plot.owner = player
			player:SetAttribute("PlotIndex", plot.index)
			refreshVisuals(plot)
			return plot
		end
	end
	warn("[PlotService] 빈 집터가 없어요:", player.Name)
	return nil
end

function PlotService.release(player: Player)
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			plot.owner = nil
			refreshVisuals(plot)
			-- TODO(M2): 이 플롯에 놓인 가구 치우기
		end
	end
end

function PlotService.getPlotOf(player: Player): Plot?
	for _, plot in ipairs(plots) do
		if plot.owner == player then
			return plot
		end
	end
	return nil
end

-- 이 위치가 어느 집터 안인지 (없으면 nil)
function PlotService.getPlotAt(position: Vector3): Plot?
	local half = Config.PLOT_SIZE / 2
	for _, plot in ipairs(plots) do
		local localPos = plot.cframe:PointToObjectSpace(position)
		if
			math.abs(localPos.X) <= half
			and math.abs(localPos.Z) <= half
			and localPos.Y >= -2
			and localPos.Y <= Config.PLOT_ZONE_HEIGHT
		then
			return plot
		end
	end
	return nil
end

-- 집 안 스폰 위치
function PlotService.getSpawnCFrame(plot: Plot): CFrame
	return plot.cframe * CFrame.new(0, 4, 0)
end

-- 집 대문 바로 바깥 (쫓겨날 때 이동하는 곳)
function PlotService.getOutsideCFrame(plot: Plot): CFrame
	return plot.cframe * CFrame.new(0, 4, -Config.PLOT_SIZE / 2 - 8)
end

return PlotService
