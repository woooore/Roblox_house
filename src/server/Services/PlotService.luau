--[[
	PlotService: 마을 배치도(MapLayout)대로 집터 12개를 만들고 플레이어에게 배정.

	- 접속하면 빈 플롯 하나 배정, 나가면 플롯 비움(집이 사라짐).
	- 플롯의 앞쪽(-Z 방향, 대문)은 도로를 바라봄.
	- 집 건물/개집/경비견은 HouseService가 집 단계에 맞춰 지음.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local HouseStages = require(ReplicatedStorage.Shared.HouseStages)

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
	-- 앞쪽(-Z, LookVector)이 도로를 바라보도록
	local cframe = MapLayout.plotCFrame(MapLayout.PLOTS[index])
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
		label.Text = if plot.owner then string.format("%s의 집", plot.owner.DisplayName) else "빈 집터"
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
	for i = 1, #MapLayout.PLOTS do
		table.insert(plots, buildPlot(i))
	end
end

-- index 를 주면 그 집터만 (NeighborService)
function PlotService.assign(player: Player, index: number?): Plot?
	for _, plot in ipairs(plots) do
		if plot.owner == nil and (index == nil or plot.index == index) then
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

function PlotService.getAll(): { Plot }
	return plots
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

-- 스폰 위치: 집 현관문 바로 앞 (집은 집터 맨 뒤에 있음). 집 쪽을 바라봄
function PlotService.getSpawnCFrame(plot: Plot): CFrame
	local stageNumber = plot.model:GetAttribute("HouseStage") or 0
	local stage = HouseStages.get(stageNumber)
	local frontZ = HouseStages.houseOffsetZ(stageNumber) - stage.depth / 2
	return plot.cframe * CFrame.new(0, 4, frontZ - 6) * CFrame.Angles(0, math.pi, 0)
end

-- 집 대문 바로 바깥 (쫓겨날 때 이동하는 곳)
function PlotService.getOutsideCFrame(plot: Plot): CFrame
	return plot.cframe * CFrame.new(0, 4, -Config.PLOT_SIZE / 2 - 8)
end

return PlotService
