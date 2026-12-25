-- HiddenTrophies: silly things worth a trophy, listed in Trophies -> HIDDEN. Until a player does one, they only see its
-- Hint. (Not called "secret": Secret is an influencer rarity.)
-- The rules that notice each one are in HiddenTrophyService, rewards in Config.HiddenTrophies.
-- Ids are saved in data.HiddenTrophies.Found: only append, never rename.
local HiddenTrophies = {}

export type Def = { Id: string, Emoji: string, Name: string, Hint: string, Desc: string }

HiddenTrophies.List = {
	-- the cat
	{ Id = "wrong_house", Emoji = "🐈", Name = "Wrong House", Hint = "It purred. It never asked who you are.", Desc = "Pet a cat in somebody else's base" },
	{ Id = "cat_person", Emoji = "🐾", Name = "Crazy Cat Person", Hint = "One is never enough. Neither is ten.", Desc = "Pet cats 25 times" },
	{ Id = "priorities", Emoji = "😼", Name = "Priorities", Hint = "The alarm can wait. Somebody needs scratches.", Desc = "Pet a cat while carrying a stolen influencer" },
	-- cars
	{ Id = "porcelain", Emoji = "🚽", Name = "Family Reunion", Hint = "The golden one misses its big white cousin.", Desc = "Drive the Golden Throne to the giant toilet on the hub" },
	{ Id = "duck_soup", Emoji = "🦆", Name = "Duck Soup", Hint = "The cook asked for a duck. A big one.", Desc = "Drive the Quackmobile up to Mudrick's pot" },
	{ Id = "going_home", Emoji = "🛸", Name = "Going Home", Hint = "Totally not from there. Totally.", Desc = "Fly the Totally Not A UFO around Cheese Moon" },
	{ Id = "aisle_five", Emoji = "🛒", Name = "Cleanup on Aisle 5", Hint = "Somebody should return this to the store.", Desc = "Drive the Runaway Cart to the Crate Market" },
	{ Id = "airbag", Emoji = "🪂", Name = "Airbag Test", Hint = "The road ends. You don't.", Desc = "Fall off the map in your car" },
	{ Id = "reverse", Emoji = "🔄", Name = "Objects in Mirror", Hint = "Who needs a windshield anyway?", Desc = "Drive 200 m in reverse without going forward" },
	{ Id = "road_rage", Emoji = "📢", Name = "Road Rage", Hint = "They heard you the first 14 times.", Desc = "Honk 15 times in 40 seconds" },
	{ Id = "valet", Emoji = "🚗", Name = "Free Parking", Hint = "Nice driveway. Whose is it?", Desc = "Leave your car in somebody else's base and walk away" },
	{ Id = "sunday_driver", Emoji = "🐌", Name = "Sunday Driver", Hint = "It's not about winning. Clearly.", Desc = "Finish a race too slow for any medal" },
	-- emotes
	{ Id = "dance_king", Emoji = "🦀", Name = "Dance Battle", Hint = "Weapons are for people without rhythm.", Desc = "Dance in the arena while King Crabarazzi fights" },
	{ Id = "hot_moves", Emoji = "🌋", Name = "Hot Moves", Hint = "The floor is lava. The dance floor too.", Desc = "Dance on Lava Rift while the volcano erupts" },
	{ Id = "nice_doggy", Emoji = "🦖", Name = "Nice Doggy", Hint = "Say hello to somebody with very short arms.", Desc = "Wave at the T-Rex" },
	{ Id = "not_cool", Emoji = "😂", Name = "Not Cool", Hint = "They fell. You had one job: don't.", Desc = "Laugh next to somebody who was just knocked down" },
	{ Id = "tough_crowd", Emoji = "🍅", Name = "Tough Crowd", Hint = "Not everybody likes your dance.", Desc = "Get knocked down in the middle of an emote" },
	{ Id = "flash_mob", Emoji = "🕺", Name = "Flash Mob", Hint = "Three bodies, one brain cell.", Desc = "Do the same dance with 2 other players next to you" },
	-- everything else
	{ Id = "frequent_faller", Emoji = "☁️", Name = "Frequent Faller", Hint = "Again! Again! Again!", Desc = "Fall off the islands 3 times in 2 minutes" },
	{ Id = "couch_potato", Emoji = "💨", Name = "It Wasn't Me", Hint = "A couch for two. For a moment.", Desc = "Launch somebody off the hub couch by sitting next to them" },
	{ Id = "broke", Emoji = "💸", Name = "Rich Yesterday", Hint = "All those millions, and not enough for gum.", Desc = "Have less than $100 after earning $1M in total" },
	{ Id = "uniform", Emoji = "🎩", Name = "Dress Code", Hint = "One hat is fashion. Five is a policy.", Desc = "Put the same hat on 5 influencers" },
	{ Id = "house_guest", Emoji = "👀", Name = "Just Looking", Hint = "No, thanks, I'm only browsing. For a whole minute.", Desc = "Hang out in somebody else's base for 60 seconds without stealing" },
	{ Id = "left_feet", Emoji = "🎣", Name = "Two Left Feet", Hint = "The clouds have a shoe for you. And another one. Oh no.", Desc = "Fish out the Left Flip-Flop twice" },
	{ Id = "show_off", Emoji = "👑", Name = "Show-Off", Hint = "Everybody is after your hat. Take your time.", Desc = "Dance while wearing the crown in Crown Clash" },
	{ Id = "poke", Emoji = "👉", Name = "Stop Poking It", Hint = "Please do not touch the trophies.", Desc = "Poke a locked trophy 10 times" },
} :: { Def }

HiddenTrophies.ById = {} :: { [string]: Def }
for _, def in HiddenTrophies.List do
	HiddenTrophies.ById[def.Id] = def
end
HiddenTrophies.Total = #HiddenTrophies.List

-- found ones that still exist, from data.HiddenTrophies or the snapshot
function HiddenTrophies.Count(save: any): number
	local found = type(save) == "table" and save.Found
	local n = 0
	for id in if type(found) == "table" then found else {} do
		if HiddenTrophies.ById[id] then
			n += 1
		end
	end
	return n
end

return HiddenTrophies
