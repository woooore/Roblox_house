--[[
	Purchase: 로벅스 구매 창 띄우기. 🛒 상점과 🪧 집 앞 간판이 같이 씀.
	실제 지급은 서버(MonetizationService)가 함.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Monetization = require(ReplicatedStorage.Shared.Monetization)

local player = Players.LocalPlayer

local Purchase = {}

-- 상품 ID 를 아직 안 넣었을 때: Studio 에서는 테스트로 바로 지급, 실제 서버에서는 "준비 중"
local function notReady(key: string): string
	if RunService:IsStudio() then
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local remote = remotes and remotes:FindFirstChild("StudioTestProduct")
		if remote then
			(remote :: RemoteEvent):FireServer(key)
		end
		return "(Studio 테스트) 무료로 바로 지급했어요"
	end
	return "아직 준비 중인 상품이에요 (상품 ID 미설정)"
end

-- 반환: 화면에 보여줄 안내 (없으면 "")
function Purchase.pass(pass: Monetization.Pass): string
	if Monetization.hasPass(player, pass.key) then
		return ""
	end
	if pass.id == 0 then
		return notReady(pass.key)
	end
	MarketplaceService:PromptGamePassPurchase(player, pass.id)
	return ""
end

function Purchase.product(product: Monetization.Product): string
	if product.once and player:GetAttribute("Bought_" .. product.key) then
		return ""
	end
	if product.id == 0 then
		return notReady(product.key)
	end
	MarketplaceService:PromptProductPurchase(player, product.id)
	return ""
end

-- 로블록스에 등록된 실제 가격 (나라별로 다를 수 있음). 모르면 nil. 기다릴 수 있음
function Purchase.realPrice(id: number, infoType: Enum.InfoType): number?
	if id == 0 then
		return nil
	end
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfo(id, infoType)
	end)
	local price = ok and info and info.PriceInRobux
	return if type(price) == "number" then price else nil
end

return Purchase
