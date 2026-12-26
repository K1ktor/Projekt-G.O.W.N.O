--!strict
-- Headlines of VIRALO NEWS (Services/NewsService). Rules for new ones:
--   * the joke is on the reporter, the crates or the town, never on the player who is named,
--   * a player who lost something is never named,
--   * short: with a 20-letter nick it still has to fit on the screen (tests/news_test checks 120 letters).
-- {p} = player, {i} = influencer, {r} = rarity, {c} = crate, {n} = number / time, {t} = race track.
export type Kind = { Tag: string, Priority: number, Lines: { string } }

local NewsLines = {}

NewsLines.Kinds = {
	secret = { Tag = "SECRET SCOOP", Priority = 4, Lines = {
		"{p} found {i}! Our reporter fainted, got up, and fainted again",
		"{i} is real and lives with {p} now. Scientists ask for a selfie",
		"{p} opens {c}, finds {i}. The whole newsroom is screaming",
	} },
	drop = { Tag = "BREAKING", Priority = 2, Lines = {
		"{i} jumps out of {c}, picks {p} as new best friend",
		"{p} says the trick to a {r} drop is 'opening the box'. Experts take notes",
		"{i} spent weeks inside {c}. First words to {p}: 'Any snacks?'",
		"Neighbors heard a loud 'LET'S GOOO' near {c}. It was {p}",
		"{p} pulls {i}. Local four-leaf clovers ask for an autograph",
	} },
	rebirth = { Tag = "BIG BANG", Priority = 3, Lines = {
		"That boom was not thunder. {p} is on Rebirth {n}!",
		"{p} starts over on purpose, looks cooler than before. Rebirth {n}!",
		"Rebirth {n} for {p}. Birds near the blast now have better haircuts",
		"{p} turned it off and on again. It worked! Rebirth {n}",
	} },
	steal = { Tag = "CRIME DESK", Priority = 2, Lines = {
		"{i} moves in with {p}. The moving truck was very, very quiet",
		"Sneaky! {p} walks out with {i}. Cameras only filmed a cool pose",
		"{p} borrowed {i}. Return date: 'we'll see'",
		"{i} changes address overnight, gives {p}'s base five stars",
		"Detectives ask {p} about {i}. Answer: 'It followed me home'",
	} },
	crown = { Tag = "ROYAL NEWS", Priority = 2, Lines = {
		"{p} has the crown! Royal duties today: run in circles",
		"All hail {p}! The throne is on order, please keep running",
		"{p} takes the crown. The duck pond sends its best wishes",
	} },
	crownEnd = { Tag = "ROYAL NEWS", Priority = 2, Lines = {
		"The crown changed heads {n} times today. It would like a nap",
		"{n} rulers in one Crown Clash. History teachers are in tears",
		"Crown Clash is over: {n} owners, one very dizzy crown",
	} },
	tower = { Tag = "SPORTS", Priority = 1, Lines = {
		"{p} reaches floor {n} of the Fame Tower. The elevator is still broken",
		"Floor {n}! {p} can now see their house from the Fame Tower",
		"{p} clears floor {n} and waves at a passing airship",
	} },
	fish = { Tag = "FISHING CORNER", Priority = 2, Lines = {
		"{p} pulls {i} out of a cloud. Rain is now 40% scales",
		"{i} caught by {p}! It asks for a towel and an agent",
		"Scientists said {i} was made up. {p} brought it to the office",
	} },
	concert = { Tag = "MUSIC CORNER", Priority = 2, Lines = { -- {i} = the band, {n} = hype in %
		"{i} rocks the concert stage: {n}% hype, one lost sock",
		"Critics on {i}: 'Loud'. The {n}% hype meter agrees",
		"{i} plays a sold-out show. Tickets were free, but still",
		"Our reporter danced to {i} and now needs a new knee",
	} },
	roast = { Tag = "ROAST PIT", Priority = 2, Lines = { -- {p} = the winner, {n} = points
		"{p} wins a roast battle with {n} points. The ducks are speechless",
		"{n} points for {p} at the Roast Pit. A toaster took notes",
		"Quackers the judge gives {p} {n} points and half a sandwich",
	} },
	flex = { Tag = "RICH PEOPLE", Priority = 3, Lines = {
		"{p} buys something huge for the front yard. Neighbors now need sunglasses",
		"Shopping trip of the day: {p} asked 'do you have it bigger?'",
		"{p} has too much money and a front yard. Things got shiny",
	} },
	moon = { Tag = "SPACE NEWS", Priority = 3, Lines = {
		"The moon looks a lot like {p} tonight. Astronomers are confused",
		"{p} is on the moon. Well, the face is. The rest is still here",
		"Wolves politely ask {p} to smile less brightly",
	} },
	fusion = { Tag = "SCIENCE", Priority = 2, Lines = {
		"{p} puts two influencers in a machine, gets {i}. The machine wants a raise",
		"{i} is one person now. The other shoe size is still being discussed",
	} },
	boss = { Tag = "CRAB ALERT", Priority = 3, Lines = {
		"King Crabarazzi is beaten! MVP {p} signs autographs, the crab signs too",
		"{p} leads the town to victory. Giant crab walks home, sideways",
	} },
	race = { Tag = "TRAFFIC", Priority = 2, Lines = {
		"New record on {t}: {p} in {n}. Our speed camera asks for a slow replay",
		"{p} flies through {t} in {n}. Traffic cones are standing up and clapping",
	} },
	police = { Tag = "WEE-WOO", Priority = 2, Lines = {
		"{p} loses the police for {n} seconds. The police would like its hat back",
		"Deputy Doze on {p}: 'I almost had a nap, then I almost had them'",
	} },
	firework = { Tag = "BREAKING NOISE", Priority = 1, Lines = {
		"{p} launches a {i}. Dogs, cats and the mayor are under the bed",
		"Night shift at the clouds complains: {p} and that {i} again",
		"{i} by {p} seen from three islands. Pilots clap",
	} },
	room = { Tag = "LOST & FOUND", Priority = 1, Lines = {
		"{p} walked into a wall and came out on the other side. We are asking the wall",
		"{p} found a hidden room! Our reporter is still looking for the door",
		"Hidden room is not hidden anymore. {p} says: 'I just leaned on it'",
	} },
	market = { Tag = "SHADY BUSINESS", Priority = 1, Lines = {
		"Man in dark glasses near the Crate Market says he is 'just a lamp'",
		"Mysterious Dealer is back in town. Nobody saw anything, everybody is shopping",
	} },
	join = { Tag = "LOCAL NEWS", Priority = 0, Lines = {
		"{p} arrives in town! The welcome cake was a crate all along",
		"{p} has landed. The internet is 12% louder already",
		"Red carpet rolled out for {p}. It is actually a very long towel",
	} },
} :: { [string]: Kind }

-- shown when nothing happened for a while; no players in these
NewsLines.Quiet = {
	{ "WEATHER", "Today: sunny with a chance of falling crates" },
	{ "WEATHER", "Clouds below, clouds above. Our weatherman wants a raise" },
	{ "LOCAL NEWS", "Ducks at the pond start a channel, already have more fans than us" },
	{ "LOCAL NEWS", "Crate Market open 24/7. Staff asks what 'sleep' means" },
	{ "LOCAL NEWS", "Ferris wheel goes round again. Critics call it 'predictable'" },
	{ "SCIENCE", "Study: standing still makes you glow. Couch owners were right" },
	{ "SCIENCE", "Scientists open a crate, find a smaller scientist" },
	{ "TRAFFIC", "Scooter parked on a ferris wheel. Owner says 'long story'" },
	{ "TRAFFIC", "All roads clear, except the one with the T-Rex" },
	{ "FOOD", "Noodle truck runs out of noodles, now sells very thin soup" },
	{ "FOOD", "Giant donut on the hub is not food. We checked. Twice" },
	{ "SPORTS", "Lava Rift swimming contest cancelled for obvious reasons" },
	{ "OPINION", "Is your base too neon? Our experts say there is no such thing" },
	{ "SORRY", "Yesterday we wrote that the moon is a crate. We are still checking" },
}

return NewsLines
