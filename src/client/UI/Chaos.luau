-- Chaos (UI): the banner when a chaos minute starts and the chip with the time left in the StatusRow (tap = the rule).
-- Decides if I should see it at all: attribute ChaosShow = rule id on my player, read by Chaos.client and IdleAnims.
-- Not in mini-games, races and the boss fight, and not as a newcomer.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Plan = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Chaos"))
local Theme = require(script.Parent.Theme)

local Chaos = {}

local player = Players.LocalPlayer
local TICK = 0.2

function Chaos.Init(ctx: any)
	local chip: TextButton = Theme.new("TextButton", {
		Name = "ChaosChip",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.Colors.Dark,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = -1, -- like the live event, never at the same time
		Visible = false,
		Parent = ctx.HudTop:WaitForChild("StatusRow"),
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14), Parent = chip })
	Theme.Corner(chip, 17)
	local stroke = Theme.Stroke(chip, Theme.Colors.White, 2)
	local label = Theme.Label({
		Text = "",
		TextSize = 17,
		TextStrokeTransparency = 0.3,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 34),
		Parent = chip,
	})

	local function current(): Plan.Rule?
		return Plan.ById[workspace:GetAttribute("ChaosId")]
	end
	chip.Activated:Connect(function()
		local rule = current()
		if rule then
			Theme.PlaySound("Click", 0.4)
			ctx.Toast(("%s %s: %s"):format(rule.Emoji, rule.Name, rule.Text), rule.Color)
		end
	end)

	local told: number? = nil -- ChaosEndsAt of the minute I know about
	local function refresh()
		local rule = current()
		local endsAt = tonumber(workspace:GetAttribute("ChaosEndsAt")) or 0
		local left = endsAt - workspace:GetServerTimeNow()
		if left <= 0 or ctx.IsNewcomer() or Plan.Playing(player) then
			rule = nil
		end
		local id = if rule then rule.Id else nil
		if player:GetAttribute("ChaosShow") ~= id then
			player:SetAttribute("ChaosShow", id)
		end
		chip.Visible = rule ~= nil
		if not rule then
			return
		end
		label.Text = ("%s %s  %s"):format(rule.Emoji, rule.Name, Theme.Time(left))
		if told ~= endsAt then
			told = endsAt
			chip.BackgroundColor3 = Theme.Darken(rule.Color, 0.45)
			stroke.Color = rule.Color
			ctx.Announce(("%s CHAOS MINUTE: %s! %s"):format(rule.Emoji, string.upper(rule.Name), rule.Text), rule.Color)
		end
	end
	task.spawn(function()
		while true do
			refresh()
			task.wait(TICK)
		end
	end)
end

return Chaos
