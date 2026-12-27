-- Radio: the car radio of the driver (stations, texts, clock: Shared/Radio; the music itself: Music.client).
--   * Next() = one click of the knob (key R and the RADIO button of Speedometer.client)
--   * pill with the station over the speed, under it what the DJ says; Mount(stack) puts them there
--   * the DJ: a hello after tuning in, a joke or a commercial by the clock (the same for everybody on the station), news
--     of the server (ReplicatedStorage.RadioState) and remarks about the driving. A Roblox voice reads it out
--     (AudioTextToSpeech, volume and mute of the music); no voice (limit, old client) = only the text.
-- He is silent whenever the station can't be heard (OnAir of the Music group: loot, alarm) and in races, scenes, a
-- Domain Clash and for newcomers.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared:WaitForChild("Radio"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Keys = require(script.Parent.Keys)
local Theme = require(script.Parent.Theme)

local RadioUI = {}

local player = Players.LocalPlayer
local TICK = 0.1
local HELLO_AFTER = 1.4 -- s on a station before the DJ says hello (nobody talks while the knob is turned)
local REMARK_GAP = 14 -- s of music before a remark about the driving
local KIND_GAP = 75 -- s before the same kind of remark again
local NEWS_AGE = 40 -- s: older news stays untold
local LATE = 4 -- s: a joke by the clock that could not start in time is dropped
local VOICE_WAIT = 2.5 -- s for the voice to load, then only the text comes
local VOICE_MAX = 5 -- spoken lines a minute; Roblox gives a game about 6 a minute for every player
local KNOB_WAIT = 1 -- s the display trusts my click before it shows what the car says

local ctx: any
local pill: any, stationLabel: any, stroke: any, bubble: any, line: any -- set by Mount
local car: Model? = nil
local shown: string? = nil -- station on the display
local tunedAt = 0
local greeted = true
local clickAt, clicked = -math.huge, nil :: string?
local offUntil = 0

local talk = 0 -- number of the line now, a newer one makes the older stop
local talking = false
local talkEnds = 0
local spokeAt = -math.huge
local voice: any = nil -- AudioTextToSpeech, false = this client has none
local spoken: { number } = {}
local turns: { [string]: number } = {}
local kindAt: { [string]: number } = {}
local lastBreak = -1
local newsSeq = 0

-- what the car did, for the remarks
local lastSpeed = 0
local since: { [string]: number? } = {}
local wasFull, wasChased = false, false

local function musicGroup(): any
	return SoundService:FindFirstChild("Music")
end

local function turn(key: string): number
	turns[key] = (turns[key] or math.random(0, 50)) + 1
	return turns[key]
end

----------------------------------------------------------------------
-- The voice
----------------------------------------------------------------------
local function makeVoice(): any
	local ok, tts = pcall(function()
		local t = Instance.new("AudioTextToSpeech")
		t.Name = "RadioVoice"
		t.AutoLocalize = false -- the text on the display is English
		t.Parent = SoundService
		local out = Instance.new("AudioDeviceOutput")
		out.Name = "RadioSpeaker"
		out.Player = player
		out.Parent = SoundService
		local wire = Instance.new("Wire")
		wire.SourceInstance = t
		wire.TargetInstance = out
		wire.Parent = t
		return t
	end)
	return if ok then tts else false
end

local function volume(): number
	local group = musicGroup()
	if not group or group:GetAttribute("Muted") == true then
		return 0
	end
	return math.clamp((tonumber(group:GetAttribute("UserVolume")) or 0.5) * 1.8, 0, 1.8)
end

-- loads the line; true = it can be played
local function loadVoice(station: Data.Station, text: string): boolean
	if not Data.VoiceOn or volume() <= 0 then
		return false
	end
	local now = os.clock()
	while spoken[1] and now - spoken[1] > 60 do
		table.remove(spoken, 1)
	end
	if #spoken >= VOICE_MAX then
		return false
	end
	if voice == nil then
		voice = makeVoice()
	end
	if not voice then
		return false
	end
	table.insert(spoken, now)
	local done, good = false, false
	task.spawn(function()
		local ok, status = pcall(function()
			voice:Pause()
			voice.VoiceId = station.Voice.Id
			voice.Pitch = station.Voice.Pitch
			voice.Speed = station.Voice.Speed
			voice.Text = text
			voice.TimePosition = 0
			return voice:LoadAsync()
		end)
		good = ok and status == Enum.AssetFetchStatus.Success
		done = true
	end)
	while not done and os.clock() - now < VOICE_WAIT do
		task.wait(0.05)
	end
	return done and good
end

----------------------------------------------------------------------
-- Talking
----------------------------------------------------------------------
local function hush()
	talk += 1
	talking = false
	if voice then
		pcall(voice.Pause, voice)
	end
	if bubble then
		bubble.Visible = false
	end
	local group = musicGroup()
	if group then
		group:SetAttribute("RadioTalk", false)
	end
end

local function say(station: Data.Station, text: string, jingle: boolean)
	hush()
	local my = talk
	talking = true
	talkEnds = math.huge
	task.spawn(function()
		local loud = loadVoice(station, text)
		if my ~= talk then
			return -- the knob, a race or a robber was faster
		end
		local seconds = math.clamp(1.5 + #text / 13, 3.5, 9)
		if loud then
			pcall(function()
				voice.Volume = volume()
				voice:Play()
				if voice.TimeLength > 0 then
					seconds = math.min(voice.TimeLength + 0.4, 15)
				end
			end)
		end
		if jingle and volume() > 0 then
			Sounds.Play(station.Jingle)
		end
		line.Text = station.Host .. ": " .. text
		bubble.Visible = true
		local group = musicGroup()
		if group and loud then
			group:SetAttribute("RadioTalk", true)
		end
		talkEnds = os.clock() + seconds
	end)
end

----------------------------------------------------------------------
-- What to talk about
----------------------------------------------------------------------
local function held(kind: string, on: boolean, seconds: number): boolean
	if not on then
		since[kind] = nil
		return false
	end
	since[kind] = since[kind] or os.clock()
	return os.clock() - (since[kind] :: number) >= seconds
end

local function remarks(model: Model): string?
	local root = model.PrimaryPart
	local speed = if root then (root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude else 0
	local top = tonumber(model:GetAttribute("MaxSpeed")) or 100
	local stopped = lastSpeed - speed
	lastSpeed = speed

	local count, max = tonumber(model:GetAttribute("CrateTrunkCount")) or 0, tonumber(model:GetAttribute("CrateTrunkMax")) or 0
	local full = max > 0 and count >= max
	local filled = full and not wasFull
	wasFull = full
	local police = ReplicatedStorage:FindFirstChild("PoliceState")
	local chase = police and police:FindFirstChild(tostring(player.UserId))
	local chased = chase ~= nil and chase:GetAttribute("Phase") == "Chase"
	local begins = chased and not wasChased
	wasChased = chased

	-- all of them are counted, the first one wins
	local boost = held("Boost", (tonumber(model:GetAttribute("AbilityEndAt")) or 0) > Theme.Now(), 0.3)
	local drift = held("Drift", model:GetAttribute("Drifting") == true, 1)
	local fast = held("Fast", speed > top * 0.9, 5)
	local parked = held("Parked", speed < 2, 20)
	return if begins then "Police"
		elseif chased then nil -- the police radio is on the screen
		elseif stopped > 35 then "Crash"
		elseif filled then "Full"
		elseif boost then "Boost"
		elseif drift then "Drift"
		elseif fast then "Fast"
		elseif parked then "Parked"
		else nil
end

local function busy(): boolean
	local group = musicGroup()
	for _, name in { "ServerMomentCut", "CrateFakeDropCut" } do -- a scene has just cut the music
		local eq = group and group:FindFirstChild(name)
		if eq and eq.Enabled then
			return true
		end
	end
	return player:GetAttribute("InRace") ~= nil or player:GetAttribute("InDomainClash") == true or Keys.HudHidden()
		or (ctx.IsOpeningCrate ~= nil and ctx.IsOpeningCrate()) == true
end

local function news(): string?
	local state = ReplicatedStorage:FindFirstChild("RadioState")
	local seq = state and tonumber(state:GetAttribute("Seq")) or 0
	if not state or seq == newsSeq then
		return nil
	end
	newsSeq = seq
	local fact = state:GetAttribute("Fact")
	return if type(fact) == "string" and Theme.Now() - (tonumber(state:GetAttribute("FactAt")) or 0) < NEWS_AGE then fact else nil
end

local function host(station: Data.Station, model: Model)
	local now = os.clock()
	local id = station.Id
	local kind = remarks(model) -- keeps counting while he talks
	if talking and now > talkEnds then
		spokeAt = now
		hush()
	end
	if ctx.IsNewcomer() then
		return
	end
	if not greeted then
		if now - tunedAt > HELLO_AFTER then
			greeted = true
			say(station, Data.HelloLine(id, turn(id .. "Hello")), true)
		end
		return
	end
	if talking then
		return
	end
	local fact = news()
	if fact then
		say(station, Data.News(id, fact, turn(id .. "News")), true)
		return
	end
	if kind and (kind == "Police" or now - spokeAt > REMARK_GAP) and now - (kindAt[kind] or -math.huge) > KIND_GAP then
		kindAt[kind] = now
		say(station, Data.DriveLine(id, kind, turn(id .. kind)), false)
		return
	end
	if wasChased then
		return -- no jokes over the police radio
	end
	local number, ago, text, ad = Data.BreakAt(id, Workspace:GetServerTimeNow())
	if number ~= lastBreak then
		lastBreak = number
		if ago < LATE then
			say(station, text, ad)
		end
	end
end

----------------------------------------------------------------------
-- Display
----------------------------------------------------------------------
-- the DJ talks on top of the stack, the station shows in the row (or in the stack too)
function RadioUI.Mount(stack: GuiObject, row: GuiObject?)
	local width = if Theme.IsTouch() then 260 else 310 -- the thumb buttons are close on a tablet
	local p = Theme.new("Frame", {
		Name = "RadioPill",
		BackgroundColor3 = Theme.Colors.Card,
		BackgroundTransparency = 0.16,
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 0,
		Visible = false,
		Parent = row or stack,
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = p })
	Theme.Corner(p, 9)
	stroke = Theme.Stroke(p, Theme.Colors.Purple, 1.8, 0.1)
	stationLabel = Theme.Label({
		Name = "Station",
		Text = "",
		TextSize = 16,
		TextStrokeTransparency = 0.25,
		TextWrapped = false,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 28),
		Parent = p,
	})
	bubble = Theme.new("Frame", {
		Name = "RadioLine",
		BackgroundColor3 = Theme.Colors.Card,
		BackgroundTransparency = 0.25,
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = -1,
		Visible = false,
		Parent = stack,
	})
	Theme.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = bubble })
	Theme.Corner(bubble, 9)
	line = Theme.Label({
		Name = "Line",
		Text = "",
		TextSize = 16,
		Font = Theme.FontBody,
		TextStrokeTransparency = 0.4,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		Parent = bubble,
	})
	pill = p
end

local function display(id: string)
	local station = Data.Get(id)
	stationLabel.Text = if station then station.Emoji .. " " .. station.Name .. " " .. station.Freq else "📻 RADIO OFF"
	stroke.Color = if station then station.Color else Theme.Colors.Grey
end

function RadioUI.Next()
	if not car or player:GetAttribute("InRace") then
		return
	end
	hush()
	clicked = Data.Next(clicked or car:GetAttribute("Radio"))
	clickAt = os.clock()
	Remotes.Event("RadioTune"):FireServer(clicked)
	Sounds.Play("RadioStatic")
end

-- the car I drive, when it has a radio
local function carOf(): Model?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local model = seat and seat:FindFirstAncestorOfClass("Model")
	return if model and Data.Has(model:GetAttribute("Radio")) then model else nil
end

local function step()
	local now = os.clock()
	local model = carOf()
	if model ~= car then
		car = model
		shown, clicked = nil, nil
		lastSpeed = 0
		table.clear(since)
		if not model then
			hush()
			if pill then
				pill.Visible = false
			end
		end
	end
	if not model or not pill then
		return
	end

	-- what the display shows: my last click at once, then what the car says
	if clicked and (model:GetAttribute("Radio") == clicked or now - clickAt > KNOB_WAIT) then
		clicked = nil
	end
	local id = clicked or model:GetAttribute("Radio") :: string
	if id ~= shown then
		shown = id
		hush()
		tunedAt, greeted = now, false
		offUntil = now + 3
		lastBreak = if Data.Get(id) then Data.BreakAt(id, Workspace:GetServerTimeNow()) else -1
		display(id)
	end

	local station = Data.Get(id)
	local group = musicGroup()
	local quiet = busy()
	pill.Visible = not quiet and (station ~= nil or now < offUntil)
	if not station or quiet or not group or group:GetAttribute("OnAir") ~= id then
		if talking then
			hush()
		end
		if not greeted and now - tunedAt > HELLO_AFTER then
			tunedAt = now -- he waits until he can be heard
		end
		return
	end
	host(station, model)
end

function RadioUI.Init(context: any)
	ctx = context
	local acc = 0
	RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc >= TICK then
			acc = 0
			step()
		end
	end)
	for _, name in { "Muted", "UserVolume" } do
		task.spawn(function()
			SoundService:WaitForChild("Music"):GetAttributeChangedSignal(name):Connect(function()
				if voice then
					pcall(function()
						voice.Volume = volume()
					end)
				end
			end)
		end)
	end
end

return RadioUI
