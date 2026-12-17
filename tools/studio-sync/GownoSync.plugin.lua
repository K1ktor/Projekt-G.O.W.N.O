--!nocheck
-- GownoSync: mirrors the repo's scripts (served by tools/studio-sync/server.py)
-- into the open place, in Edit mode, automatically. After a git pull the
-- new code shows up in Studio within a few seconds, no clicks needed.
-- Acts only on places that have ServerScriptService.Server and
-- ReplicatedStorage.Shared (i.e. this game), so other places are untouched.

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ScriptEditorService = game:GetService("ScriptEditorService")
local ChangeHistoryService = game:GetService("ChangeHistoryService")

if not RunService:IsEdit() then
	return
end

local URL = "http://localhost:34873/state?since="
local POLL = 2
local lastHash = ""
local warnedOffline = false
local announced = false

local function isThisGame()
	local sss = game:GetService("ServerScriptService")
	local rs = game:GetService("ReplicatedStorage")
	return sss:FindFirstChild("Server") ~= nil and rs:FindFirstChild("Shared") ~= nil
end

local function setSource(inst, src)
	if inst.Source == src then
		return false
	end
	local ok = pcall(function()
		ScriptEditorService:UpdateSourceAsync(inst, function()
			return src
		end)
	end)
	if not ok then
		inst.Source = src
	end
	return true
end

local changed = 0

local function mirror(parent, desired)
	local wanted = {}
	for _, node in desired do
		wanted[node.name] = node
		local existing = parent:FindFirstChild(node.name)
		if existing and existing.ClassName ~= node.class then
			existing:Destroy()
			existing = nil
			changed += 1
		end
		if not existing then
			existing = Instance.new(node.class)
			existing.Name = node.name
			existing.Parent = parent
			changed += 1
		end
		if node.class == "Folder" then
			mirror(existing, node.children or {})
		elseif setSource(existing, node.source) then
			changed += 1
		end
	end
	for _, child in parent:GetChildren() do
		if not wanted[child.Name] and (child:IsA("LuaSourceContainer") or child:IsA("Folder")) then
			child:Destroy()
			changed += 1
		end
	end
end

local function resolveRoot(path)
	local inst = game:GetService(path[1])
	for i = 2, #path do
		local nxt = inst:FindFirstChild(path[i])
		if not nxt then
			nxt = Instance.new("Folder")
			nxt.Name = path[i]
			nxt.Parent = inst
		end
		inst = nxt
	end
	return inst
end

local function applyProperties(list)
	for _, entry in list or {} do
		local okSvc, svc = pcall(game.GetService, game, entry.service)
		if okSvc and svc then
			for prop, value in entry.properties do
				local okGet, current = pcall(function()
					return svc[prop]
				end)
				if okGet and current ~= value then
					local okSet, err = pcall(function()
						svc[prop] = value
					end)
					if okSet then
						changed += 1
					else
						warn(("[GownoSync] can't set %s.%s: %s"):format(entry.service, prop, tostring(err)))
					end
				end
			end
		end
	end
end

local function apply(roots, properties)
	changed = 0
	local rec = ChangeHistoryService:TryBeginRecording("GownoSync")
	local ok, err = pcall(function()
		for _, root in roots do
			mirror(resolveRoot(root.path), root.children)
		end
		applyProperties(properties)
	end)
	if rec then
		ChangeHistoryService:FinishRecording(rec, Enum.FinishRecordingOperation.Commit)
	end
	if not ok then
		warn("[GownoSync] sync error: " .. tostring(err))
		return false
	end
	if changed > 0 then
		print(("[GownoSync] Studio zaktualizowane z plików (%d zmian)"):format(changed))
	end
	return true
end

task.spawn(function()
	while true do
		if isThisGame() then
			if not announced then
				announced = true
				print("[GownoSync] aktywny (" .. URL .. ")")
			end
			local ok, res = pcall(function()
				return HttpService:GetAsync(URL .. lastHash, true)
			end)
			if ok then
				warnedOffline = false
				local okDecode, data = pcall(HttpService.JSONDecode, HttpService, res)
				if okDecode and type(data) == "table" and data.changed and data.roots then
					if apply(data.roots, data.properties) then
						lastHash = data.hash
					end
				end
			elseif not warnedOffline then
				warnedOffline = true
				warn("[GownoSync] brak serwera synchronizacji (" .. URL .. "): " .. tostring(res))
			end
		end
		task.wait(POLL)
	end
end)
