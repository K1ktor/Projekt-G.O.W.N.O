--!nonstrict
-- Horns: car horns the player picks in the Garage (UI/HornPicker). All free. One horn per player for every car,
-- saved in data.Horn. AudioService plays it for everyone nearby. Sound = key of Sounds.Library.
local Horns = {}

Horns.Default = "stock"
Horns.List = {
	{ Id = "stock", Text = "NORMAL", Emoji = "🚗", Sound = "Horn", BigSound = "TruckHorn" }, -- BigSound: cars that carry a lot
	{ Id = "tiny", Text = "TINY TOOT", Emoji = "🐜", Sound = "HornTiny" },
	{ Id = "clown", Text = "CLOWN", Emoji = "🤡", Sound = "HornClown" },
	{ Id = "duck", Text = "SQUEAKY DUCK", Emoji = "🦆", Sound = "HornDuck" },
	{ Id = "fart", Text = "FART", Emoji = "💨", Sound = "HornFart" },
	{ Id = "ship", Text = "BIG SHIP", Emoji = "🚢", Sound = "HornShip" },
	{ Id = "fanfare", Text = "TA-DAAA", Emoji = "🎺", Sound = "HornFanfare" },
	{ Id = "fail", Text = "EPIC FAIL", Emoji = "😭", Sound = "HornDisaster" },
	{ Id = "oof", Text = "OOF OOF OOF", Emoji = "🤕", Sound = "HornOof" },
	{ Id = "rich", Text = "KA-CHING", Emoji = "💸", Sound = "HornRich" },
	{ Id = "laser", Text = "PEW PEW", Emoji = "👽", Sound = "HornLaser" },
	{ Id = "rex", Text = "T-REX", Emoji = "🦖", Sound = "RexRoar" },
}

local byId = {}
for _, h in Horns.List do
	byId[h.Id] = h
end

function Horns.Has(id: any): boolean
	return type(id) == "string" and byId[id] ~= nil
end

-- An unknown id (old save, removed horn) = the normal horn
function Horns.Get(id: any): any
	return if Horns.Has(id) then byId[id] else byId[Horns.Default]
end

return Horns
