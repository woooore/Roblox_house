--[[
	MonetizationService: 로벅스 결제 처리.

	- 게임패스: 접속할 때 보유 여부 확인 → Pass_<key> Attribute로 표시
	  게임 안에서 사면 PromptGamePassPurchaseFinished로 바로 적용
	- 개발자 상품: ProcessReceipt에서 지급
	  · 같은 영수증은 두 번 지급하지 않음 (ProcessedReceipts에 기록)
	  · 지급 후 바로 저장, 저장 실패 시 NotProcessedYet → 로블록스가 나중에 다시 시도
	- 효과 계산은 src/shared/Monetization.luau (수익 배수, 경험치 배수)
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Util = require(ReplicatedStorage.Shared.Util)
local Monetization = require(ReplicatedStorage.Shared.Monetization)
local DataService = require(script.Parent.DataService)
local PotionService = require(script.Parent.PotionService)

local MonetizationService = {}

local MAX_RECEIPTS = 50

local notify: (player: Player, message: string, kind: string?) -> () = function() end

local function grantPass(player: Player, pass: Monetization.Pass)
	player:SetAttribute("Pass_" .. pass.key, true)
end

-- 접속 시 게임패스 보유 확인
function MonetizationService.loadPasses(player: Player)
	local studioTest = Config.STUDIO_GRANT_ALL_PASSES and RunService:IsStudio()
	for _, pass in ipairs(Monetization.PASSES) do
		if studioTest then
			grantPass(player, pass)
		elseif pass.id ~= 0 then
			local ok, owns
			for attempt = 1, 3 do
				ok, owns = pcall(function()
					return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
				end)
				if ok then
					break
				end
				task.wait(attempt)
			end
			if ok and owns then
				grantPass(player, pass)
			elseif not ok then
				warn("[Monetization] 게임패스 확인 실패:", pass.key, owns)
			end
		end
	end
end

local function giveContents(player: Player, product: Monetization.Contents)
	if product.coins then
		DataService.addMoney(player, product.coins)
		notify(player, string.format("구매 완료! +%s %s", Util.formatNumber(product.coins), Config.CURRENCY_NAME), "success")
	end
	if product.boostMinutes then
		DataService.addXpBoost(player, product.boostMinutes * 60)
		notify(player, string.format("⚡ 경험치 2배 부스트 %d분 추가!", product.boostMinutes), "level")
	end
	if product.shieldMinutes then
		DataService.addShield(player, product.shieldMinutes * 60)
		notify(player, string.format("🛡️ 도난 방지 %d분 추가! 아무도 내 가구를 못 훔쳐가요", product.shieldMinutes), "level")
	end
	if product.potion then
		PotionService.give(player, product.potion, product.potionSeconds)
	end
	if product.partyMinutes then
		-- 🎉 서버 전체 파티: 이미 열려 있으면 시간 누적
		local base = math.max(Workspace:GetServerTimeNow(), Workspace:GetAttribute("PartyUntil") or 0)
		Workspace:SetAttribute("PartyUntil", base + product.partyMinutes * 60)
		for _, other in ipairs(Players:GetPlayers()) do
			notify(other, string.format("🎉 %s님이 코인 파티를 열었어요! %d분간 모두 침입 수익 2배!", player.DisplayName, product.partyMinutes), "level")
		end
	end
end

local function grantProduct(player: Player, product: Monetization.Product)
	giveContents(player, product)
	if product.once then
		DataService.markOnce(player, "Bought_" .. product.key)
	end
	-- 🎁 요일별 보너스 (자정 직전에 산 사람도 받도록 조금 전 날짜도 확인)
	local now = os.time()
	local bonus = Monetization.bonusFor(product.key, now) or Monetization.bonusFor(product.key, now - Monetization.BONUS_GRACE)
	if bonus then
		notify(player, string.format("🎁 오늘의 보너스! %s 추가!", bonus.text), "level")
		giveContents(player, bonus)
	end
end

local function processReceipt(receipt): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- 다음 접속 때 다시 시도됨
	end
	local data = DataService.get(player)
	if not data or not DataService.canPersist(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet -- 데이터 로딩 전이거나 저장이 안 되는 상태 → 나중에 다시 지급
	end

	local purchaseId = tostring(receipt.PurchaseId)
	if table.find(data.ProcessedReceipts, purchaseId) then
		-- 이미 지급함. 단, 저장까지 끝나야 완료로 처리
		return if DataService.save(player)
			then Enum.ProductPurchaseDecision.PurchaseGranted
			else Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local product = Monetization.getProductById(receipt.ProductId)
	if not product then
		warn("[Monetization] 모르는 상품 ID:", receipt.ProductId)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	grantProduct(player, product)

	table.insert(data.ProcessedReceipts, purchaseId)
	while #data.ProcessedReceipts > MAX_RECEIPTS do
		table.remove(data.ProcessedReceipts, 1)
	end

	if not DataService.save(player) then
		-- 메모리엔 지급 + 영수증 기록됨 → 재시도 때 중복 지급 안 됨
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService.init(notifyFn: (player: Player, message: string, kind: string?) -> (), studioTestRemote: RemoteEvent)
	notify = notifyFn

	-- Studio 테스트용: 상품 ID 등록 전에도 상점에서 눌러보면 바로 지급 (실제 서버에서는 무시)
	studioTestRemote.OnServerEvent:Connect(function(player, key)
		if not RunService:IsStudio() or type(key) ~= "string" then
			return
		end
		for _, product in ipairs(Monetization.PRODUCTS) do
			if product.key == key then
				grantProduct(player, product)
				return
			end
		end
		for _, pass in ipairs(Monetization.PASSES) do
			if pass.key == key then
				grantPass(player, pass)
				notify(player, string.format("(테스트) %s 지급!", pass.name), "level")
				return
			end
		end
	end)

	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		local pass = Monetization.getPassById(passId)
		if pass then
			grantPass(player, pass)
			notify(player, string.format("%s 구매 완료! 영구 적용돼요 🎉", pass.name), "level")
		end
	end)
end

return MonetizationService
