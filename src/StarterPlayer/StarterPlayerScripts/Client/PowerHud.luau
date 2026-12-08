--!strict
-- Declarative Vide Retro Amber CRT battery readout (Desktop Top-Right, Mobile Top-Right stacked under Inventory).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Packages = ReplicatedStorage:WaitForChild("Packages")
local Vide = require(Packages:WaitForChild("vide"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local UpgradeConfig = require(Shared:WaitForChild("UpgradeConfig"))
local VideTheme = require(Shared:WaitForChild("VideTheme"))

local create = Vide.create
local derive = Vide.derive
local effect = Vide.effect
local mount = Vide.mount
local source = Vide.source

local PowerHud = {}

function PowerHud.Init()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local C = VideTheme.Colors

	mount(function()
		local vp = VideTheme.useViewport()
		local powerAttr = VideTheme.useAttribute(player, "Power", Config.POWER_MAX)
		local maxPowerAttr = VideTheme.useAttribute(player, "MaxPower", 0)
		local chargingAttr = VideTheme.useAttribute(player, "PowerCharging", false)
		local batteryLvl = VideTheme.useAttribute(player, UpgradeConfig.AttrName("Battery"), 1)

		local effectiveMax = derive(function()
			local _ = batteryLvl()
			local m = maxPowerAttr()
			if m > 0 then
				return m
			end
			return UpgradeConfig.GetPlayerStats(player).MaxPower or Config.POWER_MAX
		end)
		local ratio = derive(function()
			return math.clamp(powerAttr() / math.max(1, effectiveMax()), 0, 1)
		end)
		local isLow = derive(function()
			return ratio() <= 0.30 and not chargingAttr()
		end)

		local panelPos = derive(function()
			if vp.Compact() then
				local invBottomY = math.ceil(vp.TopSafeY() + 68 * vp.HudScale() + 5)
				return UDim2.new(1, -10, 0, invBottomY)
			end
			return UDim2.new(1, -20, 0, 66)
		end)

		local panelRef = source(nil :: Frame?)
		local wasLow = false
		effect(function()
			local lowNow = isLow()
			local p = panelRef()
			if lowNow and not wasLow and p then
				VideTheme.PlayGlitchPulse(p, C.Alert)
			end
			wasLow = lowNow
		end)

		local panel = VideTheme.TerminalPanel {
			Name = "PowerTerminal",
			AnchorPoint = Vector2.new(1, 0),
			Position = panelPos,
			Size = function()
				return if vp.Compact() then UDim2.fromOffset(224, 44) else UDim2.fromOffset(252, 66)
			end,
			BgTransparency = 0.14,
			StrokeColor = function()
				return if isLow() then C.Alert else C.Amber
			end,
			Scale = vp.HudScale,
			HeaderTitle = function()
				return if vp.Compact() then "> BATT" else "> BATT_SYS // POWER"
			end,
			HeaderHeight = 22,
			HeaderTextSize = 13,
			HeaderChildren = {
				create "TextLabel" {
					Name = "PowerPercent",
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -8, 0, 0),
					Size = UDim2.fromOffset(58, 22),
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Pixel,
					TextSize = 14,
					TextXAlignment = Enum.TextXAlignment.Right,
					TextColor3 = function()
						return if isLow() then C.Alert else C.Ink
					end,
					Text = function()
						return string.format("%d%%", math.ceil(ratio() * 100))
					end,
					ZIndex = 6,
				},
			},
			Scanlines = 8,
			CornerTicks = 3,
			ZIndex = 4,
			Children = {
				create "TextLabel" {
					Name = "PowerStatusText",
					Position = function()
						return if vp.Compact() then UDim2.fromOffset(8, 20) else UDim2.fromOffset(10, 26)
					end,
					Size = function()
						return if vp.Compact() then UDim2.new(1, -16, 0, 14) else UDim2.new(1, -20, 0, 18)
					end,
					BackgroundTransparency = 1,
					Font = VideTheme.Fonts.Mono,
					TextSize = function()
						return if vp.Compact() then 12 else 13
					end,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextColor3 = function()
						if chargingAttr() then
							return C.Cash
						elseif isLow() then
							return C.Alert
						end
						return C.Bright
					end,
					Text = function()
						local curP = math.floor(powerAttr())
						local maxP = math.floor(effectiveMax())
						if chargingAttr() then
							return string.format("%d/%d  |  CHARGING +", curP, maxP)
						elseif isLow() then
							return string.format("%d/%d  |  RETURN TO DOCK!", curP, maxP)
						end
						return string.format("%d/%d  |  READY", curP, maxP)
					end,
					ZIndex = 5,
				},
				create "Frame" {
					Name = "PowerBarTrack",
					Position = function()
						return if vp.Compact() then UDim2.fromOffset(8, 34) else UDim2.fromOffset(10, 48)
					end,
					Size = function()
						return if vp.Compact() then UDim2.new(1, -16, 0, 6) else UDim2.new(1, -20, 0, 10)
					end,
					BackgroundColor3 = C.Track,
					BorderSizePixel = 0,
					ZIndex = 5,
					{
						VideTheme.BorderStroke(C.Dim, 1),
						create "Frame" {
							Name = "PowerBarFill",
							Size = function()
								return UDim2.fromScale(ratio(), 1)
							end,
							BackgroundColor3 = function()
								if chargingAttr() then
									return C.Cash
								elseif isLow() then
									return C.Alert
								end
								return C.Amber
							end,
							BorderSizePixel = 0,
							ZIndex = 6,
						},
					},
				},
			},
		}
		panelRef(panel)

		task.defer(function()
			if panel.Parent then
				VideTheme.PlayGlitchIn(panel, panelPos(), 0.14, C.Amber)
			end
		end)

		return create "ScreenGui" {
			Name = "PowerHud",
			DisplayOrder = 5,
			ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
			ResetOnSpawn = false,
			IgnoreGuiInset = true,
			panel,
		}
	end, playerGui)
end

return PowerHud
