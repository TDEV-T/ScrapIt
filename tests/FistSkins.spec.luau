--!strict

local FistSkinConfig = require("../src/ReplicatedStorage/Shared/FistSkinConfig")

local passed = 0
local failed = 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print("[PASS] " .. name)
	else
		failed += 1
		warn("[FAIL] " .. name .. " -> " .. tostring(err))
	end
end

test("starter skin exists and cannot be sold or rolled", function()
	local def = FistSkinConfig.SKINS[FistSkinConfig.DEFAULT_SKIN]
	assert(def ~= nil and def.RigMode == "Boxing")
	assert(def.Weight == 0 and def.SalvageScrap == 0)
	local canSell, refund = FistSkinConfig.GetCanSellSkin("CrimsonClassic", true)
	assert(not canSell and refund == 0)
end)

test("shop exclusive skin is not in gacha pool and has shop cost", function()
	local gold = FistSkinConfig.SKINS.GoldenRelic
	assert(gold.ShopExclusive and gold.Weight == 0 and (gold.ShopCost or 0) > 0)
	assert(FistSkinConfig.GetOddsPercent("GoldenRelic") == 0)
	local canSell, refund = FistSkinConfig.GetCanSellSkin("GoldenRelic", true)
	assert(canSell and refund == gold.SalvageScrap)
end)

test("gacha odds sum to ~100% across rollable skins", function()
	local sum = 0
	for _, id in FistSkinConfig.SKIN_ORDER do
		sum += FistSkinConfig.GetOddsPercent(id)
	end
	assert(sum >= 99.5 and sum <= 100.5, "Unexpected odds sum: " .. tostring(sum))
end)

test("pity guarantees Rare+ at 5, Epic+ at 10, and Mythic at 20", function()
	local seed = 12345
	local rng = {
		NextNumber = function(_self: any, minVal: number, maxVal: number): number
			seed = (seed * 1103515245 + 12345) % 2147483648
			return minVal + (seed / 2147483648) * (maxVal - minVal)
		end,
	}
	for _ = 1, 25 do
		local rareId = FistSkinConfig.RollFistSkin(rng, FistSkinConfig.PITY_RARE - 1)
		local r = FistSkinConfig.SKINS[rareId].Rarity
		assert(r == "Rare" or r == "Epic" or r == "Mythic", "Expected Rare+ at pity 5, got " .. r)

		local epicId = FistSkinConfig.RollFistSkin(rng, FistSkinConfig.PITY_EPIC - 1)
		local er = FistSkinConfig.SKINS[epicId].Rarity
		assert(er == "Epic" or er == "Mythic", "Expected Epic+ at pity 10, got " .. er)
	end

	local mythicId, nextPity = FistSkinConfig.RollFistSkin(rng, FistSkinConfig.PITY_MYTHIC - 1)
	assert(mythicId == "VoidSingularity" and nextPity == 0)
end)

test("shop items have valid stock caps and positive costs", function()
	for _, itemId in FistSkinConfig.SHOP_ITEM_ORDER do
		local item = FistSkinConfig.SHOP_ITEMS[itemId]
		assert(item.Cost > 0 and item.MaxStock >= 1)
	end
end)

print(string.format("\nFistSkins Suite: %d passed, %d failed", passed, failed))
if failed > 0 then
	error("FistSkins test suite failed")
end
