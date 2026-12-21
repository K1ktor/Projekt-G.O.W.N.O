--!nonstrict
-- DomainBots: test opponents for Domain Clash (dev/test only, spawned in the showroom by Showroom.server).
-- A bot is any Model tagged "DomainClashBot" with a Humanoid + HumanoidRootPart and attributes:
--   BotUserId (negative number, unique), Level, BotTps (taps per second), BotMode ("passive" | "aggressive").
-- DomainClashService and DomainClash.client treat bots like players through a small proxy table that
-- has the few Player fields they use: UserId, DisplayName, Name, Character, Parent (= Players while the
-- bot model exists), GetAttribute / SetAttribute (forwarded to the model) and IsBot = true.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local DomainBots = {}
DomainBots.Tag = "DomainClashBot"

local proxies: { [Model]: any } = {}

local Proxy = {}
Proxy.__index = function(self, key)
	if key == "Parent" then
		local m = rawget(self, "Character")
		return if m and m.Parent and m:HasTag(DomainBots.Tag) then Players else nil
	elseif key == "UserId" then
		return tonumber(rawget(self, "Character"):GetAttribute("BotUserId")) or -1
	end
	return Proxy[key]
end
function Proxy.GetAttribute(self, name: string)
	return rawget(self, "Character"):GetAttribute(name)
end
function Proxy.SetAttribute(self, name: string, value: any)
	rawget(self, "Character"):SetAttribute(name, value)
end

local function proxyFor(model: Model): any
	local p = proxies[model]
	if not p then
		p = setmetatable({ IsBot = true, Character = model, Name = model.Name, DisplayName = model.Name }, Proxy)
		proxies[model] = p
	end
	return p
end

CollectionService:GetInstanceRemovedSignal(DomainBots.Tag):Connect(function(inst)
	proxies[inst :: Model] = nil
end)

function DomainBots.IsBot(p: any): boolean
	return type(p) == "table" and rawget(p, "IsBot") == true
end

-- every live bot (as proxies)
function DomainBots.All(): { any }
	local out = {}
	for _, inst in CollectionService:GetTagged(DomainBots.Tag) do
		if inst:IsA("Model") and inst.Parent then
			table.insert(out, proxyFor(inst))
		end
	end
	return out
end

-- players + bots
function DomainBots.Fighters(): { any }
	local out: { any } = Players:GetPlayers()
	for _, b in DomainBots.All() do
		table.insert(out, b)
	end
	return out
end

-- Player for a positive id, bot proxy for a negative id
function DomainBots.ById(id: any): any
	if type(id) ~= "number" or id ~= id then
		return nil
	end
	if id >= 0 then
		return Players:GetPlayerByUserId(id)
	end
	for _, b in DomainBots.All() do
		if b.UserId == id then
			return b
		end
	end
	return nil
end

return DomainBots
