-- The car radio on the client: the real Music.client and UI/Radio on a small fake Roblox. One track at a time, the right
-- second of it, the DJ and his voice, mute, off, races, loot. Run from the repo root: `lune run tests/radio_client_test`
local World = require("./lib/weapon_world")
local check = World.Check

World.Start("client", "selfie_stick")
World.Unequip()

-- sounds that load, and a voice
local sounds, said, played = {}, {}, 0
local slow = false -- new tracks never finish loading
local realNew = World.Env.Instance.new
local voiceWorks = true
World.Env.Instance = { new = function(class: string, parent: any?): any
	local o = realNew(class, parent)
	if class == "Sound" then
		o.IsLoaded, o.TimeLength, o.TimePosition = not slow, 100, 0
		table.insert(sounds, o)
	elseif class == "AudioTextToSpeech" then
		o.TimeLength = 4
		o.LoadAsync = function(self)
			table.insert(said, self.Text)
			return if voiceWorks then World.Enum.AssetFetchStatus.Success else World.Enum.AssetFetchStatus.Failure
		end
		o.Play = function() played += 1 end
	end
	return o
end }
local SoundService = World.Env.game:GetService("SoundService")
local Data = World.Require(World.Shared.Radio)
local Music = World.Require(World.Shared.MusicConfig)
local me = World.Me
local ctx = World.Ctx
local newcomer = false
ctx.IsNewcomer = function() return newcomer end
World.Require(World.Client["Music.client"])
local RadioUI = World.Require(World.Client.UI.Radio)
RadioUI.Init(ctx)
local stack = World.Instance("Frame", "Stack", ctx.Gui)
RadioUI.Mount(stack)
local group = SoundService.Music

local tuned = {}
local tune = World.Shared.Parent.Remotes.RadioTune
local car = World.Instance("Model", "Car", World.Workspace)
tune.FireServer = function(_, id) -- the server: RadioService
	table.insert(tuned, id)
	car:SetAttribute("Radio", id)
end
local body = World.Instance("Part", "Body", car)
car.PrimaryPart = body
body.AssemblyLinearVelocity = World.Vector3.new(30, 0, 0)
for k, v in { VehicleId = "cart", OwnerUserId = me.UserId, MaxSpeed = 100, CrateTrunkCount = 0, CrateTrunkMax = 4, Radio = "tire" } do
	car:SetAttribute(k, v)
end
local seat = World.Instance("VehicleSeat", "Seat", car)
local hum = me.Character:FindFirstChildOfClass("Humanoid")

local function music(): { any } -- what is playing (tweens of the fake jump at their end: give a crossfade 2 s)
	local out = {}
	for _, s in sounds do
		if s.Parent == SoundService and s.SoundGroup == group and (s.Volume or 0) > 0 then
			table.insert(out, s)
		end
	end
	return out
end
local function now(): number return World.Workspace:GetServerTimeNow() end

World.Step(2.5)
check(#music() == 1 and music()[1].Name == "Music_Foot", "music on foot")

-- the place, loot and an alarm never touch the music (in and out of the base used to change it)
local walk = music()[1]
local base = World.Instance("Part", "Base", World.Instance("Model", "Plot", World.Instance("Folder", "Plots", World.Workspace)))
base.Parent:SetAttribute("OwnerUserId", me.UserId)
base.Size = World.Vector3.new(100, 1, 100)
local root = me.Character.HumanoidRootPart
local outside = root.CFrame
for i = 1, 12 do
	root.CFrame = if i % 2 == 1 then base.CFrame else outside + World.Vector3.new(5000, 0, 0)
	World.Step(if i > 8 then 4 else 0.7)
	check(#music() == 1 and music()[1] == walk, "the same track in and out of the base")
end
root.CFrame = outside
me:SetAttribute("CarryingInfluencer", "x")
World.Step(4)
check(music()[1] == walk, "the same track with loot")
me:SetAttribute("CarryingInfluencer", nil)

-- in and out of a car faster than the hold: nothing happens
for _ = 1, 6 do
	hum.SeatPart = seat
	World.Step(1)
	hum.SeatPart = nil
	World.Step(1)
end
check(#music() == 1 and music()[1] == walk, "quick in and out of a car")
walk.TimePosition = 42
check(not stack.RadioPill.Visible and group:GetAttribute("OnAir") == nil, "no radio on foot")

hum.SeatPart = seat
World.Step(5)
check(group:GetAttribute("OnAir") == "tire" and #music() == 1 and music()[1].Name == "Music_Radio:tire", "one track, the one of the station: " .. #music())
check(stack.RadioPill.Visible and string.find(stack.RadioPill.Station.Text, "BURNT TIRE FM"), "the display")
World.Step(0.2)
check(#said == 1 and played == 1 and stack.RadioLine.Visible and group:GetAttribute("RadioTalk") == true, "the DJ says hello, the music goes down")
World.Step(4.6)
check(not stack.RadioLine.Visible and group:GetAttribute("RadioTalk") == false, "and stops talking")

-- another station: at the second that is on the air, at its own speed
RadioUI.Next()
World.Step(0.2)
check(tuned[1] == "granny" and string.find(stack.RadioPill.Station.Text, "GRANNY"), "the knob")
World.Step(2.5)
local s = music()[1]
local index, elapsed = Data.TrackAt("granny", now(), #Music.Radio.granny.Tracks)
check(#music() == 1 and s.Looped and s.PlaybackSpeed == Music.Radio.granny.Speed, "granny is slower")
check(s.SoundId == "rbxassetid://" .. Music.Radio.granny.Tracks[index].Id, "the track of the clock")
check(math.abs(s.TimePosition - (elapsed * s.PlaybackSpeed) % 100) < 3, "the second of the clock")

-- the clock turns to the next track, still only one at a time; the jokes come
local before = s.SoundId
said = {}
World.Step(Data.Slot + 5)
check(#music() == 1 and music()[1].SoundId ~= before, "the next track")
check(#said >= 3 and #said <= 6, "jokes by the clock: " .. #said)

-- limit of the voice: the text comes anyway
voiceWorks = false
World.Step(5)
local shownText = false
for _ = 1, 90 do
	World.Step(0.5)
	if stack.RadioLine.Visible then
		shownText = true
		check(group:GetAttribute("RadioTalk") == false, "no voice, no quiet music")
	end
end
check(shownText, "text without a voice")
voiceWorks = true

-- news and remarks
World.Step(8)
local state = World.Instance("Configuration", "RadioState", World.Shared.Parent)
state:SetAttribute("Fact", "Zoe has a crown and runs in circles")
state:SetAttribute("FactAt", now())
state:SetAttribute("Seq", 1)
local function heard(text: string, seconds: number): boolean
	for _ = 1, seconds * 5 do
		World.Step(0.2)
		if stack.RadioLine.Visible and string.find(stack.RadioLine.Line.Text, text, 1, true) then
			return true
		end
	end
	return false
end
check(heard("Zoe has a crown", 14), "news")
World.Step(26)
car:SetAttribute("Drifting", true)
local drift = false
for _ = 1, 100 do
	World.Step(0.2)
	for _, text in Data.Get("granny").Drive.Drift do
		drift = drift or stack.RadioLine.Visible and string.find(stack.RadioLine.Line.Text, text, 1, true) ~= nil
	end
end
check(drift, "a remark about the drift")
car:SetAttribute("Drifting", false)

-- mute: no voice at all
group:SetAttribute("Muted", true)
World.Step(16)
said = {}
World.Step(60)
check(#said == 0, "muted: nobody speaks")
group:SetAttribute("Muted", false)

-- silent in a race, and while the tutorial is on
local function silent(what: string)
	World.Step(3)
	said = {}
	World.Step(60)
	check(#said == 0 and not stack.RadioLine.Visible, what .. ": the DJ is quiet")
	check(#music() == 1, what .. ": one track")
end
me:SetAttribute("InRace", "block")
silent("race")
check(not stack.RadioPill.Visible, "no display in a race")
local clicks = #tuned
RadioUI.Next()
check(#tuned == clicks, "no knob in a race")
me:SetAttribute("InRace", nil)
newcomer = true
silent("tutorial")
newcomer = false
me:SetAttribute("CarryingInfluencer", "x")
World.Step(4)
check(group:GetAttribute("OnAir") == "granny" and #music() == 1, "the radio plays on with loot")
me:SetAttribute("CarryingInfluencer", nil)

-- off = really quiet, then on again, then out of the car
while car:GetAttribute("Radio") ~= "off" do
	RadioUI.Next()
	World.Step(0.3)
end
World.Step(2)
check(#music() == 0 and string.find(stack.RadioPill.Station.Text, "OFF"), "off is off")
World.Step(3)
check(not stack.RadioPill.Visible, "the display goes to sleep")
RadioUI.Next()
World.Step(2.5)
check(car:GetAttribute("Radio") == "tire" and #music() == 1 and stack.RadioPill.Visible, "on again")
hum.SeatPart = nil
World.Step(0.3)
check(not stack.RadioPill.Visible and not stack.RadioLine.Visible, "no display outside")
World.Step(5)
check(#music() == 1 and music()[1].Name == "Music_Foot" and music()[1].PlaybackSpeed == 1, "music on foot again")
check(music()[1].SoundId == walk.SoundId and music()[1].TimePosition == 42, "the same track, where it stopped")

-- out again while the track of the station still loads: the walking track never stops, the late one never plays
walk = music()[1]
slow = true
hum.SeatPart = seat
World.Step(4)
check(#music() == 1 and music()[1] == walk and group:GetAttribute("OnAir") == "tire", "the station loads")
hum.SeatPart = nil
World.Step(3)
slow = false
for _, o in sounds do
	o.IsLoaded = true
end
World.Step(5)
check(#music() == 1 and music()[1] == walk and group:GetAttribute("OnAir") == nil, "still the same track")

World.Finish("radio_client")
