--[[
	PromptFilter: 가구 프롬프트를 "나한테 해당되는 것만" 보이게 함 (내 화면에서만).

	프롬프트 Role (서버가 Attribute로 붙임):
	- pickup : 길바닥 가구 → 누구나 / 집에 놓인 가구 → 그 집 주인만
	- steal  : 남의 집에 놓인 가구, 내가 빈손일 때 (누가 숨어 있어도 됨) (꾹 누르는 시간 = 무게)
	- hide   : 남의 집에 놓인 숨을 수 있는 가구, 자리가 남았을 때 (Config.MAX_HIDERS 명까지), 내가 빈손이고 안 숨어 있을 때
	- search : 내 집에 놓인 숨을 수 있는 가구 → 집주인만
	- upgrade: 집 앞 표지판의 집 확장 → 집주인만, 최대 단계가 아닐 때
	- gift   : 집 앞 🎁 무료 뽑기 기계 → 집주인만
	- tint   : 내 집에 놓인 내 가구의 🎨 색 바꾸기 → 빈손일 때

	안내 버튼이 겹치지 않게, 가구는 **나와 가장 가까운 것 하나**의 버튼만 보임.
	(E 가 가운데, F 와 R 은 서로 반대쪽 — 위치는 서버가 UIOffset 으로 정함)

	보이기만 정하는 것이고, 실제로 되는지는 서버가 다시 검사함.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local player = Players.LocalPlayer

local PromptFilter = {}

local prompts: { [ProximityPrompt]: boolean } = {}

local FOCUS_DISTANCE = 8.5 -- 이 거리 안의 가구 중 가장 가까운 것만 버튼을 보여줌
local FOCUS_STICKY = 0.7 -- 다른 가구가 이만큼은 더 가까워야 바뀜 (깜빡임 방지)
local focused: Model? = nil
local holding: ProximityPrompt? = nil -- 지금 꾹 누르고 있는 버튼

local function findModel(prompt: ProximityPrompt): Model?
	return prompt:FindFirstAncestorOfClass("Model")
end

local function isFurniture(prompt: ProximityPrompt): boolean
	local role = prompt:GetAttribute("Role")
	return role ~= "upgrade" and role ~= "gift"
end

-- 나한테 해당되는 버튼인지 (거리는 안 봄)
local function isAllowed(prompt: ProximityPrompt): boolean
	local model = findModel(prompt)
	if not model then
		return false
	end
	local role = prompt:GetAttribute("Role")
	local state = model:GetAttribute("State")
	local ownerId = model:GetAttribute("OwnerUserId")
	local isMine = ownerId == player.UserId
	local hidden = player:GetAttribute("Hidden") == true
	local carrying = player:GetAttribute("CarryingItem") ~= nil

	if hidden then
		return false
	end

	if role == "pickup" then
		return state == "dropped" or (state == "placed" and isMine)
	elseif role == "steal" then
		return state == "placed"
			and ownerId ~= nil
			and not isMine
			and not carrying
	elseif role == "hide" then
		return state == "placed"
			and ownerId ~= nil
			and not isMine
			and not carrying
			and (model:GetAttribute("Occupied") or 0) < Config.MAX_HIDERS
			and Workspace:GetAttribute("CrownHolderId") ~= player.UserId -- 👑 왕관을 쓰면 못 숨음
	elseif role == "search" then
		return state == "placed" and isMine
	elseif role == "tint" then
		return state == "placed" and isMine and not carrying
	elseif role == "gift" then
		return isMine
	elseif role == "upgrade" then
		return isMine and model:GetAttribute("MaxStage") ~= true
	end
	return true
end

local function shouldShow(prompt: ProximityPrompt): boolean
	if not isAllowed(prompt) then
		return false
	end
	-- 집 확장 표지판과 뽑기 기계는 항상, 가구는 가장 가까운 것만
	return not isFurniture(prompt) or findModel(prompt) == focused
end

local function refresh(prompt: ProximityPrompt)
	prompt.Enabled = shouldShow(prompt)
end

local function refreshAll()
	for prompt in pairs(prompts) do
		refresh(prompt)
	end
end

-- 가장 가까운 가구 하나를 고름
local function updateFocus()
	if holding and holding.Parent and holding.Enabled then
		return -- 꾹 누르는 도중에는 안 바꿈
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local best: Model? = nil
	local bestDistance = math.huge
	if root then
		for prompt in pairs(prompts) do
			local part = prompt.Parent
			if part and part:IsA("BasePart") and isFurniture(prompt) then
				local distance = (part.Position - root.Position).Magnitude
				if distance <= FOCUS_DISTANCE then
					local model = findModel(prompt)
					if model == focused then
						distance -= FOCUS_STICKY
					end
					if distance < bestDistance and isAllowed(prompt) then
						best = model
						bestDistance = distance
					end
				end
			end
		end
	end
	if best ~= focused then
		focused = best
		refreshAll()
	end
end

local function track(prompt: ProximityPrompt)
	if prompts[prompt] or prompt:GetAttribute("Role") == nil then
		return
	end
	prompts[prompt] = true

	local model = findModel(prompt)
	if model then
		model.AttributeChanged:Connect(function()
			refresh(prompt)
		end)
	end
	-- 서버가 프롬프트 속성을 바꾸면 다시 적용
	prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
		local want = shouldShow(prompt)
		if prompt.Enabled ~= want then
			prompt.Enabled = want
		end
	end)
	prompt.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			prompts[prompt] = nil
		end
	end)
	refresh(prompt)
end

local function watchFolder(folder: Instance)
	folder.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("ProximityPrompt") then
			-- Attribute가 같이 복제될 시간을 잠깐 줌
			task.defer(track, descendant)
		end
	end)
	for _, descendant in ipairs(folder:GetDescendants()) do
		if descendant:IsA("ProximityPrompt") then
			track(descendant)
		end
	end
end

function PromptFilter.start()
	Workspace:GetAttributeChangedSignal("CrownHolderId"):Connect(refreshAll)
	watchFolder(Workspace:WaitForChild("Plots")) -- 집 확장 표지판
	watchFolder(Workspace:WaitForChild("Furniture"))

	for _, name in ipairs({ "Hidden", "CarryingItem" }) do
		player:GetAttributeChangedSignal(name):Connect(refreshAll)
	end

	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
		holding = prompt
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function()
		holding = nil
	end)
	while true do
		updateFocus()
		task.wait(0.1)
	end
end

return PromptFilter
