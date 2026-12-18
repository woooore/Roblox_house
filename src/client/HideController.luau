--[[
	HideController: 숨어 있을 때 F키(모바일은 화면 버튼)로 나오기.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer

local HideController = {}

local ACTION = "ExitHide"

function HideController.start()
	local exitRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ExitHide") :: RemoteEvent

	local function onAction(_name: string, state: Enum.UserInputState)
		if state == Enum.UserInputState.Begin then
			exitRemote:FireServer()
		end
		return Enum.ContextActionResult.Sink
	end

	local function refresh()
		if player:GetAttribute("Hidden") then
			ContextActionService:BindAction(ACTION, onAction, true, Enum.KeyCode.F, Enum.KeyCode.ButtonX)
			ContextActionService:SetTitle(ACTION, "나오기")
			ContextActionService:SetPosition(ACTION, UDim2.new(1, -170, 1, -170))
		else
			ContextActionService:UnbindAction(ACTION)
		end
	end

	player:GetAttributeChangedSignal("Hidden"):Connect(refresh)
	refresh()
end

return HideController
