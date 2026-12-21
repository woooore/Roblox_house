--[[
	PromptFilter: 가구 프롬프트를 "나한테 해당되는 것만" 보이게 함 (내 화면에서만).

	프롬프트 Role (서버가 Attribute로 붙임):
	- pickup : 길바닥 가구 → 누구나 / 집에 놓인 가구 → 그 집 주인만
	- steal  : 남의 집에 놓인 가구, 아무도 안 숨어 있을 때, 내가 빈손일 때 (꾹 누르는 시간 = 무게)
	- hide   : 남의 집에 놓인 숨을 수 있는 가구, 비어 있을 때, 내가 빈손이고 안 숨어 있을 때
	- search : 내 집에 놓인 숨을 수 있는 가구 → 집주인만
	- upgrade: 집 앞 표지판의 집 확장 → 집주인만, 최대 단계가 아닐 때
	- tint   : 내 집에 놓인 내 가구의 🎨 색 바꾸기 → 빈손일 때

	보이기만 정하는 것이고, 실제로 되는지는 서버가 다시 검사함.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local PromptFilter = {}

local prompts: { [ProximityPrompt]: boolean } = {}

local function findModel(prompt: ProximityPrompt): Model?
	return prompt:FindFirstAncestorOfClass("Model")
end

local function shouldShow(prompt: ProximityPrompt): boolean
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
			and model:GetAttribute("Occupied") ~= true
	elseif role == "hide" then
		return state == "placed"
			and ownerId ~= nil
			and not isMine
			and not carrying
			and model:GetAttribute("Occupied") ~= true
	elseif role == "search" then
		return state == "placed" and isMine
	elseif role == "tint" then
		return state == "placed" and isMine and not carrying
	elseif role == "upgrade" then
		return isMine and model:GetAttribute("MaxStage") ~= true
	end
	return true
end

local function refresh(prompt: ProximityPrompt)
	prompt.Enabled = shouldShow(prompt)
end

local function refreshAll()
	for prompt in pairs(prompts) do
		refresh(prompt)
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
	watchFolder(Workspace:WaitForChild("Plots")) -- 집 확장 표지판
	watchFolder(Workspace:WaitForChild("Furniture"))

	for _, name in ipairs({ "Hidden", "CarryingItem" }) do
		player:GetAttributeChangedSignal(name):Connect(refreshAll)
	end
end

return PromptFilter
