--[[
	OwnerDoorClient: 2·3층 출구의 투명한 벽을 내 화면에서 막거나 풀어줌.

	- 그 집 주인: 항상 통과
	- 다른 사람: 사다리로 올라와서 밖 → 안으로 들어가는 건 되고, 안 → 밖으로 나가는 건 막힘
	  (막혔을 때만 옅은 빨간 막으로 보임. 닿으면 서버가 "나가는 건 집주인만 가능해요!" 안내)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local OwnerDoorClient = {}

local TAG = "OwnerDoor"
local INSIDE = 1.6 -- 몸이 문을 완전히 지나 안으로 들어온 거리 → 이때부터 막힘
local OUTSIDE = -1 -- 밖에 있다고 보는 거리 → 이때부터 열림

local player = Players.LocalPlayer
local closed: { [BasePart]: boolean } = {}

local function setClosed(door: BasePart, value: boolean)
	if closed[door] == value then
		return
	end
	closed[door] = value
	door.CanCollide = value
	door.Transparency = if value then 0.8 else 1
end

function OwnerDoorClient.start()
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(door)
		closed[door :: BasePart] = nil
	end)

	-- 물리 계산 직전에 정해야 문에 끼지 않음
	RunService.Stepped:Connect(function()
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		for _, instance in ipairs(CollectionService:GetTagged(TAG)) do
			local door = instance :: BasePart
			if door:GetAttribute("OwnerUserId") == player.UserId then
				setClosed(door, false)
			elseif root and root:IsA("BasePart") then
				-- 문 기준 Z: 음수 = 집 밖, 양수 = 집 안
				local z = door.CFrame:PointToObjectSpace(root.Position).Z
				local now = closed[door]
				if now == nil then
					setClosed(door, z > 0)
				elseif now and z < OUTSIDE then
					setClosed(door, false)
				elseif not now and z > INSIDE then
					setClosed(door, true)
				end
			end
		end
	end)
end

return OwnerDoorClient
