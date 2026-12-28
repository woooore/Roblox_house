--[[
	FriendService: 👥 같은 서버에 로블록스 친구가 있으면 코인 보너스.
	- 친구 1명당 +Config.FRIEND_PERCENT %, 최대 Config.FRIEND_MAX 명
	- Attribute FriendPercent → Monetization.friendMultiplier 가 침입 수익·집 수익에 곱함
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local FriendService = {}

local friends: { [Player]: { [Player]: boolean } } = {}
local notify: (player: Player, message: string, kind: string?) -> () = function() end

local function refresh(player: Player)
	local count = 0
	for _ in pairs(friends[player] or {}) do
		count += 1
	end
	local percent = math.min(count, Config.FRIEND_MAX) * Config.FRIEND_PERCENT
	local before = player:GetAttribute("FriendPercent") or 0
	if percent == before then
		return
	end
	player:SetAttribute("FriendPercent", percent)
	if percent > before then
		notify(player, string.format("👥 친구와 함께라서 코인 +%d%%!", percent), "success")
	end
end

local function onJoin(player: Player)
	friends[player] = friends[player] or {}
	for _, other in ipairs(Players:GetPlayers()) do
		if other ~= player then
			local ok, isFriend = pcall(function()
				return player:IsFriendsWith(other.UserId)
			end)
			-- 확인하는 사이에 나갔을 수 있음
			if ok and isFriend and player.Parent and other.Parent then
				friends[other] = friends[other] or {}
				friends[player][other] = true
				friends[other][player] = true
				refresh(player)
				refresh(other)
			end
		end
	end
end

function FriendService.init(notifyFn: (player: Player, message: string, kind: string?) -> ())
	notify = notifyFn
	Players.PlayerAdded:Connect(onJoin)
	Players.PlayerRemoving:Connect(function(player)
		friends[player] = nil
		for other, list in pairs(friends) do
			if list[player] then
				list[player] = nil
				refresh(other)
			end
		end
	end)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onJoin, player)
	end
end

return FriendService
