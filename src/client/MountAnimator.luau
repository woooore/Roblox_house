--[[
	MountAnimator: 🦁 탈것이 걷는 동작.

	- 모든 플레이어의 탈것을 각자 화면에서 계산해서 움직임 (서버 부담 없음)
	- Mounts.build 가 붙여 둔 "Motion" Attribute 가 있는 Weld 의 C0 를 돌림
	  · legA / legB : 다리 (대각선끼리 번갈아). 빨리 달릴수록 빨리 움직임, 점프 중엔 앞뒤로 쭉 뻗음
	  · tail        : 꼬리 흔들기
	  · wingL/wingR : 날갯짓 (점프 중엔 크게)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local MountAnimator = {}

type Rig = {
	model: Instance,
	joints: { { weld: Weld, base: CFrame, motion: string } },
	phase: number,
	swing: number, -- 지금 다리 흔드는 크기 (부드럽게 변함)
}

local rigs: { [Player]: Rig } = {}

local function collect(model: Instance): Rig
	local rig: Rig = { model = model, joints = {}, phase = 0, swing = 0 }
	for _, descendant in ipairs(model:GetDescendants()) do
		if descendant:IsA("Weld") then
			local motion = descendant:GetAttribute("Motion")
			local base = descendant:GetAttribute("BaseC0")
			if type(motion) == "string" and typeof(base) == "CFrame" then
				table.insert(rig.joints, { weld = descendant, base = base, motion = motion })
			end
		end
	end
	return rig
end

local function animate(rig: Rig, root: BasePart, dt: number)
	local velocity = root.AssemblyLinearVelocity
	local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local airborne = math.abs(velocity.Y) > 8

	rig.phase += dt * math.clamp(speed * 0.55, 0, 22)
	local target = if speed > 1 then math.clamp(speed / 30, 0.3, 0.7) else 0
	rig.swing += (target - rig.swing) * math.min(1, dt * 10)

	local now = os.clock()
	local stride = if airborne then 0.6 else math.sin(rig.phase) * rig.swing
	local flap = math.sin(now * (if airborne then 16 else 5)) * (if airborne then 0.5 else 0.15)
	local wag = math.sin(now * 4) * 0.25
	for _, joint in ipairs(rig.joints) do
		local turn: CFrame
		if joint.motion == "legA" then
			turn = CFrame.Angles(stride, 0, 0)
		elseif joint.motion == "legB" then
			turn = CFrame.Angles(-stride, 0, 0)
		elseif joint.motion == "tail" then
			turn = CFrame.Angles(0, wag, 0)
		elseif joint.motion == "wingL" then
			turn = CFrame.Angles(0, 0, -flap)
		else
			turn = CFrame.Angles(0, 0, flap)
		end
		joint.weld.C0 = joint.base * turn
	end
end

function MountAnimator.start()
	RunService.RenderStepped:Connect(function(dt)
		for _, player in ipairs(Players:GetPlayers()) do
			local character = player.Character
			local model = character and character:FindFirstChild("Mount")
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if model and root then
				local rig = rigs[player]
				-- 부품이 늦게 복제될 수 있어서, 다 모일 때까지 다시 모음
				if not rig or rig.model ~= model or #rig.joints < (model:GetAttribute("JointCount") or 0) then
					rig = collect(model)
					rigs[player] = rig
				end
				animate(rig, root, dt)
			else
				rigs[player] = nil
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		rigs[player] = nil
	end)
end

return MountAnimator
