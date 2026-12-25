-- Pranks: cheap gadgets to tease other players (PrankService, UI/Pranks). You pay per use, nothing is saved or stocked.
-- Harmless on purpose: no knock-out, no lost cash, crates or influencers, only a small hop, a funny look and a sound.
--   Kind = "Ground" (lies at your feet until somebody walks in), "Player" (nearest player), "Base" (somebody's base)
local Pranks = {}

export type Prank = { Id: string, Name: string, Emoji: string, Text: string, Price: number, Kind: string, Color: Color3 }

Pranks.List = {
	{ Id = "cushion", Name = "Whoopee Cushion", Emoji = "💨", Text = "Leave it on the ground. Wait. Listen.", Price = 100, Kind = "Ground", Color = Color3.fromRGB(255, 110, 170) },
	{ Id = "sign", Name = "Kick Me Sign", Emoji = "🦶", Text = "Goes on their back. Everyone can kick!", Price = 250, Kind = "Player", Color = Color3.fromRGB(255, 190, 50) },
	{ Id = "pie", Name = "Cream Pie", Emoji = "🥧", Text = "Right in the face of the nearest player.", Price = 500, Kind = "Player", Color = Color3.fromRGB(240, 130, 60) },
	{ Id = "crate", Name = "Fake Crate", Emoji = "🤡", Text = "Looks like loot. A clown lives inside.", Price = 1_000, Kind = "Ground", Color = Color3.fromRGB(150, 90, 255) },
	{ Id = "paper", Name = "Toilet Paper", Emoji = "🧻", Text = "Wrap the base you are standing at.", Price = 2_500, Kind = "Base", Color = Color3.fromRGB(70, 170, 240) },
} :: { Prank }

Pranks.ById = {} :: { [string]: Prank }
for _, p in Pranks.List do
	Pranks.ById[p.Id] = p
end

Pranks.Gap = 6 -- s between two pranks of one player
Pranks.VictimRest = 60 -- s nobody can prank the same person again
Pranks.PairRest = 180 -- s the same prankster can't get the same person again
Pranks.BaseRest = 300 -- s one base stays clean after a wrap

Pranks.Reach = 14 -- studs to the target of sign and pie
Pranks.BaseReach = 25 -- studs outside a base from which paper still flies over
Pranks.PropLife = 120 -- s things on the ground wait for somebody
Pranks.PropMax = 2 -- things on the ground per prankster
Pranks.PropGap = 12 -- studs between two of them
Pranks.Trigger = { cushion = 3, crate = 6 } -- studs

Pranks.SignSeconds = 60
Pranks.SignKicks = 5 -- then it falls off
Pranks.KickGap = 3 -- s between two kicks
Pranks.KickReach = 9
Pranks.PieSeconds = 15
Pranks.PieFlight = 0.3
Pranks.PaperSeconds = 75
Pranks.Hop = { Fart = 26, Kick = 38, Pop = 30 } -- studs/s straight up; a normal jump is 50

Pranks.KickTag = "KickMePrompt" -- the prompt on a sign
Pranks.CrateTag = "PrankCrate" -- a fake crate, new players don't get to see it

-- Player attributes of people who are in the middle of something. Mini-games with an entry in Shared/SpecialArea
-- are covered already.
Pranks.Busy = {
	"CloudClimbStartAt", "SoupItems", "InBossFight", "Fishing", "RaceLobby", "OnFerry", "InHotel",
	"CarryingInfluencer", "CarryingOwn", "CarryingSwellCrate",
}

return Pranks
