-- Settings panel: Music and Sound effects on/off.
-- Music: SoundService.Music attributes Muted/UserVolume (owned by the music script).
-- SFX: SoundService.SFX SoundGroup volume (set locally on this client).
local Theme = require(script.Parent.Theme)

local Settings = {}

local ctx: any
local musicOn = true
local sfxOn = true

local function applyMusic()
	local g = Theme.SoundGroup("Music")
	g:SetAttribute("Muted", not musicOn)
end

local function applySfx()
	local g = Theme.SoundGroup("SFX")
	if g:GetAttribute("DefaultVolume") == nil then
		g:SetAttribute("DefaultVolume", g.Volume)
	end
	g.Volume = if sfxOn then (g:GetAttribute("DefaultVolume") or 0.5) else 0
end

local function toggleRow(parent: Instance, order: number, title: string, get: () -> boolean, set: (boolean) -> ())
	local row = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 72),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 14)
	Theme.Stroke(row, Theme.Colors.Dark, 3)
	Theme.Label({ Text = title, TextSize = 26, TextStrokeTransparency = 0, TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(20, 0), Size = UDim2.new(1, -200, 1, 0), Parent = row })
	local btn
	btn = Theme.Button({
		Text = "",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(140, 50),
		TextSize = 22,
		Parent = row,
		Callback = function()
			set(not get())
			btn.Text = if get() then "ON" else "OFF"
			Theme.SetButtonColor(btn, if get() then Theme.Colors.Green else Theme.Colors.Grey)
		end,
	})
	btn.Text = if get() then "ON" else "OFF"
	Theme.SetButtonColor(btn, if get() then Theme.Colors.Green else Theme.Colors.Grey)
end

function Settings.Init(c: any)
	ctx = c
	local panel = Theme.Panel(ctx.Gui, { Title = "⚙️ SETTINGS", Color = Theme.Colors.Grey, Width = 560, Height = 300 })
	ctx.RegisterPanel("Settings", panel)
	Theme.List(panel.Content, 12)
	toggleRow(panel.Content, 1, "🎵 Music", function()
		return musicOn
	end, function(v)
		musicOn = v
		applyMusic()
	end)
	toggleRow(panel.Content, 2, "🔊 Sound effects", function()
		return sfxOn
	end, function(v)
		sfxOn = v
		applySfx()
	end)
end

return Settings
