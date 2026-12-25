--!strict
-- Retinue: the pure part of "your best influencers run behind you" (numbers in Config.Retinue).
-- The server encodes the list into one player attribute, Retinue.client decodes and draws it.
local Config = require(script.Parent.Config)
local Closet = require(script.Parent.Closet)

local Retinue = {}

export type Entry = { Id: string, Mutation: string, Stars: number, Wear: Closet.Wear? }

-- Places behind the leader: X = right, Z = back (studs). The middle stays free, so your own retinue
-- does not stand between the camera and your character.
Retinue.Slots = {
	Vector3.new(4.2, 0, 4),
	Vector3.new(-4.2, 0, 4),
	Vector3.new(7.2, 0, 7.5),
}

-- records are sorted best first (InfluencerService.GetPlaced); wearOf(uid) = what they wear (Closet.WearOf)
-- max = how many (default: the places behind the player); concerts send bigger groups
function Retinue.Encode(records: { any }, wearOf: ((any) -> Closet.Wear?)?, max: number?): string
	local out = {}
	for i = 1, math.min(#records, max or math.min(Config.Retinue.Count, #Retinue.Slots)) do
		local r = records[i]
		out[i] = `{r.Id}|{r.Mutation or "Normal"}|{Config.StarsFromCopies(r.Copies)}|{Closet.Encode(if wearOf then wearOf(r.Uid) else nil)}`
	end
	return table.concat(out, ";")
end

function Retinue.Decode(text: any, max: number?): { Entry }
	local out: { Entry } = {}
	if type(text) ~= "string" then
		return out
	end
	for _, item in string.split(text, ";") do
		local f = string.split(item, "|")
		if #f == 4 and Config.Influencers[f[1]] and #out < (max or #Retinue.Slots) then
			table.insert(out, { Id = f[1], Mutation = f[2], Stars = tonumber(f[3]) or 1, Wear = Closet.Decode(f[4]) })
		end
	end
	return out
end

-- World XZ of a slot. forward = flat unit vector the leader runs along.
function Retinue.SlotPosition(leader: Vector3, forward: Vector3, slot: number): Vector3
	local o = Retinue.Slots[slot]
	local right = Vector3.new(-forward.Z, 0, forward.X)
	return leader + right * o.X - forward * o.Z
end

-- Only the character (no studio set), feet at y = 0, scaled. Returns the new spec and its height.
function Retinue.FigureSpec(spec: any, scale: number): (any, number)
	local floor, top = spec.floor or math.huge, -math.huge
	local kept = {}
	for _, ps in spec.parts do
		if ps.g ~= "set" then
			table.insert(kept, ps)
			if not spec.floor then
				floor = math.min(floor, ps.p[2] - ps.size[2] / 2)
			end
			top = math.max(top, ps.p[2] + ps.size[2] / 2)
		end
	end
	local parts = {}
	for i, ps in kept do
		local c = table.clone(ps)
		c.size = { ps.size[1] * scale, ps.size[2] * scale, ps.size[3] * scale }
		c.p = { ps.p[1] * scale, (ps.p[2] - floor) * scale, ps.p[3] * scale }
		parts[i] = c
	end
	return { id = spec.id, title = spec.title, parts = parts }, if #kept > 0 then (top - floor) * scale else 0
end

return Retinue
