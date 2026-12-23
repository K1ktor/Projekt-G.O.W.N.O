-- Rebirth screen (right HUD button): how far to the next rebirth, what it gives, what stays and what resets.
-- Open any time, so the long goal is visible from the first minutes; the button fires "Rebirth" (RebirthService checks everything).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local RebirthPanel = {}

local GOLD = Color3.fromRGB(255, 214, 60)

local ctx: any
local panel: any
local nowMult: TextLabel
local nextMult: TextLabel
local perkLabel: TextLabel
local barFill: Frame
local barText: TextLabel
local button: TextButton

local function trim(n: number): string
	return (string.format("%.2f", n):gsub("%.?0+$", ""))
end

local function title(parent: Instance, text: string, size: number, color: Color3?, pos: UDim2, box: UDim2, align: Enum.TextXAlignment?): TextLabel
	local l = Theme.Label({
		Text = text,
		Font = Theme.FontTitle,
		TextSize = size,
		TextColor3 = color or Theme.Colors.White,
		TextStrokeTransparency = 1,
		TextWrapped = false,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		Position = pos,
		Size = box,
		Parent = parent,
	})
	Theme.Outline(l, 2)
	return l
end

-- one column of short lines with an icon in front
local function column(x: number, head: string, color: Color3, lines: { string })
	local card = Theme.new("Frame", {
		Position = UDim2.new(x, if x > 0 then 7 else 0, 0, 132),
		Size = UDim2.new(0.5, -7, 0, 148),
		Parent = panel.Content,
	})
	Theme.Corner(card, 18)
	Theme.Stroke(card, color, 3)
	Theme.Gradient(card, Theme.Colors.CardLight, Theme.Colors.Card, 90)
	title(card, head, 26, color, UDim2.fromOffset(0, 5), UDim2.new(1, 0, 0, 28))
	for i, text in lines do
		Theme.Label({
			Text = text,
			TextSize = 20,
			TextStrokeTransparency = 0.5,
			TextWrapped = false,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.fromOffset(18, 8 + i * 27),
			Size = UDim2.new(1, -26, 0, 26),
			Parent = card,
		})
	end
end

local function refresh()
	local s = ctx.Snapshot
	if not s or not panel.IsOpen then
		return
	end
	local rebirths = s.Rebirths or 0
	local cost = s.RebirthCost or Config.Game.RebirthBaseCost
	local cash = s.Cash or 0
	local step = Config.Game.RebirthMultiplierStep
	nowMult.Text = "x" .. trim(1 + rebirths * step)
	nextMult.Text = "x" .. trim(1 + (rebirths + 1) * step)
	perkLabel.Text = if rebirths < Config.Rebirth.BonusCap then "INCOME FOREVER  +  more speed, more Fame, bigger aura" else "INCOME FOREVER"
	local ready = cash >= cost
	local p = if cost > 0 then math.clamp(cash / cost, 0, 1) else 1
	Theme.Tween(barFill, 0.3, { Size = UDim2.fromScale(p, 1) })
	barText.Text = string.format("%s / %s", Theme.Money(math.min(cash, cost)), Theme.Money(cost))
	button.Text = if ready then "REBIRTH!" else Theme.Money(cost - cash) .. " TO GO"
	Theme.SetButtonColor(button, if ready then Theme.Colors.Pink else Theme.Colors.Grey)
	Theme.SetButtonEnabled(button, ready)
end

function RebirthPanel.Init(c: any)
	ctx = c
	panel = Theme.Panel(ctx.Gui, { Title = "♻️ REBIRTH", Color = Theme.Colors.Pink, Width = 700, Height = 520 })
	ctx.RegisterPanel("Rebirth", panel)

	-- x1  >  x1.5
	local hero = Theme.new("Frame", { Size = UDim2.new(1, 0, 0, 124), Parent = panel.Content })
	Theme.Corner(hero, 20)
	Theme.Stroke(hero, GOLD, 3)
	Theme.Gradient(hero, Color3.fromRGB(150, 60, 210), Color3.fromRGB(84, 30, 140), 90)
	nowMult = title(hero, "x1", 48, Theme.Colors.SubText, UDim2.new(0, 0, 0, 32), UDim2.new(0.4, 0, 0, 58))
	title(hero, "NOW", 18, Theme.Colors.SubText, UDim2.new(0, 0, 0, 9), UDim2.new(0.4, 0, 0, 20))
	title(hero, ">", 54, Theme.Colors.White, UDim2.new(0.4, 0, 0, 32), UDim2.new(0.2, 0, 0, 58))
	nextMult = title(hero, "x2", 64, GOLD, UDim2.new(0.6, 0, 0, 30), UDim2.new(0.4, 0, 0, 62))
	title(hero, "AFTER REBIRTH", 18, GOLD, UDim2.new(0.6, 0, 0, 9), UDim2.new(0.4, 0, 0, 20))
	perkLabel = title(hero, "INCOME FOREVER", 20, nil, UDim2.new(0, 10, 0, 94), UDim2.new(1, -20, 0, 26))

	column(0, "YOU KEEP", Theme.Colors.Green, { "🎒 All influencers + Battle Pass", "📖 Index, cars and weapons", "🌌 Every island, open forever", "🏆 Trophies" })
	column(0.5, "STARTS OVER", Theme.Colors.Orange, { "💵 Cash", "🏠 Base upgrades", "🌟 Fame" })

	local track = Theme.new("Frame", {
		BackgroundColor3 = Theme.Ink,
		Position = UDim2.fromOffset(4, 290),
		Size = UDim2.new(1, -8, 0, 30),
		ClipsDescendants = true,
		Parent = panel.Content,
	})
	Theme.Corner(track, 17)
	barFill = Theme.new("Frame", { Size = UDim2.fromScale(0, 1), Parent = track })
	Theme.Corner(barFill, 17)
	Theme.Gradient(barFill, Color3.fromRGB(255, 226, 90), Color3.fromRGB(240, 150, 20), 90)
	barText = title(track, "", 20, nil, UDim2.fromOffset(0, 1), UDim2.fromScale(1, 1))
	barText.ZIndex = 3

	button = Theme.Button({
		Text = "REBIRTH!",
		Color = Theme.Colors.Pink,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.fromOffset(360, 68),
		TextSize = 34,
		Radius = 20,
		Parent = panel.Content,
		Callback = function()
			panel:Close()
			ctx.Fire("Rebirth")
		end,
	})

	table.insert(panel.OnOpen, refresh)
	ctx.SnapshotChanged:Connect(refresh)
end

return RebirthPanel
