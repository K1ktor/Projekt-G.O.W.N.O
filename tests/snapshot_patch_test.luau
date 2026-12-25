-- PlayerSnapshot is sent in patches: the client must always end up with exactly what the server has.
-- Run from the repo root: lune run tests/snapshot_patch_test
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")

local failed = false
local function check(ok: any, msg: string)
	print((if ok then "ok   " else "FAIL ") .. msg)
	failed = failed or not ok
end
local Patch = luau.load(luau.compile(fs.readFile("src/shared/SnapshotPatch.luau")), { debugName = "SnapshotPatch" })()
local function size(v: any): number
	return #serde.encode("json", v)
end
local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end
-- what a remote does: the client gets its own copy
local function wire(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = wire(x)
	end
	return out
end

-- the live data of a player in the middle of the game; BuildSnapshot passes these tables on without copying
local data: any = { Cash = 1000, Pending = 0, TotalEarned = 5000, Influencers = {}, Discovered = {}, Stats = { Steals = 1 }, Base = { hq = 3 }, Settings = { SfxMuted = false } }
for i = 1, 60 do
	data.Influencers["uid" .. i] = { Uid = "uid" .. i, Id = "influencer_" .. i, Mutation = "Normal", Copies = 1 }
	data.Discovered["influencer_" .. i] = true
end
local function build(): any
	local s = table.clone(data)
	s.ServerTime = 1
	return s
end

local sent = {}
Patch.Diff(sent, build())
local client = wire(build())
local full = size(client)
local function push(): (number, any, any)
	local patch, gone = Patch.Diff(sent, build())
	local old = client
	client = Patch.Merge(client, wire(patch), wire(gone))
	return size(patch), patch, old
end

data.Cash += 50
data.TotalEarned += 50
local bytes, patch, old = push()
check(same(client, build()), "income tick arrives")
check(patch.Influencers == nil and patch.Cash == 1050, "and carries only the money")
check(old.Cash == 1000, "the old snapshot is untouched, listeners compare with it")
print(string.format("income tick: %d bytes instead of %d", bytes, full))

data.Influencers.uid5.Copies = 2 -- changed inside the live table
push()
check(same(client, build()) and client.Influencers.uid5.Copies == 2, "a change deep inside arrives")
data.Influencers.uid7 = nil
data.Influencers.uid61 = { Uid = "uid61", Id = "x", Mutation = "Gold", Copies = 1 }
push()
check(same(client, build()), "a stolen and a new influencer arrive")
data.ShieldUntil = 99
push()
data.ShieldUntil = nil
push()
check(client.ShieldUntil == nil and same(client, build()), "a field that disappears is removed")
local n = push()
check(n <= 2, "nothing changed = empty patch")
process.exit(if failed then 1 else 0)
