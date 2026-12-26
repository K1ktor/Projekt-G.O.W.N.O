-- PlayerStats: the rows of the Stats page (UI/Stats). Lifetime numbers with a joke under each. No rewards.
--   Path   = dotted path into the player snapshot; Count = true counts the keys of that table.
--   Format = "Number" | "Money" | "Meters" | "Seconds" | "Minutes"
--   Jokes  = { { Min, text }, ... } sorted by Min; the last one with Min <= value is shown.
-- Counters: Stats.* (several services, the silly ones in StatsService), Missions.* (MissionService).
local Config = require(script.Parent.Config)

local PlayerStats = {}

export type Def = {
	Id: string,
	Emoji: string,
	Name: string,
	Path: string,
	Count: boolean?,
	Format: string?,
	Jokes: { { any } },
}

PlayerStats.Groups = {
	{
		Title = "THE CAREER",
		Rows = {
			{ Id = "playtime", Emoji = "⏰", Name = "Time played", Path = "Missions.PlayMinutes", Format = "Minutes", Jokes = {
				{ 0, "You just got here. Wipe your shoes." },
				{ 30, "Long enough to be called a regular." },
				{ 180, "Your chair knows your shape by now." },
				{ 600, "Drink some water. Seriously." },
				{ 3_000, "We should be paying you rent." },
			} },
			{ Id = "earned", Emoji = "💰", Name = "Cash earned", Path = "TotalEarned", Format = "Money", Jokes = {
				{ 0, "Broke, but with big dreams." },
				{ 10_000, "Enough for a very fancy sandwich." },
				{ 1_000_000, "A millionaire who still drives a scooter." },
				{ 1_000_000_000, "Money can't buy happiness. It buys crates." },
				{ 1_000_000_000_000, "Banks ask YOU for a loan." },
			} },
			{ Id = "opened", Emoji = "📦", Name = "Crates opened", Path = "Stats.CratesOpened", Jokes = {
				{ 0, "The crates are getting lonely." },
				{ 1, "Just one more. Famous last words." },
				{ 50, "Cardboard is your love language." },
				{ 500, "The recycling truck needs a second trip." },
				{ 5_000, "You dream in cardboard now." },
			} },
			{ Id = "delivered", Emoji = "🚀", Name = "Crates delivered", Path = "Stats.CratesDelivered", Jokes = {
				{ 0, "Return to sender?" },
				{ 1, "Slower than drones, but much cuter." },
				{ 50, "Five stars. Package only slightly crushed." },
				{ 500, "The postman wants your autograph." },
			} },
			{ Id = "discovered", Emoji = "📖", Name = "Influencers discovered", Path = "Discovered", Count = true, Jokes = {
				{ 0, "You follow nobody. Mysterious." },
				{ 1, "Your group chat is getting loud." },
				{ 50, "You can't remember all their names. They noticed." },
				{ 150, "You know more influencers than the Wi-Fi does." },
			} },
			{ Id = "cloudcatches", Emoji = "🎣", Name = "Things pulled out of clouds", Path = "Stats.CloudCatches", Jokes = {
				{ 0, "The fish have never heard of you." },
				{ 1, "Your fridge smells like weather." },
				{ 50, "Fish show their kids a photo of you." },
				{ 500, "The clouds are filing a complaint." },
			} },
			{ Id = "rebirths", Emoji = "🔄", Name = "Rebirths", Path = "Rebirths", Jokes = {
				{ 0, "Still on your first life. Cute." },
				{ 1, "You blew everything up. On purpose." },
				{ 5, "Your birthday cake is mostly candles." },
				{ 20, "Cats are jealous." },
			} },
			{ Id = "tower", Emoji = "🏆", Name = "Best Fame Tower floor", Path = "Stats.TowerBest", Jokes = {
				{ 0, "The elevator is broken. Try the stairs." },
				{ 1, "Nice view of the parking lot." },
				{ 10, "Your ears popped a little." },
				{ 50, "Planes say hi when they pass." },
			} },
			{ Id = "trades", Emoji = "🤝", Name = "Trades made", Path = "Stats.Trades", Jokes = {
				{ 0, "Trust issues?" },
				{ 1, "Both sides think they won." },
				{ 25, "You would trade your own shoes." },
			} },
		},
	},
	{
		Title = "THE EMBARRASSING PART",
		Rows = {
			{ Id = "stolen", Emoji = "😈", Name = "Influencers stolen", Path = "Stats.Steals", Jokes = {
				{ 0, "An honest citizen. How boring." },
				{ 1, "You call it borrowing." },
				{ 25, "Neighbors lock the gate when you wave." },
				{ 200, "Your face is on every fridge in town." },
			} },
			{ Id = "lost", Emoji = "🚨", Name = "Influencers lost to thieves", Path = "Stats.TimesRobbed", Jokes = {
				{ 0, "Not a single one. Suspiciously safe." },
				{ 1, "They said they were going out for milk." },
				{ 20, "Your base is basically a free buffet." },
				{ 100, "Thieves leave you thank-you notes." },
			} },
			{ Id = "pranks", Emoji = "🤡", Name = "Pranks pulled", Path = "Stats.Pranks", Jokes = {
				{ 0, "Suspiciously well behaved." },
				{ 1, "Your friends check their backs now." },
				{ 25, "The pie shop knows your order." },
				{ 200, "Toilet paper is sold out. Thanks to you." },
			} },
			{ Id = "redbutton", Emoji = "🔴", Name = "Presses of DO NOT PRESS", Path = "Stats.RedButton", Jokes = {
				{ 0, "You can read. Congratulations." },
				{ 1, "It clearly said no." },
				{ 10, "The guard has a photo of you in his bin." },
				{ 50, "The button dreams about your finger." },
				{ 250, "Signs are more of a suggestion to you." },
			} },
			{ Id = "rooms", Emoji = "🚪", Name = "Hidden rooms found", Path = "HiddenRooms", Count = true, Jokes = {
				{ 0, "There are hidden rooms? Nobody told you?" },
				{ 1, "Now you knock on every wall." },
				{ 4, "Dinosaurs, fridges, coffins. You check them all." },
				{ 7, "You found them all. The duck is not happy." },
			} },
			{ Id = "weirdfood", Emoji = "🌶️", Name = "Weird dishes eaten", Path = "Stats.WeirdFood", Jokes = {
				{ 0, "You bring your own sandwich everywhere." },
				{ 1, "Your stomach asked for a lawyer." },
				{ 25, "The chef named a table after you." },
				{ 200, "Doctors want to take a photo with you." },
			} },
			{ Id = "roasts", Emoji = "🔥", Name = "Roast battles won", Path = "Stats.RoastWins", Jokes = {
				{ 0, "You are too polite. The toaster likes that." },
				{ 1, "A duck in a wig knows your name." },
				{ 10, "Kitchen appliances whisper about you." },
				{ 50, "Even the fire alarm asks for autographs." },
			} },
			{ Id = "escapes", Emoji = "🚓", Name = "Police chases escaped", Path = "Stats.PoliceEscapes", Jokes = {
				{ 0, "You stop at every crossing. And wave." },
				{ 1, "The police wrote a song about you." },
				{ 20, "Deputy Doze has your poster at home." },
				{ 100, "They gave up and named a donut after you." },
			} },
			{ Id = "tickets", Emoji = "🧾", Name = "Joke tickets received", Path = "Stats.PoliceTickets", Jokes = {
				{ 0, "A clean record. Or very good brakes." },
				{ 1, "It looks nice on the fridge." },
				{ 20, "You collect them like stickers." },
				{ 100, "You paid for the new donut machine." },
			} },
			{ Id = "driven", Emoji = "🚗", Name = "Distance driven", Path = "Missions.DriveMeters", Format = "Meters", Jokes = {
				{ 0, "The car is just a decoration." },
				{ 1, "Turn signals used: 0." },
				{ 5_000, "The trees asked you to slow down." },
				{ 42_195, "A whole marathon, sitting down." },
				{ 500_000, "Are we there yet?" },
			} },
			{ Id = "ridden", Emoji = "🐴", Name = "Distance ridden on mounts", Path = "Mounts.Meters", Format = "Meters", Jokes = {
				{ 0, "The chicken is still waiting for you." },
				{ 1, "Your legs filed a complaint." },
				{ 5_000, "Even the llama is impressed." },
				{ 42_195, "A marathon. On an office chair." },
			} },
			{ Id = "races", Emoji = "🏁", Name = "Races finished", Path = "Races.Runs", Jokes = {
				{ 0, "You wave at the finish line from far away." },
				{ 1, "Technically a racing driver." },
				{ 20, "The checkpoints know your name." },
				{ 100, "Sponsors would call, but you never slow down." },
			} },
			{ Id = "walked", Emoji = "👟", Name = "Distance on foot", Path = "Stats.WalkMeters", Format = "Meters", Jokes = {
				{ 0, "Legs still in the original packaging." },
				{ 1, "Your step counter is so proud." },
				{ 5_000, "You do know there are cars, right?" },
				{ 42_195, "A marathon. Nobody gave you a medal." },
			} },
			{ Id = "still", Emoji = "⏳", Name = "Time spent standing still", Path = "Stats.StillSeconds", Format = "Seconds", Jokes = {
				{ 0, "Always on the move. Relax a little." },
				{ 60, "It goes up while you read this." },
				{ 1_800, "Pigeons think you are a statue." },
				{ 18_000, "A museum called. They want you back." },
				{ 180_000, "You have grown roots." },
			} },
			{ Id = "falls", Emoji = "☁️", Name = "Falls off the map", Path = "Stats.VoidFalls", Jokes = {
				{ 0, "Gravity is waiting for you." },
				{ 1, "You were just checking if there is a bottom." },
				{ 10, "The clouds know you by name." },
				{ 50, "Bridges are the flat things. Try one." },
				{ 200, "At this point it is a hobby." },
			} },
			{ Id = "knocked", Emoji = "💀", Name = "Times knocked down", Path = "Stats.KnockedDown", Jokes = {
				{ 0, "Untouchable. For now." },
				{ 1, "You were testing the floor." },
				{ 25, "The floor gave you a loyalty card." },
				{ 200, "You and the floor are getting married." },
			} },
			{ Id = "caught", Emoji = "💬", Name = "Caught by haters", Path = "ViralRun.Caught", Jokes = {
				{ 0, "They can't even read your name tag." },
				{ 1, "They only wanted to leave a comment." },
				{ 20, "Your haters are your biggest fans." },
			} },
		},
	},
}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and math.abs(n) < math.huge
end

-- value of one row, 0 when the save doesn't have it yet
function PlayerStats.Read(snapshot: any, def: Def): number
	local v = snapshot
	for key in string.gmatch(def.Path, "[^%.]+") do
		if type(v) ~= "table" then
			return 0
		end
		v = v[key]
	end
	if def.Count then
		local n = 0
		if type(v) == "table" then
			for _ in v do
				n += 1
			end
		end
		return n
	end
	return if finite(v) then math.max(0, math.floor(v)) else 0
end

local function duration(seconds: number): string
	local minutes = seconds // 60
	if minutes < 1 then
		return string.format("%ds", seconds)
	elseif minutes < 60 then
		return string.format("%dm %02ds", minutes, seconds % 60)
	end
	return string.format("%sh %02dm", Config.FormatNumber(minutes // 60), minutes % 60)
end

function PlayerStats.Format(def: Def, value: number): string
	if def.Format == "Money" then
		return "$" .. Config.FormatNumber(value)
	elseif def.Format == "Meters" then
		if value < 1_000 then
			return string.format("%d m", value)
		elseif value < 1_000_000 then
			return string.format("%.1f km", value / 1_000)
		end
		return Config.FormatNumber(value / 1_000) .. " km"
	elseif def.Format == "Seconds" then
		return duration(value)
	elseif def.Format == "Minutes" then
		if value < 60 then
			return string.format("%d min", value)
		end
		return duration(value * 60)
	end
	return Config.FormatNumber(value)
end

function PlayerStats.Joke(def: Def, value: number): string
	local text = ""
	for _, joke in def.Jokes do
		if value >= joke[1] then
			text = joke[2]
		end
	end
	return text
end

return PlayerStats
