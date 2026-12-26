-- Music system (owner: Beethoven / music thread). Soundtrack only – SFX live elsewhere.
-- Context-based playlists with crossfade: Chase > Drive > Concert > Base > City (see Shared.MusicConfig).
-- Small 🎵 widget in the top-right: now playing, volume -/+, mute, skip.
-- Self-contained LocalScript: no server code, no changes to other UI modules.
-- Other scripts can read/control it through SoundService.Music (SoundGroup) attributes:
--   Muted (bool), UserVolume (0..1). Setting them from another LocalScript works too.
-- Car radio: in a car with the attribute `Radio` the Drive context plays that station (Shared/Radio + MusicConfig.Radio),
--   the same second of the same track for everybody. OnAir (string | nil, set here) = station that can be heard now,
--   RadioTalk (bool, set by UI/Radio) = a DJ is talking, the music goes down.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local MusicConfig = require(Shared:WaitForChild("MusicConfig"))
local Radio = require(Shared:WaitForChild("Radio"))
local Remotes = require(Shared:WaitForChild("Remotes"))

----------------------------------------------------------------------
-- Sound group (volume = user volume * mute * duck)
----------------------------------------------------------------------
local group = SoundService:FindFirstChild("Music") :: SoundGroup?
if not group then
	local g = Instance.new("SoundGroup")
	g.Name = "Music"
	g.Parent = SoundService
	group = g
end
local musicGroup = group :: SoundGroup
if musicGroup:GetAttribute("UserVolume") == nil then
	musicGroup:SetAttribute("UserVolume", MusicConfig.MasterVolume)
end
if musicGroup:GetAttribute("Muted") == nil then
	musicGroup:SetAttribute("Muted", false)
end

local muffle = Instance.new("EqualizerSoundEffect")
muffle.Name = "KnockMuffle"
muffle.LowGain = 2
muffle.MidGain = -12
muffle.HighGain = -40
muffle.Enabled = false
muffle.Parent = musicGroup

local duckMult = 1
local function applyVolume()
	local muted = musicGroup:GetAttribute("Muted") == true
	local vol = tonumber(musicGroup:GetAttribute("UserVolume")) or MusicConfig.MasterVolume
	vol = math.clamp(vol, 0, 1)
	if musicGroup:GetAttribute("RadioTalk") == true then
		vol *= MusicConfig.RadioTalkDuck
	end
	TweenService:Create(musicGroup, TweenInfo.new(0.4), { Volume = if muted then 0 else vol * duckMult }):Play()
end

----------------------------------------------------------------------
-- Track state per context (shuffled order, resume position)
----------------------------------------------------------------------
type Track = MusicConfig.Track
type CtxState = { Order: { Track }, Index: number, ResumeId: number?, ResumeAt: number }

local badIds: { [number]: boolean } = {}
local states: { [string]: CtxState } = {}

local function shuffled(list: { Track }): { Track }
	local out = table.clone(list)
	for i = #out, 2, -1 do
		local j = math.random(1, i)
		out[i], out[j] = out[j], out[i]
	end
	return out
end

local function stateFor(ctxName: string): CtxState
	local s = states[ctxName]
	if not s then
		s = { Order = shuffled(MusicConfig.Playlists[ctxName] or {}), Index = 0, ResumeId = nil, ResumeAt = 0 }
		states[ctxName] = s
	end
	return s
end

----------------------------------------------------------------------
-- Playback
----------------------------------------------------------------------
local currentSound: Sound? = nil
local currentTrack: Track? = nil
local currentCtx: string? = nil
local playToken = 0 -- bumps on every switch so stale loads/Ended handlers are ignored

local onTrackStarted: (Track) -> () = function() end

local function fadeOutAndDestroy(s: Sound)
	local tw = TweenService:Create(s, TweenInfo.new(MusicConfig.CrossfadeTime), { Volume = 0 })
	tw.Completed:Once(function()
		s:Destroy()
	end)
	tw:Play()
end

local function waitLoaded(s: Sound): boolean
	if s.IsLoaded then
		return true
	end
	local done = false
	local conn = s.Loaded:Connect(function()
		done = true
	end)
	local t0 = os.clock()
	while not done and not s.IsLoaded and os.clock() - t0 < MusicConfig.LoadTimeout do
		task.wait(0.1)
	end
	conn:Disconnect()
	return s.IsLoaded
end

local playNext: (ctxName: string, resume: boolean) -> ()

-- radio = a station: loops, at its own speed, and jumps to the second that is on the air once it has loaded
local function startTrack(ctxName: string, track: Track, startAt: number, radio: { Speed: number, Elapsed: () -> number }?): boolean
	playToken += 1
	local token = playToken
	local s = Instance.new("Sound")
	s.Name = "Music_" .. ctxName
	s.SoundId = "rbxassetid://" .. tostring(track.Id)
	s.SoundGroup = musicGroup
	s.Volume = 0
	s.Looped = radio ~= nil
	s.PlaybackSpeed = if radio then radio.Speed else 1
	s.Parent = SoundService
	if not waitLoaded(s) then
		warn("[Music] track failed to load, skipping:", track.Id, track.Title)
		badIds[track.Id] = true
		s:Destroy()
		return false
	end
	if token ~= playToken then
		s:Destroy() -- something else started meanwhile
		return true
	end
	if radio then
		if s.TimeLength > 0 then
			s.TimePosition = radio.Elapsed() * radio.Speed % s.TimeLength
		end
	elseif startAt > 0 and startAt < s.TimeLength - 3 then
		s.TimePosition = startAt
	end
	local old = currentSound
	currentSound = s
	currentTrack = track
	s:Play()
	TweenService:Create(s, TweenInfo.new(MusicConfig.CrossfadeTime), { Volume = track.Volume or 0.8 }):Play()
	if old then
		fadeOutAndDestroy(old)
	end
	s.Ended:Once(function()
		if token == playToken and currentCtx == ctxName then
			stateFor(ctxName).ResumeId = nil
			playNext(ctxName, false)
		end
	end)
	task.spawn(onTrackStarted, track)
	return true
end

playNext = function(ctxName: string, resume: boolean)
	local st = stateFor(ctxName)
	local n = #st.Order
	if n == 0 then
		return
	end
	-- resume the track we left this context on
	if resume and st.ResumeId then
		for i, tr in st.Order do
			if tr.Id == st.ResumeId and not badIds[tr.Id] then
				st.Index = i
				if startTrack(ctxName, tr, st.ResumeAt) then
					return
				end
				break
			end
		end
	end
	for _ = 1, n do
		st.Index += 1
		if st.Index > n then
			st.Order = shuffled(MusicConfig.Playlists[ctxName] or {})
			st.Index = 1
		end
		local tr = st.Order[st.Index]
		if tr and not badIds[tr.Id] then
			if currentCtx ~= ctxName then
				return -- context changed while we were loading
			end
			if startTrack(ctxName, tr, 0) then
				return
			end
		end
	end
	warn("[Music] no playable tracks in playlist:", ctxName)
end

-- Concert: the server picks the track and everybody near the stage hears the same second of it
local concert: Configuration? = nil
task.spawn(function()
	concert = ReplicatedStorage:WaitForChild("ConcertState", 60) :: Configuration?
end)

local function playConcert()
	local list = MusicConfig.Playlists.Concert
	local track = list[tonumber(concert and concert:GetAttribute("Track")) or 1] or list[1]
	local from = tonumber(concert and concert:GetAttribute("StartAt")) or 0
	if badIds[track.Id] or not startTrack("Concert", track, math.max(0, workspace:GetServerTimeNow() - from)) then
		playNext("Concert", false)
	end
end

-- Car radio: context "Radio:<station id>"
local RADIO, RADIO_OFF = "Radio:", "RadioOff"
local radioSlot = 0

local function stationOf(ctxName: string?): string?
	return if ctxName and string.sub(ctxName, 1, #RADIO) == RADIO then string.sub(ctxName, #RADIO + 1) else nil
end

local function playRadio(ctxName: string)
	local id = stationOf(ctxName) :: string
	local def = MusicConfig.Radio[id]
	local n = #def.Tracks
	radioSlot = Radio.SlotOf(id, workspace:GetServerTimeNow())
	local index = Radio.TrackAt(id, workspace:GetServerTimeNow(), n)
	for i = 0, n - 1 do
		if currentCtx ~= ctxName then
			return -- somebody turned the knob while we were loading
		end
		local track = def.Tracks[(index - 1 + i) % n + 1]
		if not badIds[track.Id] and startTrack(ctxName, track, 0, { Speed = def.Speed, Elapsed = function()
			local _, elapsed = Radio.TrackAt(id, workspace:GetServerTimeNow(), n)
			return elapsed
		end }) then
			return
		end
	end
	warn("[Music] no playable tracks on the radio:", id)
end

local function stopMusic()
	playToken += 1
	if currentSound then
		fadeOutAndDestroy(currentSound)
	end
	currentSound, currentTrack = nil, nil
end

local function switchContext(ctxName: string)
	if currentCtx == ctxName then
		return
	end
	-- remember where we were (a station goes on without us)
	if currentCtx and currentSound and currentTrack and not stationOf(currentCtx) then
		local st = stateFor(currentCtx)
		st.ResumeId = currentTrack.Id
		st.ResumeAt = currentSound.TimePosition
	end
	currentCtx = ctxName
	musicGroup:SetAttribute("OnAir", stationOf(ctxName))
	if ctxName == RADIO_OFF then
		stopMusic()
	elseif stationOf(ctxName) then
		task.spawn(playRadio, ctxName)
	elseif ctxName == "Concert" then
		task.spawn(playConcert)
	else
		task.spawn(playNext, ctxName, true)
	end
end

local function skip()
	if stationOf(currentCtx) or currentCtx == RADIO_OFF then
		Remotes.Event("RadioTune"):FireServer(Radio.Next(stationOf(currentCtx) or Radio.Off)) -- can't skip a broadcast
	elseif currentCtx then
		stateFor(currentCtx).ResumeId = nil
		task.spawn(playNext, currentCtx, false)
	end
end

----------------------------------------------------------------------
-- Context detection
----------------------------------------------------------------------
local chaseUntil = 0

local function isInOwnPlot(pos: Vector3): boolean
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return false
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == player.UserId then
			local base = plot:FindFirstChild("Base")
			if base and base:IsA("BasePart") then
				local lp = base.CFrame:PointToObjectSpace(pos)
				return math.abs(lp.X) <= base.Size.X / 2 + 4 and math.abs(lp.Z) <= base.Size.Z / 2 + 4
			end
		end
	end
	return false
end

local function detectContext(): string
	if player:GetAttribute("CarryingInfluencer") ~= nil or os.clock() < chaseUntil then
		return "Chase"
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local car = seat and seat:FindFirstAncestorOfClass("Model")
	local station = car and car:GetAttribute("Radio")
	if station == Radio.Off then
		return RADIO_OFF
	elseif Radio.Get(station) and MusicConfig.Radio[station] then
		return RADIO .. station
	end
	if seat and seat:IsA("VehicleSeat") then
		return "Drive"
	end
	if player:GetAttribute("AtConcert") and concert and concert:GetAttribute("Phase") == "Show" then
		return "Concert"
	end
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and isInOwnPlot(root.Position) then
		return "Base"
	end
	return "City"
end

----------------------------------------------------------------------
-- Remotes: crate duck, knock muffle, steal alert -> chase
----------------------------------------------------------------------
local duckToken = 0
task.spawn(function()
	local ok, ev = pcall(Remotes.Event, "CrateOpened")
	if ok and ev then
		ev.OnClientEvent:Connect(function(_, result)
			if type(result) == "table" and result.Gacha then
				return -- the music plays on through the crate scene
			end
			duckToken += 1
			local my = duckToken
			duckMult = MusicConfig.CrateDuck
			applyVolume()
			task.delay(MusicConfig.CrateDuckTime, function()
				if my == duckToken then
					duckMult = 1
					applyVolume()
				end
			end)
		end)
	end
end)

local muffleToken = 0
task.spawn(function()
	local ok, ev = pcall(Remotes.Event, "Knocked")
	if ok and ev then
		ev.OnClientEvent:Connect(function(seconds)
			muffleToken += 1
			local my = muffleToken
			muffle.Enabled = true
			task.delay(if type(seconds) == "number" then seconds else 3, function()
				if my == muffleToken then
					muffle.Enabled = false
				end
			end)
		end)
	end
end)

task.spawn(function()
	local ok, ev = pcall(Remotes.Event, "StealAlert")
	if ok and ev then
		ev.OnClientEvent:Connect(function()
			chaseUntil = os.clock() + MusicConfig.ChaseAlertTime
		end)
	end
end)

----------------------------------------------------------------------
-- UI widget
----------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "MusicUI"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 6
gui.Parent = player:WaitForChild("PlayerGui")

local ACCENT = Color3.fromRGB(255, 70, 200)
local DARK = Color3.fromRGB(20, 20, 32)

local function corner(p: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = p
end
local function stroke(p: Instance, color: Color3)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = p
end
local function textButton(parent: Instance, text: string, size: UDim2, pos: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = Color3.fromRGB(45, 45, 70)
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.FredokaOne
	b.TextScaled = true
	b.Text = text
	b.AutoButtonColor = true
	b.Parent = parent
	corner(b, 10)
	return b
end

local toggleBtn = textButton(gui, "🎵", UDim2.fromOffset(44, 44), UDim2.new(1, -12, 0, 8))
toggleBtn.Name = "MusicButton"
toggleBtn.AnchorPoint = Vector2.new(1, 0)
toggleBtn.BackgroundColor3 = DARK
toggleBtn.BackgroundTransparency = 0.15
stroke(toggleBtn, ACCENT)
local pad = Instance.new("UIPadding")
pad.PaddingTop = UDim.new(0, 6)
pad.PaddingBottom = UDim.new(0, 6)
pad.Parent = toggleBtn

-- now-playing toast (left of the button)
local toast = Instance.new("TextLabel")
toast.AnchorPoint = Vector2.new(1, 0)
toast.Position = UDim2.new(1, -64, 0, 12)
toast.Size = UDim2.fromOffset(260, 36)
toast.BackgroundColor3 = DARK
toast.BackgroundTransparency = 1
toast.TextTransparency = 1
toast.TextColor3 = Color3.new(1, 1, 1)
toast.Font = Enum.Font.GothamBold
toast.TextSize = 15
toast.TextTruncate = Enum.TextTruncate.AtEnd
toast.Text = ""
toast.Parent = gui
corner(toast, 10)
local toastStroke = Instance.new("UIStroke")
toastStroke.Color = ACCENT
toastStroke.Transparency = 1
toastStroke.Parent = toast

-- panel
local panel = Instance.new("Frame")
panel.Name = "MusicPanel"
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.new(1, -12, 0, 58)
panel.Size = UDim2.fromOffset(250, 148)
panel.BackgroundColor3 = DARK
panel.BackgroundTransparency = 0.1
panel.Visible = false
panel.Parent = gui
corner(panel, 14)
stroke(panel, ACCENT)

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(12, 8)
title.Size = UDim2.new(1, -24, 0, 18)
title.Font = Enum.Font.FredokaOne
title.TextSize = 16
title.TextColor3 = ACCENT
title.TextXAlignment = Enum.TextXAlignment.Left
title.Text = "NOW PLAYING"
title.Parent = panel

local nowLabel = Instance.new("TextLabel")
nowLabel.BackgroundTransparency = 1
nowLabel.Position = UDim2.fromOffset(12, 28)
nowLabel.Size = UDim2.new(1, -24, 0, 34)
nowLabel.Font = Enum.Font.GothamBold
nowLabel.TextSize = 14
nowLabel.TextWrapped = true
nowLabel.TextColor3 = Color3.new(1, 1, 1)
nowLabel.TextXAlignment = Enum.TextXAlignment.Left
nowLabel.TextYAlignment = Enum.TextYAlignment.Top
nowLabel.Text = "-"
nowLabel.Parent = panel

local volDown = textButton(panel, "−", UDim2.fromOffset(44, 36), UDim2.fromOffset(12, 68))
local volBarBg = Instance.new("Frame")
volBarBg.Position = UDim2.fromOffset(62, 82)
volBarBg.Size = UDim2.new(1, -124, 0, 8)
volBarBg.BackgroundColor3 = Color3.fromRGB(60, 60, 80)
volBarBg.Parent = panel
corner(volBarBg, 4)
local volBar = Instance.new("Frame")
volBar.Size = UDim2.fromScale(0.5, 1)
volBar.BackgroundColor3 = ACCENT
volBar.Parent = volBarBg
corner(volBar, 4)
local volUp = textButton(panel, "+", UDim2.fromOffset(44, 36), UDim2.new(1, -56, 0, 68))

local muteBtn = textButton(panel, "MUTE", UDim2.new(0.5, -16, 0, 34), UDim2.fromOffset(12, 108))
local skipBtn = textButton(panel, "SKIP ⏭", UDim2.new(0.5, -16, 0, 34), UDim2.new(0.5, 4, 0, 108))

local function refreshUI()
	local muted = musicGroup:GetAttribute("Muted") == true
	local vol = math.clamp(tonumber(musicGroup:GetAttribute("UserVolume")) or MusicConfig.MasterVolume, 0, 1)
	toggleBtn.Text = if muted then "🔇" else "🎵"
	muteBtn.Text = if muted then "UNMUTE" else "MUTE"
	muteBtn.BackgroundColor3 = if muted then ACCENT else Color3.fromRGB(45, 45, 70)
	volBar.Size = UDim2.fromScale(vol, 1)
	local station = Radio.Get(stationOf(currentCtx))
	title.Text = if station then station.Name .. " " .. station.Freq else "NOW PLAYING"
	skipBtn.Text = if station or currentCtx == RADIO_OFF then "NEXT 📻" else "SKIP ⏭"
	if currentCtx == RADIO_OFF then
		nowLabel.Text = "The car radio is off"
	elseif currentTrack then
		nowLabel.Text = currentTrack.Title .. (if currentTrack.Artist then " — " .. currentTrack.Artist else "")
	end
end

local toastToken = 0
onTrackStarted = function(track: Track)
	refreshUI()
	if musicGroup:GetAttribute("Muted") == true or panel.Visible then
		return
	end
	toastToken += 1
	local my = toastToken
	toast.Text = "🎵 " .. track.Title
	local inInfo = TweenInfo.new(0.3)
	TweenService:Create(toast, inInfo, { BackgroundTransparency = 0.15, TextTransparency = 0 }):Play()
	TweenService:Create(toastStroke, inInfo, { Transparency = 0 }):Play()
	task.delay(4, function()
		if my ~= toastToken then
			return
		end
		local outInfo = TweenInfo.new(0.6)
		TweenService:Create(toast, outInfo, { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		TweenService:Create(toastStroke, outInfo, { Transparency = 1 }):Play()
	end)
end

local function changeVolume(delta: number)
	local vol = tonumber(musicGroup:GetAttribute("UserVolume")) or MusicConfig.MasterVolume
	vol = math.clamp(math.floor((vol + delta) * 10 + 0.5) / 10, 0, 1)
	musicGroup:SetAttribute("UserVolume", vol)
	if vol > 0 and musicGroup:GetAttribute("Muted") == true then
		musicGroup:SetAttribute("Muted", false)
	end
end

toggleBtn.Activated:Connect(function()
	panel.Visible = not panel.Visible
	refreshUI()
end)
muteBtn.Activated:Connect(function()
	musicGroup:SetAttribute("Muted", not (musicGroup:GetAttribute("Muted") == true))
end)
skipBtn.Activated:Connect(skip)
volDown.Activated:Connect(function()
	changeVolume(-0.1)
end)
volUp.Activated:Connect(function()
	changeVolume(0.1)
end)

musicGroup:GetAttributeChangedSignal("Muted"):Connect(function()
	applyVolume()
	refreshUI()
end)
musicGroup:GetAttributeChangedSignal("RadioTalk"):Connect(applyVolume)
musicGroup:GetAttributeChangedSignal("OnAir"):Connect(refreshUI)
musicGroup:GetAttributeChangedSignal("UserVolume"):Connect(function()
	applyVolume()
	refreshUI()
end)

----------------------------------------------------------------------
-- Main loop: debounce context changes so the music doesn't flicker
----------------------------------------------------------------------
applyVolume()
refreshUI()

local pendingCtx: string? = nil
local pendingSince = 0
local acc = 0
RunService.Heartbeat:Connect(function(dt)
	acc += dt
	if acc < 0.5 then
		return
	end
	acc = 0
	local want = detectContext()
	if currentCtx == nil then
		switchContext(want)
		return
	end
	if want == currentCtx then
		pendingCtx = nil
		local id = stationOf(want)
		if id and Radio.SlotOf(id, workspace:GetServerTimeNow()) ~= radioSlot then
			task.spawn(playRadio, want) -- the next track of the station
		end
		return
	end
	if pendingCtx ~= want then
		pendingCtx = want
		pendingSince = os.clock()
	end
	-- chase, the first note of a concert and the knob of the radio kick in immediately, everything else waits a moment
	local knob = (stationOf(want) or want == RADIO_OFF) and (stationOf(currentCtx) or currentCtx == RADIO_OFF)
	if want == "Chase" or want == "Concert" or knob or os.clock() - pendingSince >= MusicConfig.ContextHold then
		pendingCtx = nil
		switchContext(want)
	end
end)
