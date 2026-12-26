--[[
	HideController: 숨어 있을 때 F키(모바일은 화면 버튼)로 나오기.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Touch = require(script.Parent.Touch)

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

	-- 휴대폰: 점프 버튼 위의 큰 버튼
	local button = Touch.button("나오기", Color3.fromRGB(46, 125, 50), function()
		exitRemote:FireServer()
	end)

	local function refresh()
		button.Visible = Touch.enabled() and player:GetAttribute("Hidden") == true
		if player:GetAttribute("Hidden") then
			ContextActionService:BindAction(ACTION, onAction, false, Enum.KeyCode.F, Enum.KeyCode.ButtonX)
		else
			ContextActionService:UnbindAction(ACTION)
		end
	end

	player:GetAttributeChangedSignal("Hidden"):Connect(refresh)
	refresh()
end

return HideController
