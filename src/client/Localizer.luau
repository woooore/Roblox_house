--[[
	Localizer: 화면에 보이는 글자를 플레이어 언어로 바꿈 (한국어면 번역 안 함).
	휴대폰에서는 [G] 같은 키 이름도 지움 (Touch).

	- 내 화면 UI 와 월드의 간판·가격표·E키 버튼에 한글이 뜨면 번역해서 다시 넣음
	- 내 화면에서만 바뀜 → 같은 서버에서도 사람마다 자기 언어로 보임
	- 외국어는 글자가 길어서, 칸을 넘치면 자동으로 작아지게 함
	- 번역표와 언어 추가 방법은 src/shared/Languages
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Touch = require(script.Parent.Touch)
local Config = require(ReplicatedStorage.Shared.Config)
local Languages = require(ReplicatedStorage.Shared.Languages)

local Localizer = {}

-- 원래 글자 크기를 넘지 않으면서 칸에 맞게 줄어들게
local function shrinkToFit(label: any)
	if label.TextScaled or label.AutomaticSize ~= Enum.AutomaticSize.None then
		return
	end
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = label.TextSize
	limit.Parent = label
	label.TextScaled = true
end

function Localizer.start()
	local player = Players.LocalPlayer
	local language = Languages.fromLocale(player.LocaleId)
	if RunService:IsStudio() and Config.TEST_LANGUAGE ~= "" then
		language = Languages.fromLocale(Config.TEST_LANGUAGE)
	end
	local touch = Touch.enabled() -- 휴대폰에서는 [G] 같은 키 이름을 지움
	if language == "ko" and not touch then
		return
	end
	local translate = if language == "ko" then nil else Languages.translator(language)

	local function watch(instance: Instance, property: string, isLabel: boolean)
		local target = instance :: any
		local function apply()
			local current = target[property]
			local translated = if translate and Languages.hasHangul(current) then translate(current) else current
			if touch then
				translated = Touch.stripKeys(translated)
			end
			if translated ~= current then
				if isLabel and translate then
					shrinkToFit(target)
				end
				target[property] = translated
			end
		end
		instance:GetPropertyChangedSignal(property):Connect(apply)
		apply()
	end

	local function check(instance: Instance)
		if instance:IsA("TextLabel") or instance:IsA("TextButton") then
			watch(instance, "Text", true)
		elseif instance:IsA("ProximityPrompt") then
			watch(instance, "ActionText", false)
			watch(instance, "ObjectText", false)
		end
	end

	for _, root in ipairs({ player:WaitForChild("PlayerGui"), Workspace }) do
		root.DescendantAdded:Connect(check)
		for _, descendant in ipairs(root:GetDescendants()) do
			check(descendant)
		end
	end
end

return Localizer
