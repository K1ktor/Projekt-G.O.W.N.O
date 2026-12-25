--!strict
-- Sends only the fields of the PlayerSnapshot that changed. Every player with income gets a DataUpdate each second,
-- and the whole snapshot (all influencers, the Index, the base, prices) was packed, sent and unpacked every time.
-- Server: DataService.Push. Client: client/PlayerData. Test: lune run tests/snapshot_patch_test
local SnapshotPatch = {}

local function copy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = copy(x)
	end
	return out
end

local function same(a: any, b: any): boolean
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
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

-- `sent` = what the client has (own copies, updated here). Returns the changed fields and the names of removed ones.
function SnapshotPatch.Diff(sent: { [string]: any }, snap: { [string]: any }): ({ [string]: any }, { string })
	local patch, gone = {}, {}
	for k, v in snap do
		if not same(v, sent[k]) then
			patch[k] = v
			sent[k] = copy(v)
		end
	end
	for k in sent do
		if snap[k] == nil then
			table.insert(gone, k)
		end
	end
	for _, k in gone do
		sent[k] = nil
	end
	return patch, gone
end

-- A new snapshot table: listeners keep the old one to compare with.
function SnapshotPatch.Merge(old: { [string]: any }, patch: { [string]: any }, gone: { string }): { [string]: any }
	local new = table.clone(old)
	for k, v in patch do
		new[k] = v
	end
	for _, k in gone do
		new[k] = nil
	end
	return new
end

return SnapshotPatch
