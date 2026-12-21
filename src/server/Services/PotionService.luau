--[[
	PotionService: 유료 물약 효과 (1분).

	- 👻 투명 물약: 다른 사람 눈에 안 보임 (이름표도 숨김)
	  · 경비견이 못 알아채고, CCTV·현관 알림벨에도 안 걸림
	  · 단, 집주인 몸에 닿으면 여전히 잡힘!
	- ⚡ 스피드 물약: 이동속도 1.5배 (FurnitureService 가 SpeedPotion Attribute 를 보고 반영)

	Attribute (클라이언트 HUD 표시용):
	- InvisibleUntil / SpeedUntil : 끝나는 시각 (os.time)
	- Invisible / SpeedPotion     : 지금 효과 중인지
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

local PotionService = {}

local notify: (player: Player, message: string, kind: string?) -> () = function() end

-- 캐릭터를 투명하게 / 원래대로
local function setCharacterInvisible(player: Player, invisible: boolean)
	local character = player.Character
	if not character then
		return
	end
	-- 가구에 숨어 있는 동안은 HideService 가 투명 처리를 맡음 (나오면 다시 적용)
	if player:GetAttribute("Hidden") then
		return
	end
	for _, descendant in ipairs(character:GetDescendants()) do
		if descendant:IsA("BasePart") and descendant.Name ~= "HumanoidRootPart" then
			if invisible then
				if descendant:GetAttribute("OriginalTransparency") == nil then
					descendant:SetAttribute("OriginalTransparency", descendant.Transparency)
				end
				descendant.Transparency = 1
			else
				local original = descendant:GetAttribute("OriginalTransparency")
				if original ~= nil then
					descendant.Transparency = original
					descendant:SetAttribute("OriginalTransparency", nil)
				end
			end
		elseif descendant:IsA("Decal") then
			if invisible then
				if descendant:GetAttribute("OriginalTransparency") == nil then
					descendant:SetAttribute("OriginalTransparency", descendant.Transparency)
				end
				descendant.Transparency = 1
			else
				local original = descendant:GetAttribute("OriginalTransparency")
				if original ~= nil then
					descendant.Transparency = original
					descendant:SetAttribute("OriginalTransparency", nil)
				end
			end
		end
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = if invisible then Enum.HumanoidDisplayDistanceType.None else Enum.HumanoidDisplayDistanceType.Viewer
	end
end

-- kind: "invisible" | "speed"
function PotionService.give(player: Player, kind: string, seconds: number?)
	local duration = seconds or Config.POTION_SECONDS
	local now = os.time()
	if kind == "invisible" then
		local untilTime = math.max(now, player:GetAttribute("InvisibleUntil") or 0) + duration
		player:SetAttribute("InvisibleUntil", untilTime)
		player:SetAttribute("Invisible", true)
		setCharacterInvisible(player, true)
		notify(player, string.format("👻 투명 물약! %d초 동안 아무도 못 봐요 (집주인 몸에 닿으면 잡혀요!)", untilTime - now), "level")
	elseif kind == "speed" then
		local untilTime = math.max(now, player:GetAttribute("SpeedUntil") or 0) + duration
		player:SetAttribute("SpeedUntil", untilTime)
		player:SetAttribute("SpeedPotion", true)
		notify(player, string.format("⚡ 스피드 물약! %d초 동안 1.5배 빨라요", untilTime - now), "level")
	end
end

function PotionService.isInvisible(player: Player): boolean
	return player:GetAttribute("Invisible") == true
end

function PotionService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn

	-- 투명 중에 다시 태어나거나 액세서리가 붙으면 다시 투명하게
	local function watch(player: Player)
		player:GetAttributeChangedSignal("Hidden"):Connect(function()
			if not player:GetAttribute("Hidden") and player:GetAttribute("Invisible") then
				task.defer(setCharacterInvisible, player, true)
			end
		end)
		player.CharacterAdded:Connect(function(character)
			if player:GetAttribute("Invisible") then
				task.wait(1)
				setCharacterInvisible(player, true)
			end
			character.DescendantAdded:Connect(function()
				if player:GetAttribute("Invisible") then
					task.defer(setCharacterInvisible, player, true)
				end
			end)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in ipairs(Players:GetPlayers()) do
		watch(player)
	end

	-- 시간이 끝나면 효과 해제
	local timer = 0
	RunService.Heartbeat:Connect(function(dt)
		timer += dt
		if timer < 0.5 then
			return
		end
		timer = 0
		local now = os.time()
		for _, player in ipairs(Players:GetPlayers()) do
			if player:GetAttribute("Invisible") and not player:GetAttribute("Hidden") and now >= (player:GetAttribute("InvisibleUntil") or 0) then
				player:SetAttribute("Invisible", nil)
				setCharacterInvisible(player, false)
				notify(player, "👻 투명 효과가 끝났어요", "info")
			end
			if player:GetAttribute("SpeedPotion") and now >= (player:GetAttribute("SpeedUntil") or 0) then
				player:SetAttribute("SpeedPotion", nil)
				notify(player, "⚡ 스피드 효과가 끝났어요", "info")
			end
		end
	end)
end

return PotionService
