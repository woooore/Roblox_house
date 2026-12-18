--[[
	CarryController: 가구를 들고 있을 때 G키(모바일은 화면 버튼)로 내려놓기.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

local CarryController = {}

local ACTION = "DropFurniture"

function CarryController.start()
	local dropRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("DropItem") :: RemoteEvent

	local function onAction(_name: string, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			dropRemote:FireServer()
		end
		return Enum.ContextActionResult.Sink
	end

	local function refresh()
		if player:GetAttribute("CarryingItem") then
			ContextActionService:BindAction(ACTION, onAction, true, Enum.KeyCode.G, Enum.KeyCode.ButtonY)
			ContextActionService:SetTitle(ACTION, "내려놓기")
			ContextActionService:SetPosition(ACTION, UDim2.new(1, -170, 1, -170))
		else
			ContextActionService:UnbindAction(ACTION)
		end
	end

	player:GetAttributeChangedSignal("CarryingItem"):Connect(refresh)
	refresh()
end

return CarryController
