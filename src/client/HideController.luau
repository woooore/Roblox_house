--[[
	HideController: 숨어 있을 때 F키(모바일은 화면 버튼)로 나오기.
	숨은 가구를 누가 들고 가면 화면(카메라)이 가구를 따라감.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Touch = require(script.Parent.Touch)

local player = Players.LocalPlayer

local HideController = {}

local ACTION = "ExitHide"

-- 내가 숨은 가구 (안 숨어 있으면 nil)
local function findHidingModel(): Model?
	local uid = player:GetAttribute("HidingUid")
	local folder = uid and Workspace:FindFirstChild("Furniture")
	if folder then
		for _, model in ipairs(folder:GetChildren()) do
			if model:GetAttribute("Uid") == uid then
				return model :: Model
			end
		end
	end
	return nil
end

-- 숨어 있는 동안: 가구가 들려 가면 가구를, 아니면 내 캐릭터를 비춤
local following = false
local function followCamera()
	if following then
		return
	end
	following = true
	local model: Model? = nil
	while player:GetAttribute("Hidden") do
		if not model or model:GetAttribute("Uid") ~= player:GetAttribute("HidingUid") then
			model = findHidingModel()
		end
		local camera = Workspace.CurrentCamera
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local carried = model and model:GetAttribute("State") == "carried" and model.PrimaryPart
		local subject = carried or humanoid
		if camera and subject and camera.CameraSubject ~= subject then
			camera.CameraSubject = subject
		end
		task.wait(0.1)
	end
	following = false
	local camera = Workspace.CurrentCamera
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if camera and humanoid then
		camera.CameraSubject = humanoid
	end
end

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
			task.spawn(followCamera)
			ContextActionService:BindAction(ACTION, onAction, false, Enum.KeyCode.F, Enum.KeyCode.ButtonX)
		else
			ContextActionService:UnbindAction(ACTION)
		end
	end

	player:GetAttributeChangedSignal("Hidden"):Connect(refresh)
	refresh()
end

return HideController
