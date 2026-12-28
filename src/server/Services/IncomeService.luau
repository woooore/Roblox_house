--[[
	IncomeService: 🏠 내 집에 놓인 가구가 벌어 주는 코인.

	- 1초마다 놓인 가구의 수익(FurnitureCatalog.incomeOf)을 더해서 바로 지급. 게임에 들어와 있는 동안만
	- 상한 = 같은 레벨 침입 수익의 Config.HOME_INCOME_SHARE (25%)
	  → 가구를 아무리 모아도 남의 집에 숨어드는 게 항상 더 이득
	- 훔쳐 가면 그 순간부터 수익도 도둑 것 (내 집에 놓아야 시작)

	클라이언트에 보여주는 Attribute: HomeIncome (초당 코인), HomeIncomeFull (상한에 걸렸는지)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local DataService = require(script.Parent.DataService)
local FurnitureService = require(script.Parent.FurnitureService)
local PlotService = require(script.Parent.PlotService)

local IncomeService = {}

function IncomeService.init()
	task.spawn(function()
		while true do
			task.wait(1)
			local byPlot = FurnitureService.incomeByPlot()
			for _, player in ipairs(Players:GetPlayers()) do
				local plot = PlotService.getPlotOf(player)
				if plot and DataService.get(player) then
					local total = byPlot[plot] or 0
					local cap = Config.homeIncomeCap(player:GetAttribute("Level") or 1)
					local income = math.floor(math.min(total, cap) * Monetization.friendMultiplier(player))
					player:SetAttribute("HomeIncome", income)
					player:SetAttribute("HomeIncomeFull", total > cap)
					if income > 0 then
						DataService.addMoney(player, income)
					end
				end
			end
		end
	end)
end

return IncomeService
