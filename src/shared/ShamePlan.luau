-- ShamePlan: the Wall of Shame on the hub. Place, records, texts, doodles, gags, all numbers.
-- Friendly teasing: records of this visit only (nothing is saved), no rewards, and everybody can take themselves off.
-- Model: server/IslandDecor/WallOfShame (placed by HubDecor). Server: ShameService. Gags: client/WallOfShame.client.
local Plan = {
	Tag = "WallOfShame",
	X = -71, Y = 0.5, Z = 56.5, Yaw = -25, Radius = 12, -- front = local -Z

	-- in the space of the wall
	Slots = 5,
	Pitch = 4.7, -- studs between two pictures
	Picture = Vector3.new(4.3, 6.8, 0.3),
	PictureY = 5.4,
	PictureZ = -0.9,
	Box = Vector3.new(-13.6, 3.4, -1.6), -- the complaint box

	Refresh = 8, -- s
	PerPlayer = 2, -- pictures of the same player
	Reach = 8, -- this close in front of the own picture = a visit
	Look = 2.6, -- studs left and right of it
	VisitRest = 40, -- s between two gags for the same player
	PromptReach = 8,
	DoodleGap = 1.5, -- s
	DoodleSeconds = 150, -- the cleaner comes this long after the last doodle
	ExcuseGap = 4,
	ExcuseSeconds = 45,
	TellRest = 300, -- s between two "you made it" messages
	MaxText = 46,
	MaxTitle = 20,
}

-- Value = Stat (what data.<Stat> grew by since the player joined) or Note (reported by other services).
-- Min = smaller is not worth a picture. Par = an average bad day: the records with the most Par get the pictures.
-- Format: nil = "x7", "Time" = seconds, "Text" = the text that came with the report.
export type Kind = {
	Id: string, Title: string, Stat: string?, Note: string?, Best: boolean?, Min: number, Par: number, Format: string?,
	Color: Color3, Jokes: { string },
}
Plan.Kinds = {
	{ Id = "robbed", Title = "MOST ROBBED", Stat = "Stats.TimesRobbed", Min = 1, Par = 3, Color = Color3.fromRGB(90, 110, 220), Jokes = {
		"Leaves the door open. For the breeze.",
		"Runs a free influencer giveaway.",
		"Thieves gave this base five stars.",
	} },
	{ Id = "roadkill", Title = "BEST SPEED BUMP", Note = "RunOver", Min = 1, Par = 3, Color = Color3.fromRGB(240, 130, 50), Jokes = {
		"Looked left. Looked right. Forgot the car.",
		"Drivers barely feel it anymore.",
		"Thinks crosswalks are a myth.",
	} },
	{ Id = "pie", Title = "MOST PIES IN FACE", Note = "Pie", Min = 1, Par = 2, Color = Color3.fromRGB(245, 120, 170), Jokes = {
		"Tastes like vanilla. Sources confirm.",
		"Technically had dessert first.",
		"Never saw it coming. Not even once.",
	} },
	{ Id = "falls", Title = "GRAVITY'S BEST FRIEND", Stat = "Stats.VoidFalls", Min = 2, Par = 5, Color = Color3.fromRGB(70, 180, 230), Jokes = {
		"The islands have edges. Now we know.",
		"Not falling. Just landing for very long.",
		"Clouds are NOT solid. We checked.",
	} },
	{ Id = "race", Title = "SLOWEST RACER", Note = "SlowRace", Best = true, Min = 1, Par = 1.5, Format = "Text", Color = Color3.fromRGB(110, 190, 90), Jokes = {
		"Overtaken by a pigeon. On foot.",
		"The finish line went home already.",
		"Stopped to enjoy the view. Twice.",
	} },
	{ Id = "floor", Title = "FLOOR INSPECTOR", Stat = "Stats.KnockedDown", Min = 2, Par = 8, Color = Color3.fromRGB(230, 70, 80), Jokes = {
		"The floor is fine. Checked it again.",
		"Fights with the face. Mostly the face.",
		"Gets up. Regrets it. Repeats.",
	} },
	{ Id = "statue", Title = "HUMAN FURNITURE", Stat = "Stats.StillSeconds", Min = 240, Par = 900, Format = "Time", Color = Color3.fromRGB(150, 150, 165), Jokes = {
		"Has not moved. We put a plant on top.",
		"Loading... still loading...",
		"Somebody hung a coat on them.",
	} },
	{ Id = "button", Title = "CAN'T READ SIGNS", Stat = "Stats.RedButton", Min = 3, Par = 10, Color = Color3.fromRGB(215, 40, 50), Jokes = {
		"The sign said NOT. In capital letters.",
		"Would also press the one on the plane.",
		"The button has asked for a break.",
	} },
	{ Id = "haters", Title = "SLOWEST LEGS", Stat = "ViralRun.Caught", Min = 2, Par = 4, Color = Color3.fromRGB(170, 80, 220), Jokes = {
		"Haters caught them. Haters were walking.",
		"Skipped leg day. Every leg day.",
		"Ran like the Wi-Fi in a basement.",
	} },
	{ Id = "kicked", Title = "MOST KICKED", Note = "Kick", Min = 2, Par = 4, Color = Color3.fromRGB(205, 160, 40), Jokes = {
		"Still hasn't checked their back.",
		"Thought everybody was just friendly.",
		"Sits down very, very carefully.",
	} },
	{ Id = "fart", Title = "MYSTERIOUS NOISES", Note = "Fart", Min = 1, Par = 2, Color = Color3.fromRGB(150, 190, 60), Jokes = {
		"Blames the cushion. Sure. The cushion.",
		"It was the chair. There was no chair.",
		"Heard on three islands.",
	} },
	{ Id = "food", Title = "IRON STOMACH", Stat = "Stats.WeirdFood", Min = 3, Par = 7, Color = Color3.fromRGB(255, 150, 60), Jokes = {
		"Read the menu. Ordered it anyway.",
		"Their stomach moved out.",
		"The chef is worried. The chef!",
	} },
} :: { Kind }

Plan.ById = {} :: { [string]: Kind }
for _, k in Plan.Kinds do
	Plan.ById[k.Id] = k
end

-- nobody hangs here yet
Plan.Vacant = {
	{ "VACANT", "This could be you. Aim low." },
	{ "RESERVED", "For the next bad idea." },
	{ "COMING SOON", "Somebody is about to trip." },
	{ "YOUR FACE HERE", "Falling off the map helps." },
	{ "EMPTY. SUSPICIOUS.", "Nobody is THAT good." },
}

Plan.Excuses = {
	"It was the lag.",
	"My cat was playing.",
	"I was hacked. By my little brother.",
	"The sun was in my eyes.",
	"I did it for the content.",
	"That's my evil twin.",
	"I was testing the physics.",
	"My keyboard is made of soup.",
	"It's called strategy. Look it up.",
	"I thought this was the tutorial.",
	"My other account is really good.",
	"Mercury was in the microwave.",
	"I slipped on a pixel.",
	"My phone was at 1 percent.",
	"I wanted to be on this wall.",
}
Plan.Stamps = { "NOT ACCEPTED", "NICE TRY", "LOL NO", "DENIED", "SURE, SURE" }

-- drawn on the photo by other players, one more with every press; how they look: IslandDecor/WallOfShame
Plan.Doodles = { "moustache", "glasses", "nose", "horns", "brows", "tongue", "beard", "stars" }

-- What happens when somebody stands in front of the own picture. The picture says Lines (one of them).
Plan.Gags = {
	{ Id = "laugh", Lines = { "Oh look. It's YOU!", "HAHAHA! Sorry. HAHAHA!" } },
	{ Id = "spotlight", Lines = { "Ladies and gentlemen... THIS one!", "The star of the wall is here!" } },
	{ Id = "paparazzi", Lines = { "Smile! One more for the wall!", "That's your GOOD side?" } },
	{ Id = "tomato", Lines = { "The audience has some feedback.", "Fresh vegetables for our star!" } },
	{ Id = "crooked", Lines = { "Even the nail is embarrassed.", "I can't hold this face up anymore." } },
}
Plan.GagSeconds = 5

function Plan.CFrame(): CFrame
	return CFrame.new(Plan.X, Plan.Y, Plan.Z) * CFrame.Angles(0, math.rad(Plan.Yaw), 0)
end

-- middle of picture i, 1 = the left one for somebody who looks at the wall
function Plan.Slot(i: number): Vector3
	return Vector3.new(((Plan.Slots + 1) / 2 - i) * Plan.Pitch, Plan.PictureY, Plan.PictureZ)
end

-- picture in front of which this position is (world), nil = none
function Plan.SlotAt(pos: Vector3): number?
	local rel = Plan.CFrame():PointToObjectSpace(pos)
	if rel.Z > -1 or rel.Z < Plan.PictureZ - Plan.Reach or rel.Y < -1 or rel.Y > 9 then
		return nil
	end
	for i = 1, Plan.Slots do
		if math.abs(rel.X - Plan.Slot(i).X) <= Plan.Pitch / 2 then
			return i
		end
	end
	return nil
end

-- "x7", "12 min"
function Plan.Count(kind: Kind, value: number, text: string?): string
	if kind.Format == "Text" then
		return text or ""
	elseif kind.Format == "Time" then
		local minutes = value // 60
		return if minutes < 60 then ("%d MIN"):format(minutes) else ("%dH %02dM"):format(minutes // 60, minutes % 60)
	end
	return ("x%d"):format(value)
end

export type Pick = { Kind: string, UserId: number, Value: number }

-- Who hangs where. people = { { UserId, Values = { [kind id] = number } } }, old = what hangs now.
-- Everybody gets one picture before anybody gets a second one; a picture that stays, stays in its place.
function Plan.Choose(people: { { UserId: number, Values: { [string]: number } } }, old: { [number]: Pick }, perPlayer: number): { [number]: Pick }
	local holderNow: { [string]: number } = {}
	for _, pick in old do
		holderNow[pick.Kind] = pick.UserId
	end
	local records: { { Pick: Pick, Score: number, Index: number } } = {}
	for index, kind in Plan.Kinds do
		local best: Pick? = nil
		for _, p in people do
			local v = p.Values[kind.Id] or 0
			-- a draw: the one who already hangs there keeps the title
			if v >= kind.Min and (not best or v > best.Value or v == best.Value and p.UserId == holderNow[kind.Id]) then
				best = { Kind = kind.Id, UserId = p.UserId, Value = v }
			end
		end
		if best then
			table.insert(records, { Pick = best, Score = best.Value / kind.Par, Index = index })
		end
	end
	table.sort(records, function(a, b)
		if a.Score ~= b.Score then
			return a.Score > b.Score
		end
		return a.Index < b.Index
	end)

	local chosen: { Pick } = {}
	local taken: { [string]: boolean } = {}
	local count: { [number]: number } = {}
	for round = 1, perPlayer do
		for _, r in records do
			local id = r.Pick.UserId
			if #chosen < Plan.Slots and not taken[r.Pick.Kind] and (count[id] or 0) < round then
				taken[r.Pick.Kind] = true
				count[id] = (count[id] or 0) + 1
				table.insert(chosen, r.Pick)
			end
		end
	end

	local out: { [number]: Pick } = {}
	local rest: { Pick } = {}
	for _, pick in chosen do
		local place: number? = nil
		for i = 1, Plan.Slots do
			local was = old[i]
			if was and was.Kind == pick.Kind and was.UserId == pick.UserId then
				place = i
			end
		end
		if place then
			out[place] = pick
		else
			table.insert(rest, pick)
		end
	end
	for _, pick in rest do
		for _, i in { 3, 2, 4, 1, 5 } do -- from the middle
			if not out[i] then
				out[i] = pick
				break
			end
		end
	end
	return out
end

return Plan
