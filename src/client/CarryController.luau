--[[
	CarryController: 가구를 들고 있을 때 G키(모바일은 화면 버튼)로 내려놓기.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Touch = require(script.Parent.Touch)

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

	-- 휴대폰: 점프 버튼 위의 큰 버튼
	local button = Touch.button("내려놓기", Color3.fromRGB(230, 120, 40), function()
		dropRemote:FireServer()
	end)

	local function refresh()
		button.Visible = Touch.enabled() and player:GetAttribute("CarryingItem") ~= nil
		if player:GetAttribute("CarryingItem") then
			ContextActionService:BindAction(ACTION, onAction, false, Enum.KeyCode.G, Enum.KeyCode.ButtonY)
		else
			ContextActionService:UnbindAction(ACTION)
		end
	end

	player:GetAttributeChangedSignal("CarryingItem"):Connect(refresh)
	refresh()
end

return CarryController
