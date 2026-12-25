-- Settings panel: Music and Sound Effects on/off + volume controls + DataService persistence.
-- Music: SoundService.Music attributes Muted/UserVolume (owned by Music.client.luau; never write .Volume directly).
-- SFX: SoundService.SFX attributes Muted/UserVolume AND .Volume = if muted then 0 else volume.
local Keys = require(script.Parent.Keys)
local Theme = require(script.Parent.Theme)

local Settings = {}

local VOL_STEP = 0.1

local ctx: any
local musicOn = true
local sfxOn = true
local musicVol = 0.5
local sfxVol = 1
local hydrated = false
local effects = "Full" -- "Full" | "Low" | "Off" (UI/Juice dopamine effects)
local applyingMusic = false
local refreshFns: { () -> () } = {}

local function clampVol(v: number): number
	if v ~= v then
		return 1
	end
	return math.clamp(v, 0, 1)
end

local function snapStep(v: number): number
	return math.clamp(math.floor(v * 10 + 0.5) / 10, 0, 1)
end

local function applyMusic()
	applyingMusic = true
	local g = Theme.SoundGroup("Music")
	g:SetAttribute("Muted", not musicOn)
	g:SetAttribute("UserVolume", musicVol)
	applyingMusic = false
end

local function applySfx()
	local g = Theme.SoundGroup("SFX")
	local muted = not sfxOn
	g:SetAttribute("Muted", muted)
	g:SetAttribute("UserVolume", sfxVol)
	g.Volume = if muted then 0 else sfxVol
end

local function refreshUI()
	for _, fn in refreshFns do
		fn()
	end
end

local saveToken = 0
local lastSaveAt = 0

local function fireSettings()
	lastSaveAt = os.clock()
	ctx.Fire("SaveSettings", {
		MusicMuted = not musicOn,
		SfxMuted = not sfxOn,
		MusicVolume = musicVol,
		SfxVolume = sfxVol,
		Effects = effects,
	})
end

local function saveSettings()
	hydrated = true
	saveToken += 1
	local token = saveToken
	local elapsed = os.clock() - lastSaveAt
	if elapsed >= 0.55 then
		fireSettings()
	else
		task.delay(0.55 - elapsed, function()
			if saveToken ~= token then
				return
			end
			fireSettings()
		end)
	end
end

local function hydrateFromSnapshot(s: any)
	if hydrated or type(s) ~= "table" or type(s.Settings) ~= "table" then
		return
	end
	hydrated = true
	local st = s.Settings
	if type(st.MusicMuted) == "boolean" then
		musicOn = not st.MusicMuted
	end
	if type(st.SfxMuted) == "boolean" then
		sfxOn = not st.SfxMuted
	end
	if type(st.MusicVolume) == "number" then
		musicVol = clampVol(st.MusicVolume)
	end
	if type(st.SfxVolume) == "number" then
		sfxVol = clampVol(st.SfxVolume)
	end
	if st.Effects == "Full" or st.Effects == "Low" or st.Effects == "Off" then
		effects = st.Effects
	end
	applyMusic()
	applySfx()
	if ctx.Juice then
		ctx.Juice.SetQuality(effects)
	end
	refreshUI()
end

-- Effects row: one button cycling Full -> Low -> Off (numbers, coins, banners, particles)
local EFFECT_ORDER = { "Full", "Low", "Off" }
local EFFECT_COLOR = { Full = Theme.Colors.Green, Low = Theme.Colors.Orange, Off = Theme.Colors.Grey }
local EFFECT_HINT = {
	Full = "All the juice: numbers, coins, banners, particles",
	Low = "Fewer particles & pops (weak devices)",
	Off = "No pop-up effects (sounds stay)",
}
local function effectsRow(parent: Instance, order: number)
	local row = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 96),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 16)
	Theme.Stroke(row, Theme.Colors.Dark, 3)
	Theme.Label({
		Text = "✨ Effects",
		TextSize = 25,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(18, 8),
		Size = UDim2.new(1, -190, 0, 40),
		Parent = row,
	})
	local hint = Theme.Label({
		Text = "",
		TextSize = 15,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(18, 50),
		Size = UDim2.new(1, -190, 0, 36),
		Parent = row,
	})
	local btn: TextButton
	local function update()
		btn.Text = string.upper(effects)
		Theme.SetButtonColor(btn, EFFECT_COLOR[effects] or Theme.Colors.Green)
		hint.Text = EFFECT_HINT[effects] or ""
	end
	btn = Theme.Button({
		Text = "FULL",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(150, 56),
		TextSize = 24,
		Parent = row,
		Callback = function()
			local i = table.find(EFFECT_ORDER, effects) or 1
			effects = EFFECT_ORDER[i % #EFFECT_ORDER + 1]
			if ctx.Juice then
				ctx.Juice.SetQuality(effects)
			end
			update()
			saveSettings()
		end,
	})
	table.insert(refreshFns, update)
	update()
end

local function audioRow(
	parent: Instance,
	order: number,
	title: string,
	accent: Color3,
	getOn: () -> boolean,
	setOn: (boolean) -> (),
	getVol: () -> number,
	setVol: (number) -> ()
)
	local row = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 136),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 16)
	Theme.Stroke(row, Theme.Colors.Dark, 3)

	Theme.Label({
		Text = title,
		TextSize = 25,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(18, 10),
		Size = UDim2.new(1, -160, 0, 44),
		Parent = row,
	})

	local toggleBtn: TextButton
	local fill: Frame
	local pctLabel: TextLabel

	local function updateRow()
		local on = getOn()
		local vol = clampVol(getVol())
		toggleBtn.Text = if on then "ON" else "OFF"
		Theme.SetButtonColor(toggleBtn, if on then Theme.Colors.Green else Theme.Colors.Grey)
		fill.Size = UDim2.fromScale(vol, 1)
		fill.BackgroundColor3 = if on then accent else Theme.Colors.Grey
		pctLabel.Text = string.format("%d%%", math.floor(vol * 100 + 0.5))
		pctLabel.TextColor3 = if on then Theme.Colors.White else Theme.Colors.SubText
	end

	toggleBtn = Theme.Button({
		Text = "ON",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 10),
		Size = UDim2.fromOffset(124, 46),
		TextSize = 22,
		Parent = row,
		Callback = function()
			setOn(not getOn())
			updateRow()
			saveSettings()
		end,
	})

	Theme.Label({
		Text = "Volume",
		TextSize = 18,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(18, 72),
		Size = UDim2.fromOffset(82, 44),
		Parent = row,
	})

	local function stepVol(delta: number)
		local oldOn = getOn()
		local oldVol = getVol()
		local nextVol = snapStep(oldVol + delta)
		local nextOn = oldOn
		if delta > 0 and nextVol > 0 and not oldOn then
			nextOn = true
		end
		if nextVol ~= oldVol or nextOn ~= oldOn then
			setVol(nextVol)
			if nextOn ~= oldOn then
				setOn(nextOn)
			end
			updateRow()
			saveSettings()
		end
	end

	Theme.Button({
		Text = "−",
		Color = Theme.Colors.BgLight,
		Position = UDim2.fromOffset(106, 72),
		Size = UDim2.fromOffset(48, 44),
		TextSize = 26,
		Radius = 12,
		Parent = row,
		Callback = function()
			stepVol(-VOL_STEP)
		end,
	})

	local track = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Dark,
		Position = UDim2.fromOffset(162, 76),
		Size = UDim2.new(1, -232, 0, 36),
		Parent = row,
	})
	Theme.Corner(track, 10)
	Theme.Stroke(track, Theme.Colors.BgLight, 2)

	local trackClip = Theme.new("Frame", {
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.fromScale(1, 1),
		Parent = track,
	})
	Theme.Corner(trackClip, 10)

	fill = Theme.new("Frame", {
		BackgroundColor3 = accent,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0.5, 1),
		Parent = trackClip,
	})
	Theme.Corner(fill, 10)

	pctLabel = Theme.Label({
		Text = "50%",
		TextSize = 18,
		TextStrokeTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		Parent = track,
	})

	Theme.Button({
		Text = "+",
		Color = Theme.Colors.BgLight,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 72),
		Size = UDim2.fromOffset(48, 44),
		TextSize = 26,
		Radius = 12,
		Parent = row,
		Callback = function()
			stepVol(VOL_STEP)
		end,
	})

	table.insert(refreshFns, updateRow)
	updateRow()
end

-- Codes row: TextBox + REDEEM button -> RemoteFunction RedeemCode (CodeService), result shown under the box.
local function codesRow(parent: Instance, order: number)
	local row = Theme.new("Frame", {
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 128),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 16)
	Theme.Stroke(row, Theme.Colors.Dark, 3)

	Theme.Label({
		Text = "🎁 Codes",
		TextSize = 25,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(18, 8),
		Size = UDim2.new(1, -36, 0, 36),
		Parent = row,
	})

	local box = Theme.new("TextBox", {
		BackgroundColor3 = Theme.Colors.BgLight,
		PlaceholderText = "Enter code...",
		PlaceholderColor3 = Theme.Colors.SubText,
		Text = "",
		ClearTextOnFocus = false,
		Font = Theme.FontBody,
		TextSize = 22,
		TextColor3 = Theme.Colors.White,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(18, 48),
		Size = UDim2.new(1, -196, 0, 44),
		Parent = row,
	}) :: TextBox
	Theme.Corner(box, 12)
	Theme.Stroke(box, Theme.Colors.Dark, 2)
	Theme.Padding(box, 10)

	local status = Theme.Label({
		Text = "",
		TextSize = 16,
		Font = Theme.FontBody,
		TextColor3 = Theme.Colors.SubText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(18, 96),
		Size = UDim2.new(1, -36, 0, 24),
		Parent = row,
	})

	local pending = false
	local btn: TextButton
	local function submit()
		local code = box.Text
		if pending or code:match("^%s*$") then
			return
		end
		pending = true
		Theme.SetButtonEnabled(btn, false)
		status.Text = "Checking..."
		status.TextColor3 = Theme.Colors.SubText
		task.spawn(function()
			local okCall, ok, msg = pcall(function()
				local rf = game:GetService("ReplicatedStorage"):WaitForChild("Remotes"):WaitForChild("RedeemCode", 10) :: RemoteFunction
				return rf:InvokeServer(code)
			end)
			if not okCall then
				ok, msg = false, "Couldn't reach the server, try again."
			end
			status.Text = if type(msg) == "string" then msg else (if ok then "Redeemed!" else "Invalid code.")
			status.TextColor3 = if ok then Theme.Colors.Cash else Theme.Colors.Red
			if ok then
				box.Text = ""
				Theme.PlaySound("Unlock")
			else
				Theme.PlaySound("Error")
			end
			pending = false
			Theme.SetButtonEnabled(btn, true)
		end)
	end

	btn = Theme.Button({
		Text = "REDEEM",
		Color = Theme.Colors.Green,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 48),
		Size = UDim2.fromOffset(150, 44),
		TextSize = 22,
		Parent = row,
		Callback = submit,
	})
	box.FocusLost:Connect(function(enter: boolean)
		if enter then
			submit()
		end
	end)
end

-- Controls: every key from UI/Keys, two columns (keyboard devices only)
local function controlsRow(parent: Instance, order: number)
	local shown = {}
	for _, e in Keys.List do
		if e.Does then
			table.insert(shown, e)
		end
	end
	local row = Theme.new("Frame", {
		Name = "Controls",
		BackgroundColor3 = Theme.Colors.Card,
		Size = UDim2.new(1, 0, 0, 58 + math.ceil(#shown / 2) * 38),
		LayoutOrder = order,
		Parent = parent,
	})
	Theme.Corner(row, 16)
	Theme.Stroke(row, Theme.Colors.Dark, 3)
	Theme.Label({
		Text = "🎮 Controls",
		TextSize = 25,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		Position = UDim2.fromOffset(18, 8),
		Size = UDim2.new(1, -36, 0, 36),
		Parent = row,
	})
	for i, e in shown do
		local x, y = (i - 1) % 2 * 0.5, 50 + (i - 1) // 2 * 38
		local cap = Theme.Label({
			Text = Keys.Label(e.Id),
			TextSize = 16,
			TextStrokeTransparency = 0,
			BackgroundTransparency = 0,
			BackgroundColor3 = Theme.Colors.BgLight,
			Position = UDim2.new(x, 18, 0, y),
			Size = UDim2.fromOffset(62, 30),
			Parent = row,
		})
		Theme.Corner(cap, 8)
		Theme.Label({
			Text = e.Does,
			TextSize = 17,
			Font = Theme.FontBody,
			TextXAlignment = Enum.TextXAlignment.Left,
			Position = UDim2.new(x, 90, 0, y),
			Size = UDim2.new(0.5, -98, 0, 30),
			Parent = row,
		})
	end
end

function Settings.Init(c: any)
	ctx = c

	local mg = Theme.SoundGroup("Music")
	musicOn = mg:GetAttribute("Muted") ~= true
	local mAttr = tonumber(mg:GetAttribute("UserVolume"))
	if mAttr and mAttr == mAttr then
		musicVol = clampVol(mAttr)
	end

	local sg = Theme.SoundGroup("SFX")
	sfxOn = sg:GetAttribute("Muted") ~= true
	local sAttr = tonumber(sg:GetAttribute("UserVolume"))
	if sAttr and sAttr == sAttr then
		sfxVol = clampVol(sAttr)
	else
		sfxVol = clampVol(sg.Volume)
	end

	local panel = Theme.Panel(ctx.Gui, { Title = "⚙️ SETTINGS", Color = Theme.Colors.Grey, Width = 560, Height = 640 })
	ctx.RegisterPanel("Settings", panel)
	-- scrolls on phones, where the four rows are taller than the screen
	local rows = Theme.Scroller(panel.Content)
	Theme.List(rows, 12)

	audioRow(
		rows,
		1,
		"🎵 Music",
		Theme.Colors.Pink,
		function()
			return musicOn
		end,
		function(v)
			musicOn = v
			applyMusic()
		end,
		function()
			return musicVol
		end,
		function(v)
			musicVol = clampVol(v)
			applyMusic()
		end
	)

	audioRow(
		rows,
		2,
		"🔊 Sound Effects",
		Theme.Colors.Cyan,
		function()
			return sfxOn
		end,
		function(v)
			sfxOn = v
			applySfx()
		end,
		function()
			return sfxVol
		end,
		function(v)
			sfxVol = clampVol(v)
			applySfx()
		end
	)

	effectsRow(rows, 3)
	codesRow(rows, 4)
	if not Theme.IsTouch() then
		controlsRow(rows, 5)
	end

	-- Keep UI synced if Music.client.luau top-right widget updates SoundService.Music attributes
	local function syncFromMusicGroup()
		if applyingMusic then
			return
		end
		local nextOn = mg:GetAttribute("Muted") ~= true
		local v = tonumber(mg:GetAttribute("UserVolume"))
		local nextVol = if v and v == v then clampVol(v) else musicVol
		local changed = nextOn ~= musicOn or math.abs(nextVol - musicVol) > 1e-4
		musicOn = nextOn
		musicVol = nextVol
		refreshUI()
		if hydrated and changed then
			saveSettings()
		end
	end
	mg:GetAttributeChangedSignal("Muted"):Connect(syncFromMusicGroup)
	mg:GetAttributeChangedSignal("UserVolume"):Connect(syncFromMusicGroup)

	table.insert(panel.OnOpen, refreshUI)
	ctx.SnapshotChanged:Connect(hydrateFromSnapshot)
	if ctx.Snapshot then
		hydrateFromSnapshot(ctx.Snapshot)
	end
end

return Settings
