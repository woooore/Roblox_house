--[[
	OwnerDoorClient: 2·3층 출구의 투명한 벽을, 그 집 주인 화면에서만 통과되게 풀어줌.
	다른 사람에게는 옅은 빨간 막으로 보이고 막혀 있음 (닿으면 서버가 "집주인만 가능해요!" 안내).
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local OwnerDoorClient = {}

local TAG = "OwnerDoor"

local function open(door: Instance)
	if door:IsA("BasePart") and door:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId then
		door.CanCollide = false
		door.Transparency = 1
	end
end

function OwnerDoorClient.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(open)
	for _, door in ipairs(CollectionService:GetTagged(TAG)) do
		open(door)
	end
end

return OwnerDoorClient
