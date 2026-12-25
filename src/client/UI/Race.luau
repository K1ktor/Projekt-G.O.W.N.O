-- Race: what drivers see of the car races (server: RaceService, tracks: Shared/RacePlan).
-- * near a start: chip + card that say what to do, lobby countdown, own best time and medal times
-- * in a race: 3-2-1-GO, clock, checkpoint gates (only the next two), beam, place, QUIT button next to the clock
-- * the ghost: the best run of this visit, per track and class, driven by a see-through copy of your own car
-- * after the finish: result card
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Plan = require(Shared:WaitForChild("RacePlan"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Theme = require(script.Parent.Theme)
local Waypoint = require(script.Parent.Waypoint)
local MiniGameHud = require(script.Parent.MiniGameHud)

local Race = {}

local C = Config.Races
local player = Players.LocalPlayer
local GREEN = Color3.fromRGB(90, 230, 110)
local WHITE = Color3.new(1, 1, 1)
local CHIP_DISTANCE = 260
local CARD_DISTANCE = 90
local GHOST_STEP = 0.1 -- s between saved positions
local GHOST_PARTS = 60 -- the biggest parts of the car are enough
local RESULT_SECONDS = 8

type Tape = { Car: Model, Frames: { CFrame }, Time: number }

local ctx: any
local state: Configuration
local chip: any
local quit: TextButton
local card: any
local waypoint: any
local big: TextLabel
local result: any
local resultId = 0

local gates: { { Model: Model, Parts: { { Part: BasePart, CF: CFrame } } } } = {}
local shownGate = ""
local tapes: { [string]: Tape } = {} -- [track/class], this visit only
local recording: { CFrame } = {}
local recordedTrack: string? = nil
local ghost: Model? = nil
local ghostTape: Tape? = nil
local lastBeep = 0

local function gatePos(trackId: string, i: number): Vector3
	return state:FindFirstChild(trackId):GetAttribute("G" .. i)
end

-- the own car, only while sitting in it
local function car(): Model?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local seat = hum and hum.SeatPart
	local model = seat and seat.Parent
	return if model and model:IsA("Model") and model:GetAttribute("VehicleId") then model else nil
end

local function myBest(trackId: string, classId: string): number?
	local races = ctx.Snapshot and ctx.Snapshot.Races
	local ms = races and races.Best and races.Best[trackId] and races.Best[trackId][classId]
	return if type(ms) == "number" then ms / 1000 else nil
end

----------------------------------------------------------------------
-- Checkpoint gates
----------------------------------------------------------------------
local function buildGate(): any
	local m = Instance.new("Model")
	m.Name = "RaceGate"
	local parts = {}
	local function add(size: Vector3, cf: CFrame)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Size = size
		p.Parent = m
		table.insert(parts, { Part = p, CF = cf })
	end
	for _, sx in { -1, 1 } do
		add(Vector3.new(1.6, 15, 1.6), CFrame.new(sx * 23, 7.5, 0))
		-- chevrons above the road: >> where the track goes next
		for k = 0, 1 do
			add(Vector3.new(5, 1.2, 1.2), CFrame.new(k * 6 - 3, 11.5 + sx * 1.5, 0) * CFrame.Angles(0, 0, math.rad(-sx * 38)))
		end
	end
	add(Vector3.new(47.6, 1.6, 1.6), CFrame.new(0, 15.6, 0))
	return { Model = m, Parts = parts }
end

-- 1 = turn right after this gate, -1 = left, 0 = straight on
local function turnAfter(track: Plan.Track, i: number): number
	local gate, nextGate = track.Gates[i], track.Gates[i + 1]
	if not nextGate then
		return 0
	end
	local side = (nextGate.P - gate.P).Unit:Dot(Plan.Right(gate.D))
	return if side > 0.2 then 1 elseif side < -0.2 then -1 else 0
end

local function showGates(track: Plan.Track?, nextGate: number)
	local key = if track then track.Id .. nextGate else ""
	if key == shownGate then
		return
	end
	shownGate = key
	for i = 1, 2 do
		local gate = track and track.Gates[nextGate + i - 1]
		if not gate then
			if gates[i] then
				gates[i].Model.Parent = nil
			end
			continue
		end
		gates[i] = gates[i] or buildGate()
		local t = track :: Plan.Track
		local last = nextGate + i - 1 == #t.Gates
		local turn = turnAfter(t, nextGate + i - 1)
		local at = gatePos(t.Id, nextGate + i - 1)
		local cf = CFrame.lookAt(at, at + Vector3.new(gate.D.X, 0, gate.D.Y))
		for k, p in gates[i].Parts do
			local chevron = p.Part.Size.Y < 1.3
			-- the chevrons point right; mirrored for a left turn
			local rel = if chevron and turn < 0 then CFrame.Angles(0, math.pi, 0) * p.CF else p.CF
			p.Part.CFrame = cf * rel
			p.Part.Color = if last then WHITE else t.Color
			p.Part.Transparency = if chevron and turn == 0 then 1 elseif i == 2 then 0.75 else 0.1
		end
		gates[i].Model.Parent = workspace
	end
end

----------------------------------------------------------------------
-- Ghost
----------------------------------------------------------------------
local function copyCar(model: Model): Model?
	local parts = {}
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Transparency < 0.9 then
			table.insert(parts, d)
		end
	end
	table.sort(parts, function(a, b)
		return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
	end)
	local chassis = model:FindFirstChild("Chassis")
	if not chassis or not chassis:IsA("BasePart") then
		return nil
	end
	local out = Instance.new("Model")
	out.Name = "RaceGhost"
	local base = Instance.new("Part")
	base.Name = "Base"
	base.Size = Vector3.one
	base.CFrame = chassis.CFrame
	base.Transparency = 1
	base.Parent = out
	for i = 1, math.min(GHOST_PARTS, #parts) do
		local p = parts[i]:Clone()
		for _, child in p:GetChildren() do
			if not child:IsA("DataModelMesh") then
				child:Destroy()
			end
		end
		p.Material = Enum.Material.SmoothPlastic
		p.Transparency = 0.72
		p.Parent = out
	end
	for _, p in out:GetChildren() do
		if p:IsA("BasePart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
		end
	end
	out.PrimaryPart = base
	return out
end

local function dropGhost()
	if ghost then
		ghost:Destroy()
		ghost = nil
	end
	ghostTape = nil
end

local function moveGhost(t: number)
	local tape = ghostTape
	if not tape or not ghost then
		return
	end
	local at = t / GHOST_STEP + 1
	local i = math.floor(at)
	local a, b = tape.Frames[i], tape.Frames[i + 1]
	if not a or not b then
		dropGhost()
		return
	end
	ghost:PivotTo(a:Lerp(b, at - i))
end

----------------------------------------------------------------------
-- Result card
----------------------------------------------------------------------
local function showResult(r: any)
	local track = Plan.ById[r.Track]
	local class = C.Classes[1]
	for _, c in C.Classes do
		if c.Id == r.Class then
			class = c
		end
	end
	local medal = nil
	for _, m in C.Medals do
		if m.Id == r.Medal then
			medal = m
		end
	end
	local color = if medal then medal.Color else track.Color
	local better = not r.Old or r.Time < r.Old

	local key = r.Track .. "/" .. r.Class
	local model = car()
	if (not tapes[key] or r.Time < tapes[key].Time) and recordedTrack == r.Track and #recording > 5 and model then
		local copy = copyCar(model)
		if copy then
			if tapes[key] then
				tapes[key].Car:Destroy()
			end
			tapes[key] = { Car = copy, Frames = recording, Time = r.Time }
		end
	end

	local lines = {}
	if r.Record then
		table.insert(lines, { "👑 SERVER RECORD!", Theme.Colors.Yellow })
	elseif better then
		table.insert(lines, { "NEW PERSONAL BEST!", GREEN })
	end
	if r.Old then
		table.insert(lines, { ("%s%.2f s  (best was %s)"):format(if better then "-" else "+", math.abs(r.Time - r.Old), Plan.Clock(r.Old)), if better then GREEN else WHITE })
	end
	if r.Of > 1 then
		table.insert(lines, { ("%s of %d in %s%s"):format(Plan.Ordinal(r.Place), r.Of, class.Name, if r.Win then "  🏆 +50% cash" else ""), class.Color })
	end
	-- the next medal
	local times = Plan.Medals(r.Track, r.Class)
	for i = #C.Medals, 1, -1 do
		local m = C.Medals[i]
		if r.Time > times[m.Id] then
			table.insert(lines, { ("%s needs %s"):format(m.Emoji, Plan.Clock(times[m.Id])), WHITE })
			break
		end
	end
	if r.Cash > 0 then
		table.insert(lines, { ("+$%s   +%d Fame"):format(Config.FormatNumber(r.Cash), r.Fame), GREEN })
	else
		local rest = (tonumber(player:GetAttribute("RaceRest_" .. r.Track)) or 0) - Theme.Now()
		table.insert(lines, { "Next prize here in " .. Theme.Time(math.max(1, math.ceil(rest))), WHITE })
	end

	result.Title.Text = if medal then ("%s %s!"):format(medal.Emoji, string.upper(medal.Id)) else "🏁 FINISH!"
	result.Title.TextColor3 = color
	result.Track.Text = ("%s  •  %s"):format(track.Name, class.Name)
	result.Time.Text = Plan.Clock(r.Time)
	result.UIStroke.Color = color
	for i = 1, 5 do
		local l, line = result.Lines["L" .. i], lines[i]
		l.Visible = line ~= nil
		if line then
			l.Text, l.TextColor3 = line[1], line[2]
		end
	end
	result.Size = UDim2.fromOffset(320, 128 + 24 * math.min(5, #lines))
	result.Visible = true
	resultId += 1
	local id = resultId
	Theme.PlaySound(if medal and medal.Id == "Gold" then "WinEpic" elseif medal then "WinRare" else "Unlock", 0.7)
	task.delay(RESULT_SECONDS, function()
		if id == resultId then
			result.Visible = false
		end
	end)
end

local function buildResult()
	local b: any = Theme.new("TextButton", {
		Name = "RaceResult", Text = "", AutoButtonColor = false, Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45),
		BackgroundColor3 = Color3.fromRGB(14, 17, 30), BackgroundTransparency = 0.08, ZIndex = 20,
		Parent = ctx.Gui,
	})
	Theme.AutoScale(b, 320, 260)
	Theme.Corner(b, 20)
	Theme.Stroke(b, WHITE, 4, 0)
	Theme.Label({ Name = "Title", Text = "", Font = Theme.FontTitle, TextSize = 36, TextWrapped = false, Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 0, 38), Parent = b })
	Theme.Label({ Name = "Track", Text = "", Font = Theme.FontBody, TextSize = 14, TextWrapped = false, Position = UDim2.fromOffset(10, 48), Size = UDim2.new(1, -20, 0, 18), Parent = b })
	Theme.Label({ Name = "Time", Text = "", TextSize = 42, TextWrapped = false, Position = UDim2.fromOffset(10, 66), Size = UDim2.new(1, -20, 0, 46), Parent = b })
	local lines = Theme.new("Frame", { Name = "Lines", BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 114), Size = UDim2.new(1, -20, 0, 120), Parent = b })
	Theme.List(lines, 0, false, Enum.HorizontalAlignment.Center)
	for i = 1, 5 do
		Theme.Label({ Name = "L" .. i, Text = "", TextSize = 17, TextWrapped = false, LayoutOrder = i, Size = UDim2.new(1, 0, 0, 24), Parent = lines })
	end
	b.Activated:Connect(function()
		b.Visible = false
	end)
	result = b
end

----------------------------------------------------------------------
-- HUD
----------------------------------------------------------------------
local function nearestTrack(at: Vector3): (Plan.Track?, number)
	local best, dist = nil, CHIP_DISTANCE
	for _, track in Plan.Tracks do
		local c = state:FindFirstChild(track.Id)
		local d = if c then (c:GetAttribute("StartPos") - at).Magnitude else math.huge
		if d < dist then
			best, dist = track, d
		end
	end
	return best, dist
end

local function showStart(track: Plan.Track, dist: number)
	local model = car()
	local rest = (tonumber(player:GetAttribute("RaceRest_" .. track.Id)) or 0) - Theme.Now()
	chip.Set(("%s %s"):format(track.Emoji, track.Name) .. (if rest > 0 then ": prize in " .. Theme.Time(math.ceil(rest)) else ""))
	if player:GetAttribute("RaceLobby") == track.Id then
		local c = state:FindFirstChild(track.Id) :: Configuration
		local left = math.max(0, (tonumber(c:GetAttribute("LobbyEndsAt")) or 0) - Theme.Now())
		local n = tonumber(c:GetAttribute("LobbyCount")) or 1
		card.Show({
			Title = ("%s STARTS IN %d"):format(track.Emoji, math.ceil(left)),
			Text = if n > 1 then n .. " drivers. Drive out to cancel" else "Friends can join now. Drive out to cancel",
			Color = GREEN, Left = left / C.LobbySeconds,
		})
	elseif dist > CARD_DISTANCE then
		card.Hide()
	elseif not model then
		card.Show({ Title = "🏁 " .. string.upper(track.Name), Text = "Come in a car and stop in the box", Color = track.Color })
	else
		local class = Plan.ClassOf(model:GetAttribute("VehicleId"))
		local best = myBest(track.Id, class.Id)
		card.Show({
			Title = "🏁 STOP IN THE BOX",
			Text = ("%s class • 🥇 %s%s"):format(class.Name, Plan.Clock(Plan.Medals(track.Id, class.Id).Gold), if best then " • best " .. Plan.Clock(best) else ""),
			Color = track.Color,
		})
	end
end

local function showRace(track: Plan.Track)
	local now = Theme.Now()
	local startAt = tonumber(player:GetAttribute("RaceStartAt")) or now
	local t0 = tonumber(player:GetAttribute("RaceT0"))
	local nextGate = tonumber(player:GetAttribute("RaceGate")) or 1
	chip.Set(nil)
	quit.Visible = true
	showGates(track, nextGate)
	waypoint:SetTarget(gatePos(track.Id, nextGate) + Vector3.new(0, 6, 0), if nextGate == #track.Gates then "FINISH" else "")

	local left = startAt - now
	if left > 0 then
		big.Text = tostring(math.ceil(left))
		big.TextColor3 = if left > 1 then WHITE else Theme.Colors.Yellow
		if lastBeep ~= math.ceil(left) then
			lastBeep = math.ceil(left)
			Theme.PlaySound("Tick", 0.9, 1)
		end
	elseif left > -0.9 then
		big.Text = "GO!"
		big.TextColor3 = GREEN
		if lastBeep ~= 0 then
			lastBeep = 0
			Theme.PlaySound("Announce", 0.8, 1.4)
		end
	end
	big.Visible = left > -0.9

	local model = car()
	local class = model and Plan.ClassOf(model:GetAttribute("VehicleId"))
	local best = class and myBest(track.Id, class.Id)
	local place = player:GetAttribute("RacePlace")
	card.Show({
		Title = Plan.Clock(if t0 then now - t0 else 0),
		Text = ("Gate %d/%d"):format(nextGate, #track.Gates) .. (if place then " • place " .. place else "") .. (if best then " • best " .. Plan.Clock(best) else ""),
		Color = track.Color,
	})
end

local function endRace()
	quit.Visible = false
	showGates(nil, 0)
	waypoint:SetTarget(nil)
	big.Visible = false
	lastBeep = 0
	dropGhost()
end

-- every frame of a race: record the own car, move the ghost
local function onFrame()
	local trackId = player:GetAttribute("InRace")
	local t0 = tonumber(player:GetAttribute("RaceT0"))
	local model = car()
	local chassis = model and model:FindFirstChild("Chassis")
	if not trackId or not t0 or not model or not chassis then
		return
	end
	local t = Theme.Now() - t0
	if #recording == 0 then
		local tape = tapes[trackId .. "/" .. Plan.ClassOf(model:GetAttribute("VehicleId")).Id]
		if tape then
			ghostTape = tape
			ghost = tape.Car:Clone()
			ghost.Parent = workspace
		end
	end
	while #recording * GHOST_STEP <= t do
		table.insert(recording, chassis.CFrame)
	end
	moveGhost(t)
end

local wasRacing = false
local function refresh()
	local track = Plan.ById[player:GetAttribute("InRace") or ""]
	if track then
		if not wasRacing then
			wasRacing = true
			recording, recordedTrack = {}, track.Id
			result.Visible = false
			ctx.CloseAll()
		end
		showRace(track)
		return
	end
	if wasRacing then
		wasRacing = false
		endRace()
	end
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local near, dist = nil, 0
	if root then
		near, dist = nearestTrack(root.Position)
	end
	if near and (player:GetAttribute("RaceLobby") or not ctx.IsNewcomer()) then -- new players: tutorial first
		showStart(near, dist)
	else
		chip.Set(nil)
		card.Hide()
	end
end

function Race.Init(c: any)
	ctx = c
	if not C.Enabled then
		return
	end
	chip = MiniGameHud.Chip(ctx, "RaceChip", GREEN, 9, function() end)
	card = MiniGameHud.Card(ctx, "RaceCard")
	quit = Theme.Button({ -- next to the clock, big enough for a thumb
		Name = "RaceQuit", Text = "QUIT", TextSize = 18, Color = Theme.Colors.Red,
		Position = UDim2.new(0.5, 150, 0, 4), Size = UDim2.fromOffset(66, 62),
		Parent = ctx.HudTop.StatusRow.RaceCard,
		Callback = function()
			ctx.Fire("RaceQuit")
		end,
	})
	quit.Visible = false
	waypoint = Waypoint.new(GREEN)
	big = Theme.Label({
		Name = "RaceCount", Text = "", Font = Theme.FontTitle, TextSize = 130, TextWrapped = false, Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.4), Size = UDim2.fromOffset(500, 150), ZIndex = 15, Parent = ctx.Gui,
	})
	Theme.Outline(big, 6)
	Theme.AutoScale(big, 500, 300)
	buildResult()
	task.spawn(function()
		state = ReplicatedStorage:WaitForChild("RaceState") :: Configuration
		Remotes.Event("RaceResult").OnClientEvent:Connect(showResult)
		RunService.RenderStepped:Connect(onFrame)
		player:GetAttributeChangedSignal("RaceGate"):Connect(function()
			if (tonumber(player:GetAttribute("RaceGate")) or 0) > 1 then
				Theme.PlaySound("StarGrab", 0.8, 1.1)
			end
		end)
		while true do
			refresh()
			task.wait(if wasRacing then 0.03 else 0.1)
		end
	end)
end

return Race
