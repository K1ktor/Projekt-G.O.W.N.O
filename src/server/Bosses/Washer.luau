-- BARON SPINCYCLE: a washing machine that jumps around the platform. With the door shut nothing hurts him. Smelly socks fall
-- from the sky (and out of him when he is hit): walk over one to carry it on your head, bring it to him. Full of socks he
-- chokes, the door flies open for a few seconds and every hit takes health. Then all over again.
-- Used by BossService, numbers in Config.BossWasher, rules in Shared/WasherPlan.
--
-- State attributes for clients (ReplicatedStorage.BossState): Fed, Need, OpenAt, OpenUntil,
-- Sock_<n> = "x|z|time it lands|look" for every sock on the floor. Player attribute BossSock = look of the sock on their head.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Arena = require(ReplicatedStorage.Shared.BossPlan)
local Plan = require(ReplicatedStorage.Shared.WasherPlan)
local W = Config.BossWasher

return function(fight: any): any
	local g = fight.Game
	type Sock = { At: Vector3, Lands: number, Look: number }
	local socks: { [number]: Sock } = {}
	local lastId = 0
	local carried: { [Player]: number } = {}
	local fed, need = 0, 1
	local openUntil = 0
	local nextSock, nextAttack = 0, 0
	local shaken = 0 -- hits on the closed door since the last sock fell out
	local bag: { string } = {}

	local function rage(): boolean
		return fight.Health() < W.RageBelow
	end

	------------------------------------------------------------------
	-- Socks
	------------------------------------------------------------------
	local function count(map: { [any]: any }): number
		local n = 0
		for _ in map do
			n += 1
		end
		return n
	end

	local function remove(id: number)
		socks[id] = nil
		fight.Set("Sock_" .. id, nil)
	end

	local function add(at: Vector3, lands: number, look: number?)
		lastId += 1
		local s = { At = at, Lands = lands, Look = look or math.random(1, Plan.SockLooks) }
		socks[lastId] = s
		fight.Set("Sock_" .. lastId, ("%.1f|%.1f|%.2f|%d"):format(at.X, at.Z, lands, s.Look))
	end

	-- a new one, as long as there are not more than he can eat
	local function drop(now: number, near: Vector3?)
		if count(socks) + count(carried) + fed >= need + 2 then
			return
		end
		for _ = 1, 12 do
			local at = if near
				then near + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 24
				else Arena.Around(math.random() * math.pi * 2, 20 + math.random() * 42)
			if Arena.Dist(at) < Arena.Radius - 8 and Plan.Dist(at, fight.Center()) > Plan.Body + 6 then
				add(Vector3.new(at.X, Arena.Floor, at.Z), now + W.SockFall)
				return
			end
		end
	end

	local function letGo(player: Player): number?
		local look = carried[player]
		carried[player] = nil
		player:SetAttribute("BossSock", nil)
		return look
	end

	local function newMeal(now: number)
		fed, need = 0, Plan.Need(fight.Active(now))
		fight.Set("Fed", fed)
		fight.Set("Need", need)
		for _ = 1, math.ceil(need / 2) do
			drop(now)
		end
		nextSock = now + W.SockEvery / fight.Active(now)
	end

	local function choke(now: number)
		openUntil = now + W.OpenSeconds
		fight.Cancel() -- he forgets what he was doing
		fight.Set("OpenAt", now)
		fight.Set("OpenUntil", openUntil)
		fight.Send({ Kind = "Open", At = now, Ends = openUntil })
		for id in table.clone(socks) do
			remove(id)
		end
		for player in table.clone(carried) do
			letGo(player)
		end
	end

	local function eat(player: Player, at: Vector3, now: number)
		local look = letGo(player)
		fed += 1
		fight.Set("Fed", fed)
		fight.Award(player, W.StuffPoints)
		fight.Send({ Kind = "Eat", At = now, From = at, Look = look })
		if fed >= need then
			choke(now)
		end
	end

	local function updateSocks(now: number)
		if now >= nextSock then
			nextSock = now + W.SockEvery / fight.Active(now)
			drop(now)
		end
		fight.Each(function(player, at)
			if now < openUntil or g.call("CombatService", "IsKnocked", player) == true then
				return
			elseif carried[player] then
				if Plan.CanStuff(at, fight.Center()) then
					eat(player, at, now)
				end
				return
			end
			for id, sock in socks do
				if now >= sock.Lands and Plan.Dist(at, sock.At) <= W.SockReach and at.Y - Arena.Floor < 12 then
					remove(id)
					carried[player] = sock.Look
					player:SetAttribute("BossSock", sock.Look)
					break
				end
			end
		end)
	end

	-- knocked over: the sock falls down next to them
	local function knock(player: Player, at: Vector3, text: string)
		if fight.Knock(player, text) and carried[player] then
			local look = letGo(player)
			local d = at - Arena.Center
			local spot = Vector3.new(d.X, 0, d.Z)
			if spot.Magnitude > Arena.Radius - 6 then
				spot = spot.Unit * (Arena.Radius - 6)
			end
			add(Arena.FloorCenter + spot, g.now() + 0.5, look)
		end
	end

	------------------------------------------------------------------
	-- Attacks. Each returns when the next one may come.
	------------------------------------------------------------------
	local attacks: { [string]: (number) -> number } = {}

	-- calls check(seconds since start) every tick until `ends`
	local function during(from: number, ends: number, check: (number) -> ())
		local function step()
			local now = g.now()
			check(now - from - fight.Lag)
			if now - fight.Lag < ends then
				fight.Later(now, step)
			end
		end
		fight.Later(from, step)
	end

	function attacks.Spin(now: number): number
		local S = W.Spin
		local starts = now + S.Warn
		local a = { Kind = "Spin", At = now, From = fight.Center(), Dir = math.random() * math.pi * 2, Speed = (if rage() then S.RageSpeed else S.Speed) * (if math.random() < 0.5 then -1 else 1), Ends = starts + S.Seconds }
		fight.Send(a)
		during(starts, a.Ends, function(t)
			fight.Each(function(player, at)
				if t >= 0 and Plan.InJet(at, at.Y - fight.Stand - Arena.Floor, a, t) then
					knock(player, at, "💦 Splash! JUMP over the water.")
				end
			end)
		end)
		return a.Ends
	end

	function attacks.Hop(now: number): number
		local wish = fight.RandomFighter() or Arena.FloorCenter
		local from = fight.Center()
		local to = Plan.HopTo(from, wish)
		fight.Face(to)
		fight.Send({ Kind = "Hop", At = now, From = from, To = to, Warn = W.Hop.Warn })
		fight.Later(now + W.Hop.Warn, function()
			fight.Each(function(player, at)
				if Plan.Dist(at, to) < Plan.Body + W.Hop.Reach and at.Y - Arena.Floor < 30 then
					knock(player, at, "👢 He lands on the red circle. Run!")
				end
			end)
			-- socks under his boots go flying
			for id, sock in table.clone(socks) do
				if Plan.Dist(sock.At, to) < Plan.Body + 4 then
					remove(id)
				end
			end
			fight.MoveTo(to)
		end)
		return now + W.Hop.Warn + 0.4
	end

	function attacks.Suck(now: number): number
		local S = W.Suck
		local ends = now + S.Warn + S.Seconds
		fight.Send({ Kind = "Suck", At = now, From = fight.Center(), Pull = if rage() then S.RagePull else S.Pull, Ends = ends })
		fight.Later(ends, function()
			fight.Each(function(player, at)
				if Plan.Dist(at, fight.Center()) < Plan.Body + S.Reach then
					knock(player, at, "🤢 BUUURP! Run away while he is sucking.")
				end
			end)
		end)
		return ends + 0.3
	end

	function attacks.Line(now: number): number
		local L = W.Line
		local starts = now + L.Warn
		local yaw = math.random() * math.pi * 2
		local a = { Kind = "Line", At = now, Dir = yaw, Speed = if rage() then L.RageSpeed else L.Speed, Gaps = Plan.Gaps(yaw, fight.Center(), math.random(), math.random()) }
		fight.Send(a)
		local dir = Arena.Dir(yaw)
		local passed: { [Player]: boolean } = {}
		during(starts, starts + Plan.LineSeconds(a), function(t)
			local front = Plan.LineAt(a, t)
			fight.Each(function(player, at)
				if not passed[player] and (at - Arena.Center):Dot(dir) <= front then
					passed[player] = true
					-- whoever joins behind it was never hit
					if (at - Arena.Center):Dot(dir) > front - 6 and not Plan.InGap(a, at) then
						knock(player, at, "👕 Wet shirt in the face! Go through a green gap.")
					end
				end
			end)
		end)
		return starts + Plan.LineSeconds(a)
	end

	local function attack(now: number)
		if #bag == 0 then
			bag = { "Spin", "Hop", "Suck", "Hop", "Line" }
			for i = #bag, 2, -1 do
				local j = math.random(1, i)
				bag[i], bag[j] = bag[j], bag[i]
			end
		end
		local at = fight.RandomFighter()
		if at then
			fight.Face(at)
		end
		nextAttack = attacks[table.remove(bag) :: string](now) + (if rage() then W.RageGap else W.AttackGap)
	end

	return {
		Id = "washer", Icon = "🧦", Name = W.Name, News = "washer",
		Body = Plan.Body, BodyHeight = Plan.BodyHeight, Segments = Plan.Segments,
		HealthPerPlayer = W.HealthPerPlayer, ShareUnit = W.ShareUnit, RageBelow = W.RageBelow, FightSeconds = W.FightSeconds,
		GoneText = "has to go, his spin cycle is over. More socks next time!",
		Reset = function()
			for id in table.clone(socks) do
				remove(id)
			end
			for player in table.clone(carried) do
				letGo(player)
			end
			fed, openUntil, shaken, bag = 0, 0, 0, {}
			for _, name in { "Fed", "Need", "OpenAt", "OpenUntil" } do
				fight.Set(name, nil)
			end
		end,
		Begin = function(now: number)
			nextAttack = now + 3
			newMeal(now)
		end,
		Step = function(now: number)
			if openUntil > 0 then
				if now < openUntil then
					return
				end
				openUntil = 0
				fight.Set("OpenUntil", nil)
				fight.Send({ Kind = "Shut", At = now })
				nextAttack = now + 1.2
				newMeal(now)
			end
			updateSocks(now)
			if openUntil == 0 and now >= nextAttack then
				attack(now)
			end
		end,
		Hit = function(_, value: number, now: number): (number, number)
			if now < openUntil then
				return value, value
			end
			shaken += value
			if shaken >= W.SockHits then
				shaken = 0
				local a = math.random() * math.pi * 2
				drop(now, fight.Center() + Vector3.new(math.sin(a), 0, math.cos(a)) * (Plan.Body + 14))
			end
			return value * W.ClosedHit, 0
		end,
		Leave = function(player: Player)
			if carried[player] then
				letGo(player)
			end
		end,
	}
end
