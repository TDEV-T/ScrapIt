--!strict

export type GamePassKey = "AutoMagnet" | "DoubleCash" | "VipScrapper" | "ExtraBot"

export type GamePassDef = {
	Key: GamePassKey,
	Name: string,
	PriceRobux: number,
	PassId: number, -- Replace 0 with your Creator Dashboard GamePass ID (shared per Experience)
	IconKey: "Magnet" | "Cash" | "Power" | "Compactor",
	ColorRGB: { number },
	Summary: string,
}

local GamePassConfig = {}

GamePassConfig.PASS_ORDER = {
	"AutoMagnet",
	"DoubleCash",
	"VipScrapper",
	"ExtraBot",
} :: { GamePassKey }

GamePassConfig.PASSES = {
	AutoMagnet = {
		Key = "AutoMagnet",
		Name = "MAGNET PRO",
		PriceRobux = 79,
		PassId = 0,
		IconKey = "Magnet",
		ColorRGB = { 82, 224, 255 },
		Summary = "+16m Auto-Vacuum & Compactor Auto-Feed from Lv.1!",
	},
	DoubleCash = {
		Key = "DoubleCash",
		Name = "2X CASH + SCRAP",
		PriceRobux = 199,
		PassId = 0,
		IconKey = "Cash",
		ColorRGB = { 122, 248, 146 },
		Summary = "Permanent 2x Cube Cash & +50% End-Run Lobby Scrap!",
	},
	VipScrapper = {
		Key = "VipScrapper",
		Name = "VIP SCRAPPER",
		PriceRobux = 299,
		PassId = 0,
		IconKey = "Power",
		ColorRGB = { 255, 206, 56 },
		Summary = "+50% Cash, +25% Speed, +50 Battery & +25% Scrap!",
	},
	ExtraBot = {
		Key = "ExtraBot",
		Name = "+1 SCRAPBOT",
		PriceRobux = 349,
		PassId = 0,
		IconKey = "Compactor",
		ColorRGB = { 255, 148, 54 },
		Summary = "+1 Permanent Bot Slot (Max 4) & +50% Bot Cargo!",
	},
} :: { [GamePassKey]: GamePassDef }

function GamePassConfig.AttrName(passKey: GamePassKey): string
	return "Pass_" .. passKey
end

function GamePassConfig.IsValidKey(raw: unknown): boolean
	return typeof(raw) == "string" and GamePassConfig.PASSES[raw :: GamePassKey] ~= nil
end

function GamePassConfig.IsOwned(player: Player, passKey: GamePassKey): boolean
	return player:GetAttribute(GamePassConfig.AttrName(passKey)) == true
end

return GamePassConfig
