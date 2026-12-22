--[[
	HUD: 돈 / 레벨 / 경험치 바 / 침입 중 배너 / 알림 토스트.
	값은 전부 서버가 넣어주는 플레이어 Attribute를 읽어서 표시만 함.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local Mounts = require(ReplicatedStorage.Shared.Mounts)
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer

local Hud = {}

local KIND_COLORS = {
	info = Color3.fromRGB(45, 45, 55),
	success = Color3.fromRGB(46, 125, 50),
	fail = Color3.fromRGB(183, 28, 28),
	level = Color3.fromRGB(123, 31, 162),
}

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function label(props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextScaled = true
	for key, value in pairs(props) do
		(l :: any)[key] = value
	end
	return l
end

function Hud.start()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- 왼쪽 아래: 돈 + 레벨 (왼쪽 위는 로블록스 채팅창 자리라서 피함)
	local stats = Instance.new("Frame")
	stats.Name = "Stats"
	stats.Size = UDim2.fromOffset(240, 86)
	stats.AnchorPoint = Vector2.new(0, 1)
	stats.Position = UDim2.new(0, 12, 1, -96)
	stats.BackgroundColor3 = Color3.fromRGB(25, 25, 30)
	stats.BackgroundTransparency = 0.25
	stats.Parent = gui
	corner(stats, 10)

	local moneyLabel = label({
		Size = UDim2.new(1, -20, 0, 34),
		Position = UDim2.fromOffset(10, 8),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(255, 214, 102),
		Text = "💰 0",
		Parent = stats,
	})

	local levelLabel = label({
		Size = UDim2.new(1, -20, 0, 20),
		Position = UDim2.fromOffset(10, 44),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "Lv.1",
		Parent = stats,
	})

	local xpBack = Instance.new("Frame")
	xpBack.Size = UDim2.new(1, -20, 0, 8)
	xpBack.Position = UDim2.fromOffset(10, 68)
	xpBack.BackgroundColor3 = Color3.fromRGB(60, 60, 70)
	xpBack.BorderSizePixel = 0
	xpBack.Parent = stats
	corner(xpBack, 4)

	-- 침입 중 쌓이는 (아직 확정 안 된) 경험치: 연한 노란색으로 미리 보여줌
	local xpPending = Instance.new("Frame")
	xpPending.Name = "Pending"
	xpPending.Size = UDim2.fromScale(0, 1)
	xpPending.BackgroundColor3 = Color3.fromRGB(255, 214, 102)
	xpPending.BackgroundTransparency = 0.3
	xpPending.BorderSizePixel = 0
	xpPending.Parent = xpBack
	corner(xpPending, 4)

	local xpFill = Instance.new("Frame")
	xpFill.ZIndex = 2
	xpFill.Size = UDim2.fromScale(0, 1)
	xpFill.BackgroundColor3 = Color3.fromRGB(129, 212, 250)
	xpFill.BorderSizePixel = 0
	xpFill.Parent = xpBack
	corner(xpFill, 4)

	-- 돈 표시 아래: 적용 중인 효과 (패스, 부스트, 탈것)
	local buffLabel = label({
		Name = "Buffs",
		Size = UDim2.fromOffset(540, 26),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 14, 1, -62),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextScaled = false,
		TextSize = 15,
		TextStrokeTransparency = 0.4,
		Text = "",
		Parent = gui,
	})

	-- 위쪽 가운데: 침입 중 배너
	local banner = Instance.new("Frame")
	banner.Name = "IntrusionBanner"
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Size = UDim2.fromOffset(520, 64)
	banner.Position = UDim2.new(0.5, 0, 0, 12)
	banner.BackgroundColor3 = Color3.fromRGB(120, 20, 20)
	banner.BackgroundTransparency = 0.15
	banner.Visible = false
	banner.Parent = gui
	corner(banner, 10)

	local bannerTitle = label({
		Size = UDim2.new(1, -20, 0, 24),
		Position = UDim2.fromOffset(10, 6),
		Text = "",
		Parent = banner,
	})
	local bannerAmount = label({
		Size = UDim2.new(1, -20, 0, 26),
		Position = UDim2.fromOffset(10, 32),
		TextColor3 = Color3.fromRGB(255, 214, 102),
		Text = "",
		Parent = banner,
	})

	-- 아래쪽 가운데: 들고 있는 가구
	local carryLabel = label({
		Name = "CarryLabel",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(440, 40),
		Position = UDim2.new(0.5, 0, 1, -90),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Color3.fromRGB(25, 25, 30),
		TextScaled = false,
		TextSize = 20,
		Visible = false,
		Parent = gui,
	})
	corner(carryLabel, 8)

	-- 숨어 있을 때: 화면 어둡게 + 안내
	local hideOverlay = Instance.new("Frame")
	hideOverlay.Name = "HideOverlay"
	hideOverlay.Size = UDim2.fromScale(1, 1)
	hideOverlay.BackgroundColor3 = Color3.new(0, 0, 0)
	hideOverlay.BackgroundTransparency = 0.55
	hideOverlay.BorderSizePixel = 0
	hideOverlay.ZIndex = 0
	hideOverlay.Visible = false
	hideOverlay.Parent = gui

	local hideLabel = label({
		Name = "HideLabel",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(440, 40),
		Position = UDim2.new(0.5, 0, 1, -90),
		BackgroundTransparency = 0.2,
		BackgroundColor3 = Color3.fromRGB(25, 25, 30),
		TextScaled = false,
		TextSize = 20,
		Visible = false,
		Parent = gui,
	})
	corner(hideLabel, 8)

	local function refreshHide()
		local spot = player:GetAttribute("HidingIn")
		local hidden = player:GetAttribute("Hidden") == true
		hideOverlay.Visible = hidden
		hideLabel.Visible = hidden
		if hidden then
			hideLabel.Text = string.format("🤫 %s에 숨는 중 · [F] 나오기", spot or "가구")
		end
	end
	for _, name in ipairs({ "Hidden", "HidingIn" }) do
		player:GetAttributeChangedSignal(name):Connect(refreshHide)
	end
	refreshHide()

	-- 알림 토스트 영역
	local toasts = Instance.new("Frame")
	toasts.Name = "Toasts"
	toasts.AnchorPoint = Vector2.new(0.5, 0)
	toasts.Size = UDim2.fromOffset(420, 300)
	toasts.Position = UDim2.new(0.5, 0, 0, 90)
	toasts.BackgroundTransparency = 1
	toasts.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = toasts

	-- 값 갱신
	-- 침입 중에는 쌓이는 경험치(대기)까지 합쳐서 "예상 레벨"을 실시간으로 보여줌.
	-- 바가 꽉 차면 레벨이 오르고 다음 레벨 바가 다시 차오름. 나가면 확정, 잡히면 원래대로.
	local showToast: (message: string, kind: string) -> ()
	local lastProjectedLevel = 0
	local function refreshStats()
		local money = player:GetAttribute("Money") or 0
		local level = player:GetAttribute("Level") or 1
		local xp = player:GetAttribute("Xp") or 0
		local pendingRaw = player:GetAttribute("PendingXp") or 0
		-- 나갈 때 게임패스/부스트 배수가 적용되니까 미리 반영
		local pendingXp = math.floor(pendingRaw * Monetization.xpMultiplier(player, Workspace:GetServerTimeNow()))

		local projectedLevel = level
		local remaining = xp + pendingXp
		while remaining >= Config.xpToNext(projectedLevel) do
			remaining -= Config.xpToNext(projectedLevel)
			projectedLevel += 1
		end
		local need = Config.xpToNext(projectedLevel)

		moneyLabel.Text = if player:GetAttribute("UnlimitedMoney")
			then "💰 무제한 (테스트)"
			else string.format("💰 %s %s", Util.formatNumber(money), Config.CURRENCY_NAME)

		if projectedLevel > level then
			-- 대기 경험치로 레벨이 오른 상태: 바 전체가 노란색(미확정)
			levelLabel.Text = string.format("Lv.%d ⬆   (%d / %d XP  나가면 확정)", projectedLevel, remaining, need)
			xpFill.Size = UDim2.fromScale(0, 1)
			xpPending.Size = UDim2.fromScale(math.clamp(remaining / need, 0, 1), 1)
		else
			if pendingXp > 0 then
				levelLabel.Text = string.format("Lv.%d   (%d / %d XP  +%d 대기)", level, xp, need, pendingXp)
			else
				levelLabel.Text = string.format("Lv.%d   (%d / %d XP)", level, xp, need)
			end
			xpFill.Size = UDim2.fromScale(math.clamp(xp / need, 0, 1), 1)
			xpPending.Size = UDim2.fromScale(math.clamp(remaining / need, 0, 1), 1)
		end

		-- 침입 중 예상 레벨이 오르면 알림
		if pendingXp > 0 and projectedLevel > lastProjectedLevel and lastProjectedLevel > 0 and showToast then
			showToast(string.format("⬆ Lv.%d 달성! (집에서 나가면 확정)", projectedLevel), "level")
		end
		lastProjectedLevel = projectedLevel
	end

	local function refreshBanner()
		local owner = player:GetAttribute("IntrudingOwner")
		if owner then
			banner.Visible = true
			local night = Config.isNight(game:GetService("Lighting").ClockTime)
			local mountMult = Mounts.bonusMultiplier(player)
			local mountPercent = Mounts.bonusPercentOf(player)
			local perSecond = Config.incomePerSecond(player:GetAttribute("Level") or 1) * Monetization.incomeMultiplier(player) * mountMult
			if night then
				perSecond *= Config.NIGHT_INCOME_MULT
			end
			local tags = ""
			if night then
				tags ..= " 🌙 밤 x1.5"
			end
			if mountPercent > 0 then
				tags ..= string.format(" 🦁 +%d%%", mountPercent)
			end
			bannerTitle.Text = string.format("🤫 %s님의 집 침입 중 (초당 +%s)%s", owner, Util.formatNumber(math.floor(perSecond + 0.5)), tags)
			bannerAmount.Text = string.format(
				"+%s %s · +%d XP  (나가야 확정! 잡히면 몰수)",
				Util.formatNumber(player:GetAttribute("PendingMoney") or 0),
				Config.CURRENCY_NAME,
				player:GetAttribute("PendingXp") or 0
			)
		else
			banner.Visible = false
		end
	end

	local function refreshCarry()
		local itemName = player:GetAttribute("CarryingItem")
		if itemName then
			carryLabel.Visible = true
			local stolen = player:GetAttribute("CarryingStolen") == true
			carryLabel.Text = string.format(
				"%s %s 들고 있는 중 · 속도 %d%% · [G] 내려놓기",
				if stolen then "🚨 도난품" else "📦",
				itemName,
				player:GetAttribute("CarrySpeed") or 100
			)
			carryLabel.BackgroundColor3 = if stolen then Color3.fromRGB(140, 20, 20) else Color3.fromRGB(25, 25, 30)
		else
			carryLabel.Visible = false
		end
	end

	for _, name in ipairs({ "CarryingItem", "CarrySpeed", "CarryingStolen" }) do
		player:GetAttributeChangedSignal(name):Connect(refreshCarry)
	end
	refreshCarry()

	local function refreshBuffs()
		local parts = {}
		local party = math.floor(Monetization.partyRemaining())
		if party > 0 then
			table.insert(parts, string.format("🎉파티 수익x2 %d:%02d", party // 60, party % 60))
		end
		if Monetization.hasPass(player, "VIP") then
			table.insert(parts, "👑VIP")
		end
		if Monetization.hasPass(player, "IncomeX2") then
			table.insert(parts, "💰수익x2")
		end
		if Monetization.hasPass(player, "XpX2") then
			table.insert(parts, "⭐경험치x2")
		end
		if Monetization.hasPass(player, "Strong") then
			table.insert(parts, "💪힘+" .. Monetization.STRONG_BONUS)
		end
		local mountId = player:GetAttribute("Mount")
		local mountDef = if type(mountId) == "string" then Mounts.get(mountId) else nil
		if mountDef then
			table.insert(parts, string.format("%s%s +%d%%", mountDef.emoji, mountDef.name, mountDef.bonusPercent))
		end
		local boostUntil = player:GetAttribute("XpBoostUntil")
		local remaining = if type(boostUntil) == "number" then math.floor(boostUntil - Workspace:GetServerTimeNow()) else 0
		if remaining > 0 then
			table.insert(parts, string.format("⚡부스트 %d:%02d", remaining // 60, remaining % 60))
		end
		-- 물약
		local now = Workspace:GetServerTimeNow()
		if player:GetAttribute("Invisible") then
			table.insert(parts, string.format("👻투명 %ds", math.max(0, math.floor((player:GetAttribute("InvisibleUntil") or 0) - now))))
		end
		if player:GetAttribute("SpeedPotion") then
			table.insert(parts, string.format("💨스피드 %ds", math.max(0, math.floor((player:GetAttribute("SpeedUntil") or 0) - now))))
		end
		-- 낮/밤
		local clock = game:GetService("Lighting").ClockTime
		table.insert(parts, string.format("%s %02d:%02d", if Config.isNight(clock) then "🌙밤(침입 수익 x1.5)" else "🌞낮", math.floor(clock), math.floor((clock % 1) * 60)))
		buffLabel.Text = table.concat(parts, "  ")

		-- 투명 중엔 내 캐릭터에 테두리 (나만 보임)
		local character = player.Character
		if character then
			local outline = character:FindFirstChild("InvisibleOutline")
			if player:GetAttribute("Invisible") and not outline then
				local highlight = Instance.new("Highlight")
				highlight.Name = "InvisibleOutline"
				highlight.FillTransparency = 1
				highlight.OutlineColor = Color3.fromRGB(180, 220, 255)
				highlight.Parent = character
			elseif not player:GetAttribute("Invisible") and outline then
				outline:Destroy()
			end
		end
	end
	task.spawn(function()
		while true do
			refreshBuffs()
			task.wait(1)
		end
	end)

	for _, name in ipairs({ "Money", "Level", "Xp", "PendingXp", "UnlimitedMoney" }) do
		player:GetAttributeChangedSignal(name):Connect(refreshStats)
	end
	for _, name in ipairs({ "IntrudingOwner", "PendingMoney", "PendingXp", "Mount", "Level" }) do
		player:GetAttributeChangedSignal(name):Connect(refreshBanner)
	end
	player:GetAttributeChangedSignal("Mount"):Connect(refreshBuffs)
	refreshStats()
	refreshBanner()

	-- 알림
	local order = 0
	showToast = function(message: string, kind: string)
		order += 1
		local toast = label({
			Size = UDim2.fromOffset(400, 40),
			BackgroundTransparency = 0.1,
			BackgroundColor3 = KIND_COLORS[kind] or KIND_COLORS.info,
			TextScaled = false,
			TextSize = 20,
			Text = message,
			LayoutOrder = order,
			Parent = toasts,
		})
		corner(toast, 8)

		task.delay(3, function()
			local fade = TweenInfo.new(0.5)
			TweenService:Create(toast, fade, { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
			task.wait(0.5)
			toast:Destroy()
		end)
	end

	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local notifyRemote = remotes:WaitForChild("Notify") :: RemoteEvent
	notifyRemote.OnClientEvent:Connect(showToast)
end

return Hud
