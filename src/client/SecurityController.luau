--[[
	SecurityController: CCTV에 찍힌 도둑(또는 숨은 가구)을 내 화면에만 잠깐 빨갛게 표시.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SecurityController = {}

function SecurityController.start()
	local cctvRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CctvPing") :: RemoteEvent

	cctvRemote.OnClientEvent:Connect(function(target: Instance?, showTime: number?)
		if not target or not target.Parent then
			return
		end
		local highlight = Instance.new("Highlight")
		highlight.Name = "CctvHighlight"
		highlight.FillColor = Color3.fromRGB(255, 120, 0)
		highlight.FillTransparency = 0.4
		highlight.OutlineColor = Color3.fromRGB(255, 50, 0)
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop -- 벽 너머로도 보임
		highlight.Adornee = target
		highlight.Parent = target
		Debris:AddItem(highlight, showTime or 3)
	end)
end

return SecurityController
