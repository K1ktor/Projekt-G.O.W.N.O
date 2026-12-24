-- LiveEvent: chip in the StatusRow for the event running on all servers (LiveEventService): countdown to the start,
-- then the time left. Tap = what the event does.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
local Theme = require(script.Parent.Theme)

local LiveEvent = {}

local function current(): any
	local id = Workspace:GetAttribute("LiveEventId")
	for _, def in Config.LiveEvents.List do
		if def.Id == id then
			return def
		end
	end
	return nil
end

function LiveEvent.Init(ctx: any)
	local chip: TextButton = Theme.new("TextButton", {
		Name = "LiveEventChip",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = Theme.Colors.Dark,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = -1, -- before the next-event pill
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
	chip.Activated:Connect(function()
		local def = current()
		if def then
			Theme.PlaySound("Click", 0.4)
			ctx.Toast(string.format("%s %s: %s", def.Emoji, def.Name, def.Desc), def.Color)
		end
	end)

	local function refresh()
		local def = current()
		local now = Theme.Now()
		local startAt = Workspace:GetAttribute("LiveEventStartAt") or 0
		local left = (Workspace:GetAttribute("LiveEventEndAt") or 0) - now
		chip.Visible = def ~= nil and left > 0
		if chip.Visible then
			chip.BackgroundColor3 = Theme.Darken(def.Color, 0.45)
			stroke.Color = def.Color
			label.Text = if now < startAt
				then string.format("%s %s in %s", def.Emoji, def.Name, Theme.Time(startAt - now))
				else string.format("%s LIVE: %s  %s", def.Emoji, def.Name, Theme.Time(left))
		end
	end
	Workspace:GetAttributeChangedSignal("LiveEventId"):Connect(refresh)
	task.spawn(function()
		while true do
			refresh()
			task.wait(0.5)
		end
	end)
end

return LiveEvent
