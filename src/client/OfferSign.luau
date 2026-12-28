--[[
	OfferSign: 내 집 앞 🪧 상품 간판. 내 화면에서만 만들어서 나한테만 보임.

	무엇을 보여줄지:
	1. 방금(10분 안에) 가구를 도둑맞았고 도난 방지가 꺼져 있으면 → 🛡️ 도난 방지
	2. 집이 아직 작고 스타터 팩을 안 샀으면 → 🎁 스타터 팩
	3. 나머지 → 요일마다 바뀌는 오늘의 보너스 상품 (Monetization.DAILY_BONUS)

	저절로 뜨는 창은 없음. 간판 앞에서 직접 눌러야 구매 창이 뜸.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapLayout = require(ReplicatedStorage.Shared.MapLayout)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local Rewards = require(ReplicatedStorage.Shared.Rewards)
local Purchase = require(script.Parent.Purchase)

local player = Players.LocalPlayer

local OfferSign = {}

local STOLEN_SECONDS = 600 -- 도둑맞은 뒤 이 시간 동안 도난 방지를 보여줌
local STARTER_MAX_STAGE = 3 -- 집이 이 단계보다 작을 때만 스타터 팩을 보여줌

local GOLD = Color3.fromRGB(255, 214, 102)
local WHITE = Color3.new(1, 1, 1)

type Face = { title: TextLabel, name: TextLabel, detail: TextLabel, price: TextLabel, timer: TextLabel }

local function pickOffer(now: number): (string, Monetization.Product)
	local stolenAt = player:GetAttribute("StolenAt")
	if type(stolenAt) == "number" and now - stolenAt < STOLEN_SECONDS and not Monetization.isShielded(player, now) then
		return "🛡️ 또 도둑맞기 전에!", Monetization.getProductByKey("Shield30") :: Monetization.Product
	end
	if (player:GetAttribute("HouseStage") or 0) < STARTER_MAX_STAGE and not player:GetAttribute("Bought_StarterPack") then
		return "🌱 처음 시작한다면", Monetization.getProductByKey("StarterPack") :: Monetization.Product
	end
	return "🎁 오늘의 보너스", (Monetization.todayBonus(now))
end

local function makeFace(board: Part, normal: Enum.NormalId): Face
	local gui = Instance.new("SurfaceGui")
	gui.Face = normal
	gui.CanvasSize = Vector2.new(560, 350)
	gui.LightInfluence = 0.2
	gui.Parent = board
	local function line(y: number, height: number, color: Color3): TextLabel
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.05, y)
		label.Size = UDim2.fromScale(0.9, height)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.TextWrapped = true
		label.TextColor3 = color
		label.Text = ""
		label.Parent = gui
		return label
	end
	local face = {
		title = line(0.04, 0.16, GOLD),
		name = line(0.22, 0.19, WHITE),
		detail = line(0.43, 0.23, Color3.fromRGB(170, 235, 180)),
		price = line(0.68, 0.17, WHITE),
		timer = line(0.87, 0.1, Color3.fromRGB(190, 200, 220)),
	}
	face.price.BackgroundTransparency = 0
	face.price.BackgroundColor3 = Color3.fromRGB(0, 150, 95)
	face.price.Position = UDim2.fromScale(0.28, 0.68)
	face.price.Size = UDim2.fromScale(0.44, 0.17)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.25, 0)
	corner.Parent = face.price
	return face
end

local function build(plotIndex: number): (Model, { Face }, ProximityPrompt)
	local base = MapLayout.plotCFrame(MapLayout.PLOTS[plotIndex]) * CFrame.new(Rewards.SIGN_OFFSET)
	local model = Instance.new("Model")
	model.Name = "OfferSign"
	local function part(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false -- 나한테만 있는 간판이라 부딪히면 어색함
		p.Size = size
		p.CFrame = base * offset
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Parent = model
		return p
	end
	part("PoleL", Vector3.new(0.4, 3, 0.4), CFrame.new(-3, 1.5, 0), Color3.fromRGB(110, 75, 45))
	part("PoleR", Vector3.new(0.4, 3, 0.4), CFrame.new(3, 1.5, 0), Color3.fromRGB(110, 75, 45))
	part("Frame", Vector3.new(8.5, 5.5, 0.2), CFrame.new(0, 5.5, 0), GOLD)
	local board = part("Board", Vector3.new(8, 5, 0.4), CFrame.new(0, 5.5, 0), Color3.fromRGB(38, 40, 58))
	local faces = { makeFace(board, Enum.NormalId.Front), makeFace(board, Enum.NormalId.Back) }

	-- 바닥 가까이 있어야 걸어가면서 잡힘
	local anchor = part("PromptAnchor", Vector3.new(1, 1, 1), CFrame.new(0, 2.5, 0), WHITE)
	anchor.Transparency = 1
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "자세히 보기"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor

	model.Parent = Workspace
	return model, faces, prompt
end

function OfferSign.start()
	local model: Model? = nil
	local faces: { Face } = {}
	local prompt: ProximityPrompt? = nil
	local offer: Monetization.Product? = nil
	local builtIndex: number? = nil
	local message, messageUntil = "", 0
	local prices: { [string]: number } = {}

	local function set(key: string, value: string)
		for _, face in ipairs(faces) do
			local label = (face :: any)[key]
			-- 번역된 글자를 매번 한글로 되돌리지 않게, 내용이 바뀔 때만 넣음
			if label:GetAttribute("Source") ~= value then
				label:SetAttribute("Source", value)
				label.Text = value
			end
		end
	end

	local function refresh()
		local index = player:GetAttribute("PlotIndex")
		if index ~= builtIndex then
			if model then
				model:Destroy()
				model = nil
			end
			builtIndex = index
			if index then
				local newPrompt
				model, faces, newPrompt = build(index)
				prompt = newPrompt
				newPrompt.Triggered:Connect(function()
					if offer then
						message = Purchase.product(offer)
						messageUntil = os.clock() + 4
						refresh()
					end
				end)
			end
		end
		if not model or not prompt then
			return
		end

		local now = Workspace:GetServerTimeNow()
		local title, product = pickOffer(now)
		local bonus = Monetization.bonusFor(product.key, now)
		if offer ~= product then
			offer = product
			prompt.ObjectText = product.name
			if product.id ~= 0 and not prices[product.key] then
				task.spawn(function()
					local price = Purchase.realPrice(product.id, Enum.InfoType.Product)
					if price then
						prices[product.key] = price
						refresh()
					end
				end)
			end
		end
		set("title", title)
		set("name", product.name)
		set("detail", if bonus then string.format("오늘 사면 %s 더 드려요!", bonus.text) else product.description)
		set("price", string.format("R$ %d", prices[product.key] or product.robux))
		if message ~= "" and os.clock() < messageUntil then
			set("timer", message)
		elseif bonus then
			local left = Rewards.secondsUntilTomorrow(now)
			set("timer", string.format("⏰ 보너스 끝나기까지 %d시간 %d분", left // 3600, left % 3600 // 60))
		else
			set("timer", "")
		end
	end

	while true do
		refresh()
		task.wait(1)
	end
end

return OfferSign
