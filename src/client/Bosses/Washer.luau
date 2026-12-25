-- BARON SPINCYCLE for the client: the washing machine (Shared/WasherModel), the socks on the floor and on heads, turning jets
-- of water, the red circle he jumps on, the pull, the clothesline. Used by UI/Boss, server side: server/Bosses/Washer.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Sounds = require(Shared:WaitForChild("Sounds"))
local Arena = require(Shared:WaitForChild("BossPlan"))
local Plan = require(Shared:WaitForChild("WasherPlan"))
local WasherModel = require(Shared:WaitForChild("WasherModel"))

local W = Config.BossWasher
local player = Players.LocalPlayer
local rgb = Color3.fromRGB
local MINT, RED, GOLD, GREEN, ORANGE, WHITE = rgb(80, 230, 205), rgb(255, 40, 40), rgb(255, 205, 60), rgb(90, 230, 110), rgb(255, 170, 50), rgb(255, 255, 255)
local WATER, STINK = rgb(70, 170, 255), rgb(150, 255, 60)
local SOCKS = { { rgb(235, 70, 90), WHITE }, { rgb(90, 120, 255), rgb(255, 214, 50) }, { rgb(255, 130, 200), rgb(120, 60, 200) }, { rgb(250, 250, 245), rgb(150, 160, 175) }, { rgb(70, 190, 110), rgb(255, 140, 50) } }
local CLOTHES = { rgb(255, 255, 255), rgb(255, 120, 150), rgb(110, 170, 255), rgb(255, 214, 80), rgb(120, 225, 170), rgb(190, 130, 255) }
local LEAVE = 0.6 -- s he crouches before a jump, see WasherModel

type Sock = { Parts: { Part }, Offsets: { CFrame }, Beam: Part?, At: Vector3, Lands: number }

return function(kit: any): any
	local rig: any = nil
	local yaw = math.pi
	local current: any = nil -- the newest attack
	local ateAt = -9
	local floor: { [string]: Sock } = {} -- attribute name -> sock
	local heads: { [Player]: Sock } = {}

	local function body(size: Vector3, color: Color3, shape: Enum.PartType?): Part
		local p = kit.Ghost(size, color, 0, shape)
		p.Material = Enum.Material.Fabric
		return p
	end

	------------------------------------------------------------------
	-- Socks
	------------------------------------------------------------------
	local function newSock(look: any, beam: boolean): Sock
		local c = SOCKS[look] or SOCKS[1]
		local s: Sock = { Parts = {}, Offsets = {}, At = Vector3.zero, Lands = 0 }
		local function add(size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?)
			table.insert(s.Parts, body(size, color, shape))
			table.insert(s.Offsets, cf)
		end
		add(Vector3.new(2, 3.6, 2), CFrame.new(0, 2.8, 0.8), c[1])
		add(Vector3.new(2.3, 0.8, 2.3), CFrame.new(0, 4.6, 0.8), c[2])
		add(Vector3.new(2.1, 0.6, 2.1), CFrame.new(0, 3, 0.8), c[2])
		add(Vector3.new(2, 1.9, 3.4), CFrame.new(0, 0.95, -0.1), c[1])
		add(Vector3.new(2, 2, 2), CFrame.new(0, 0.95, -1.8), c[2], Enum.PartType.Ball)
		if beam then
			s.Beam = kit.Ghost(Vector3.new(0.2, 5, 5), STINK, 0.55, Enum.PartType.Cylinder)
		end
		return s
	end

	local function place(s: Sock, cf: CFrame)
		for i, p in s.Parts do
			p.CFrame = cf * s.Offsets[i]
		end
	end

	local function removeSock(s: Sock)
		for _, p in s.Parts do
			p:Destroy()
		end
		if s.Beam then
			s.Beam:Destroy()
		end
	end

	local function drawSocks(now: number)
		local state = ReplicatedStorage:FindFirstChild("BossState")
		local attributes = if state then state:GetAttributes() else {}
		for name, s in floor do
			if attributes[name] == nil then
				removeSock(s)
				floor[name] = nil
			end
		end
		for name, value in attributes do
			if string.sub(name, 1, 5) == "Sock_" and type(value) == "string" then
				local s = floor[name]
				if not s then
					local f = string.split(value, "|")
					s = newSock(tonumber(f[4]), true)
					s.At = Vector3.new(tonumber(f[1]) or 0, Arena.Floor, tonumber(f[2]) or 0)
					s.Lands = tonumber(f[3]) or 0
					floor[name] = s
					local ring = s.Beam :: Part
					ring.CFrame = CFrame.new(s.At + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.pi / 2)
				end
				local up = math.max(0, s.Lands - now)
				local y = if up > 0 then 70 * up else 1.2 + math.sin(now * 3 + s.At.X) * 0.5
				place(s, CFrame.new(s.At + Vector3.new(0, y, 0)) * CFrame.Angles(0, now * 1.6 + s.At.Z, up * 7))
			end
		end
		for p, s in heads do
			if not p.Parent or not p:GetAttribute("BossSock") then
				removeSock(s)
				heads[p] = nil
			end
		end
		for _, p in Players:GetPlayers() do
			local look = p:GetAttribute("BossSock")
			local head = p.Character and p.Character:FindFirstChild("Head")
			if look and head then
				local s = heads[p]
				if not s then
					s = newSock(look, false)
					heads[p] = s
					if p == player then
						Sounds.Play("LootPickup")
					end
				end
				local at = (head :: BasePart).Position + Vector3.new(0, 1.4 + math.abs(math.sin(now * 5)) * 0.5, 0)
				place(s, CFrame.new(at) * CFrame.Angles(0, now * 1.5, math.sin(now * 5) * 0.15))
			end
		end
	end

	local function clearSocks()
		for _, s in floor do
			removeSock(s)
		end
		for _, s in heads do
			removeSock(s)
		end
		table.clear(floor)
		table.clear(heads)
	end

	------------------------------------------------------------------
	-- Where he is
	------------------------------------------------------------------
	local function where(now: number): Vector3
		local a = current
		if a and a.Kind == "Hop" and now < a.At + a.Warn + 1 then
			return a.From:Lerp(a.To, math.clamp((now - a.At - LEAVE) / (a.Warn - LEAVE), 0, 1))
		end
		return kit.Get("At", Arena.FloorCenter)
	end

	local function going(a: any): boolean
		return kit.Phase() == "Fight" and current == a
	end

	------------------------------------------------------------------
	-- Attack warnings
	------------------------------------------------------------------
	local function showSpin(a: any)
		local starts = a.At + W.Spin.Warn
		local long = W.Spin.Reach - Plan.Body
		local jets, tips, lines = {}, {}, {}
		local all: { Instance } = {}
		for arm = 1, W.Spin.Arms do
			jets[arm] = kit.Ghost(Vector3.new(W.Spin.Half * 2, 1.7, long), WATER, 0.15)
			tips[arm] = kit.Ghost(Vector3.new(4.5, 4.5, 4.5), WHITE, 0.35, Enum.PartType.Ball)
			-- before they start: where they will be, and a paler one that shows which way they turn
			lines[arm] = { kit.Ghost(Vector3.new(W.Spin.Half * 2, 0.2, long), RED, 0.35), kit.Ghost(Vector3.new(W.Spin.Half * 2, 0.2, long), ORANGE, 0.7) }
			for _, p in { jets[arm], tips[arm], lines[arm][1], lines[arm][2] } do
				table.insert(all, p)
			end
		end
		local function arm(p: Part, i: number, t: number, y: number)
			local dir = Plan.JetDir(a, i, t)
			local at = a.From + dir * (Plan.Body + long / 2) + Vector3.new(0, y, 0)
			p.CFrame = CFrame.lookAt(at, at + dir)
		end
		Sounds.PlayAt("FishTug", a.From)
		local started = false
		kit.Effect(a.Ends, all, function(now)
			local t = now - starts
			if t >= 0 and not started then
				started = true
				Sounds.PlayAt("SoupSplash", a.From)
			end
			for i = 1, W.Spin.Arms do
				local on = t >= 0
				jets[i].Transparency = if on then 0.15 + math.abs(math.sin(now * 25 + i)) * 0.15 else 1
				tips[i].Transparency = if on then 0.35 else 1
				lines[i][1].Transparency = if on then 1 else 0.35
				lines[i][2].Transparency = if on then 1 else 0.7
				if on then
					arm(jets[i], i, t, 0.9)
					tips[i].CFrame = CFrame.new(a.From + Plan.JetDir(a, i, t) * W.Spin.Reach + Vector3.new(0, 1, 0))
				else
					arm(lines[i][1], i, 0, 0.25)
					arm(lines[i][2], i, 0.9 * ((now * 1.2) % 1), 0.2)
				end
			end
		end)
	end

	local function showHop(a: any)
		local land = a.At + a.Warn
		local radius = Plan.Body + W.Hop.Reach
		local ring, fill = kit.Disc(a.To, radius, 0.2, 0.6), kit.Disc(a.To, 0.5, 0.35, 0.3)
		Sounds.PlayAt("ToyBoing", a.From, { Pitch = 0.6 })
		kit.Effect(land, { ring, fill }, function(now)
			local width = math.max(1, radius * 2 * math.clamp((now - a.At) / a.Warn, 0, 1))
			fill.Size = Vector3.new(0.2, width, width)
		end, function()
			if not going(a) then
				return
			end
			Sounds.PlayAt("Explosion", a.To, { Pitch = 0.8 })
			kit.Sparks(a.To, MINT, 40)
			if kit.Feel() then
				kit.Ctx.Effects.Shake(0.4, 1.3)
			end
		end)
	end

	local function showSuck(a: any)
		local radius = Plan.Body + W.Suck.Reach
		local parts: { any } = { kit.Disc(a.From, radius, 0.2, 0.65) }
		local streaks = {}
		for i = 1, 14 do
			streaks[i] = kit.Ghost(Vector3.new(0.7, 0.7, 7), WHITE, 0.5)
			table.insert(parts, streaks[i])
		end
		Sounds.PlayAt("SandWind", a.From)
		local pulls = a.At + W.Suck.Warn
		local last = pulls
		kit.Effect(a.Ends, parts, function(now)
			for i, p in streaks do
				local k = (now * 0.9 + i * 0.37) % 1 -- 0 = far away, 1 = in his mouth
				local angle = i / 14 * math.pi * 2 + k * 1.6
				local at = a.From + Vector3.new(math.sin(angle), 0, math.cos(angle)) * (Plan.Body + 42 * (1 - k)) + Vector3.new(0, 2 + k * 12, 0)
				p.CFrame = CFrame.lookAt(at, a.From + Vector3.new(0, 16, 0))
				p.Transparency = if now < pulls then 0.85 else 0.75 - 0.45 * k
			end
			parts[1].Transparency = 0.6 + math.sin(now * 12) * 0.12
			-- every client pulls its own character
			local dt = math.clamp(now - last, 0, 0.1)
			last = math.max(last, now)
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
			if now > pulls and root and player:GetAttribute("InBossFight") and not char:GetAttribute("Knocked") and Arena.Inside(root.Position) then
				local d = (a.From - root.Position) * Vector3.new(1, 0, 1)
				if d.Magnitude > Plan.Body + 2 then
					root.CFrame += d.Unit * a.Pull * dt
				end
			end
		end, function()
			if going(a) then
				Sounds.PlayAt("MudrickBurp", a.From + Vector3.new(0, 16, 0))
				kit.Sparks(a.From + Vector3.new(0, 8, 0), STINK, 50)
			end
		end)
	end

	local function showLine(a: any)
		local starts = a.At + W.Line.Warn
		local dir, side = Arena.Dir(a.Dir), Plan.LineSide(a.Dir)
		local face = CFrame.fromMatrix(Vector3.zero, side, Vector3.yAxis, side:Cross(Vector3.yAxis))
		local parts: { any }, frames: { CFrame }, sides: { number } = {}, {}, {}
		local function add(p: Part, s: number, y: number, tilt: number?)
			table.insert(parts, p)
			table.insert(frames, face * CFrame.new(s, y, 0) * CFrame.Angles(0, 0, tilt or 0))
			table.insert(sides, s)
		end
		local n = 0
		for s = -Arena.Radius, Arena.Radius, 6 do
			if not Plan.InGap(a, Arena.Center + side * s) then
				n += 1
				local c = CLOTHES[n % #CLOTHES + 1]
				if n % 3 == 0 then -- trousers
					add(body(Vector3.new(4.6, 2, 0.8), c), s, 8.4)
					add(body(Vector3.new(2, 6, 0.8), c), s - 1.3, 4.6)
					add(body(Vector3.new(2, 6, 0.8), c), s + 1.3, 4.6)
				elseif n % 3 == 1 then -- shirt
					add(body(Vector3.new(3.8, 7, 0.8), c), s, 5.6)
					add(body(Vector3.new(5.8, 2, 0.8), c), s, 7.8)
				else -- bed sheet
					add(body(Vector3.new(5.6, 8, 0.5), c), s, 5.2)
				end
				add(kit.Ghost(Vector3.new(6, 0.3, 0.3), WHITE, 0), s, 9.5)
			end
		end
		-- green lanes on the floor: stand here
		local lanes: { Instance } = {}
		for _, gap in a.Gaps do
			local half = math.sqrt(math.max(1, Arena.Radius ^ 2 - (math.abs(gap) + W.Line.Gap) ^ 2))
			local lane = kit.Ghost(Vector3.new(W.Line.Gap * 2, 0.2, half * 2), GREEN, 0.6)
			local at = Arena.FloorCenter + side * gap + Vector3.new(0, 0.2, 0)
			lane.CFrame = CFrame.lookAt(at, at + dir)
			table.insert(lanes, lane)
		end
		local all = table.clone(parts)
		table.move(lanes, 1, #lanes, #all + 1, all)
		Sounds.PlayAt("NpcWhistle", kit.Get("At", Arena.FloorCenter))
		local cframes = table.create(#parts)
		kit.Effect(starts + Plan.LineSeconds(a), all, function(now)
			local front = Plan.LineAt(a, now - starts)
			local base = CFrame.new(Arena.FloorCenter + dir * front)
			for i, p in parts do
				cframes[i] = base * CFrame.new(0, math.sin(now * 6 + sides[i] * 0.3) * 0.4, 0) * frames[i]
				-- past the rail there is nothing to hang on
				local out = front ^ 2 + sides[i] ^ 2 > (Arena.Radius + 7) ^ 2
				p.LocalTransparencyModifier = if out and now > starts then 1 else 0
			end
			workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
			for _, lane in lanes do
				(lane :: Part).Transparency = 0.6 + math.sin(now * 8) * 0.12
			end
		end)
	end

	local function showEat(a: any)
		if typeof(a.From) ~= "Vector3" then
			return
		end
		local s = newSock(a.Look, false)
		kit.Effect(a.At + 0.45, s.Parts, function(now)
			local k = math.clamp((now - a.At) / 0.45, 0, 1)
			local mouth = where(now) + Vector3.new(0, 17, 0)
			place(s, CFrame.new(a.From:Lerp(mouth, k) + Vector3.new(0, 14 * math.sin(k * math.pi), 0)) * CFrame.Angles(k * 12, 0, k * 7))
		end, function()
			ateAt = workspace:GetServerTimeNow()
			if kit.Phase() == "Fight" then
				Sounds.PlayAt("FoodEat", kit.Get("At", Arena.FloorCenter) + Vector3.new(0, 16, 0))
			end
		end)
	end

	local SHOW = { Spin = showSpin, Hop = showHop, Suck = showSuck, Line = showLine }

	return {
		Icon = "🧦", Name = W.Name, Color = MINT,
		Build = function()
			rig = WasherModel.Build()
			rig.Model.Parent = kit.Folder
			yaw = kit.Get("Yaw", math.pi)
		end,
		Remove = function()
			rig.Model:Destroy()
			rig = nil
			clearSocks()
		end,
		Clear = function()
			current = nil
			clearSocks()
		end,
		Land = function()
			Sounds.PlayAt("ToyFlush", Arena.FloorCenter + Vector3.new(0, 20, 0), { Pitch = 0.6 })
		end,
		Draw = function(now: number, dt: number, shake: CFrame): (Vector3, Color3?, string?)
			local turn = (kit.Get("Yaw", math.pi) - yaw + math.pi) % (2 * math.pi) - math.pi
			yaw += turn * math.min(1, dt * 6)
			local openUntil = kit.Get("OpenUntil", 0)
			local offset, joints, open = WasherModel.Animate(now, {
				Phase = kit.Phase(), StartAt = kit.Get("StartAt", 0), Attack = current, Rage = kit.Get("Rage", false),
				OpenUntil = openUntil, OpenAt = kit.Get("OpenAt", 0), AteAt = ateAt, Drop = Config.Boss.DropSeconds,
			})
			local at = where(now)
			workspace:BulkMoveTo(rig.Parts, WasherModel.Pose(rig, CFrame.new(at) * CFrame.Angles(0, yaw, 0) * offset * shake, joints), Enum.BulkMoveMode.FireCFrameChanged)
			for _, p in rig.Glow do
				p.Transparency = 1 - open
			end
			local hurts = kit.Phase() == "Fight" and now < openUntil
			for _, p in rig.Screen do
				p.Color = if hurts then (if now % 0.4 < 0.2 then RED else GOLD) else rgb(130, 255, 90)
			end
			drawSocks(now)
			local top = at + Vector3.new(0, 57 + math.max(0, offset.Position.Y), 0)
			if hurts then
				return top, GOLD, "🚪 DOOR OPEN! HIT HIM!"
			end
			return top, nil, ("%d%%  🧦 %d/%d"):format(math.ceil(kit.Get("Health", 1) * 100), kit.Get("Fed", 0), kit.Get("Need", 0))
		end,
		OnAttack = function(a: any)
			if a.Kind == "Eat" then
				showEat(a)
				return
			end
			current = if a.Kind == "Shut" then nil else a
			local show = (SHOW :: any)[a.Kind]
			if show then
				show(a)
			elseif a.Kind == "Open" then
				kit.ClearEffects()
				local at = kit.Get("At", Arena.FloorCenter)
				Sounds.PlayAt("MudrickBurp", at + Vector3.new(0, 16, 0), { Pitch = 0.7 })
				Sounds.PlayAt("Alarm", at + Vector3.new(0, 16, 0))
				kit.Sparks(at + Vector3.new(0, 10, 0), MINT, 60)
			end
		end,
		Hint = function(now: number): (string?, Color3?)
			local left = kit.Get("OpenUntil", 0) - now
			if left > 0 then
				return ("🚪 DOOR OPEN! HIT HIM! %d"):format(math.ceil(left)), GOLD
			end
			local a = current
			if a then
				if a.Kind == "Spin" and now < a.Ends then
					return "💦 JUMP over the water!", ORANGE
				elseif a.Kind == "Hop" and now < a.At + a.Warn then
					return "👢 Get out of the red circle!", ORANGE
				elseif a.Kind == "Suck" and now < a.Ends then
					return "🌀 He is sucking you in, RUN AWAY!", ORANGE
				elseif a.Kind == "Line" and now < a.At + W.Line.Warn + Plan.LineSeconds(a) then
					return "👕 Laundry! Stand on a GREEN lane!", GREEN
				end
			end
			if not player:GetAttribute("InBossFight") then
				return nil
			elseif player:GetAttribute("BossSock") then
				return "🧦 Feed him! Run up to him!", GOLD
			end
			return ("🧦 %d/%d socks: grab one, feed him!"):format(kit.Get("Fed", 0), kit.Get("Need", 0)), MINT
		end,
	}
end
