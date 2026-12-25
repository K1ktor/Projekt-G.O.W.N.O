-- Disguises: objects a player can turn into. Standing still = a normal prop, moving = the prop runs on two little legs.
-- Looks only. Bought once for cash, kept forever (data.Disguises = { Owned = { [id] = true } }), never lost.
-- Rules (who may wear one and what makes it pop off): DisguiseService. Models: Models/DisguiseModels.
-- Drawn by Disguises.client, picked in UI/Disguise.
local Disguises = {}

-- Hop = studs up and down while running, Tilt = wobble in radians
export type Def = { Id: string, Name: string, Emoji: string, Price: number, Hop: number, Tilt: number }

Disguises.List = {
	{ Id = "box", Name = "Cardboard Box", Emoji = "📦", Price = 2_500, Hop = 0.35, Tilt = 0.1 },
	{ Id = "plant", Name = "Potted Plant", Emoji = "🪴", Price = 40_000, Hop = 0.25, Tilt = 0.22 },
	{ Id = "trash", Name = "Trash Can", Emoji = "🗑️", Price = 300_000, Hop = 0.2, Tilt = 0.18 },
	{ Id = "hydrant", Name = "Fire Hydrant", Emoji = "🚒", Price = 2_000_000, Hop = 0.7, Tilt = 0.06 },
	{ Id = "toilet", Name = "Toilet", Emoji = "🚽", Price = 15_000_000, Hop = 0.3, Tilt = 0.14 },
	{ Id = "vending", Name = "Vending Machine", Emoji = "🥤", Price = 120_000_000, Hop = 0.15, Tilt = 0.12 },
	{ Id = "crate", Name = "Totally A Crate", Emoji = "🎁", Price = 1_000_000_000, Hop = 0.5, Tilt = 0.1 },
	{ Id = "gnome", Name = "Golden Gnome", Emoji = "🧙", Price = 10_000_000_000, Hop = 0.9, Tilt = 0.2 },
} :: { Def }

Disguises.ById = {} :: { [string]: Def }
for _, def in Disguises.List do
	Disguises.ById[def.Id] = def
end

-- Seconds until the next disguise
Disguises.SwitchGap = 1 -- took it off, or changes to another one
Disguises.FightGap = 5 -- drew a weapon
Disguises.HitGap = 10 -- was hit, tried to steal, or just had stolen loot

-- The tell: even a prop that stands still opens its eyes for a moment. Same moment on every screen.
Disguises.PeekEvery = 9
Disguises.PeekSeconds = 0.7
function Disguises.Peeking(userId: number, serverTime: number): boolean
	return (serverTime + userId % 97) % Disguises.PeekEvery < Disguises.PeekSeconds
end

-- data or snapshot
function Disguises.Owns(data: any, id: string): boolean
	local save = type(data) == "table" and data.Disguises
	return type(save) == "table" and type(save.Owned) == "table" and save.Owned[id] == true
end

return Disguises
