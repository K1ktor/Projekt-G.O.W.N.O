-- Emotes.client: shows the emotes of everybody (EmoteService sets Emote / EmoteAt on the characters).
--   * Our own dances (Shared/Emotes, Pose) are written into the joints here, for every dancer near the camera.
--     The normal idle keeps running underneath, so nothing has to be restored afterwards.
--   * Roblox's default emotes are played only by the dancer's own client: animation tracks replicate by themselves.
--   * My own emote ends the moment I move or jump, without waiting for the server.
-- The wheel is UI/EmoteWheel.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Emotes = require(Shared:WaitForChild("Emotes"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local me = Players.LocalPlayer

local SEE = 200 -- studs from the camera
local FADE = 0.2 -- seconds

type JointState = { Joint: any, Written: CFrame?, Base: CFrame }
type Dancer = {
	Char: Model,
	Joints: { [string]: JointState },
	Pose: ((number) -> Emotes.Pose)?, -- nil = fading out
	From: Emotes.Pose, -- what was shown when the dance changed
	Shown: Emotes.Pose,
	Mix: number, -- From -> Pose
	Weight: number, -- idle -> dance
}
local dancers: { [Model]: Dancer } = {}

local myTrack: AnimationTrack? = nil
local myEmote: string? = nil

-- upgraded avatars have AnimationConstraint joints instead of Motor6D; both have a Transform
local function findJoints(char: Model): { [string]: JointState }
	local out = {}
	for _, d in char:GetDescendants() do
		if (d:IsA("Motor6D") or d.ClassName == "AnimationConstraint") and table.find(Emotes.JOINTS, d.Name) then
			out[d.Name] = { Joint = d, Written = nil, Base = CFrame.identity }
		end
	end
	return out
end

local function isR15(char: Model): boolean
	local hum = char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.RigType == Enum.HumanoidRigType.R15
end

local function setPose(char: Model, pose: ((number) -> Emotes.Pose)?)
	local d = dancers[char]
	if not d then
		if not pose then
			return
		end
		d = { Char = char, Joints = findJoints(char), Pose = nil, From = {}, Shown = {}, Mix = 1, Weight = 0 }
		dancers[char] = d
	elseif pose and pose ~= d.Pose then
		d.From, d.Mix = d.Shown, 0
	end
	d.Pose = pose
end

local function animate(_time: number, dt: number)
	if next(dancers) == nil then
		return
	end
	local beats = Emotes.Beats(workspace:GetServerTimeNow())
	local eye = workspace.CurrentCamera.CFrame.Position
	for char, d in dancers do
		if not char:IsDescendantOf(workspace) then
			dancers[char] = nil
			continue
		end
		d.Weight = math.clamp(d.Weight + (if d.Pose then dt else -dt) / FADE, 0, 1)
		d.Mix = math.min(1, d.Mix + dt / FADE)
		local seen = (char:GetPivot().Position - eye).Magnitude < SEE
		if d.Pose and seen then
			local pose = d.Pose(beats)
			d.Shown = if d.Mix < 1 then Emotes.Blend(d.From, pose, d.Mix) else pose
		end
		local weight = if seen then d.Weight else 0
		for name, state in d.Joints do
			local joint = state.Joint
			-- the Animator writes a new pose every frame but skips throttled characters: then our own last value is
			-- still there and is not the idle pose
			local current = joint.Transform
			local base = if state.Written and current == state.Written then state.Base else current
			if weight > 0 then
				joint.Transform = base:Lerp(d.Shown[name] or CFrame.identity, weight)
				state.Base = base
				state.Written = joint.Transform
			elseif state.Written then
				joint.Transform = base
				state.Written = nil
			end
		end
		if not d.Pose and d.Weight <= 0 then
			dancers[char] = nil
		end
	end
end

----------------------------------------------------------------------
-- Roblox's default emotes (my character only)
----------------------------------------------------------------------
local function stopTrack()
	local track = myTrack
	myTrack = nil
	if track then
		track:Stop(FADE)
		task.delay(1, function()
			track:Destroy()
		end)
	end
end

local function playDefault(char: Model, name: string, looped: boolean)
	local hum = char:FindFirstChildOfClass("Humanoid")
	local animator = hum and hum:FindFirstChildOfClass("Animator")
	local script = char:FindFirstChild("Animate")
	local set = script and script:FindFirstChild(name)
	-- "dance" holds a few variants: everybody has to get the same one
	local anim = set and (set:FindFirstChild("Animation1") or set:FindFirstChildOfClass("Animation"))
	if not animator or not anim or not anim:IsA("Animation") then
		return
	end
	local track = animator:LoadAnimation(anim)
	track.Priority = Enum.AnimationPriority.Action
	track.Looped = looped
	track:Play(FADE)
	myTrack = track
	if looped then
		task.spawn(function()
			local giveUp = os.clock() + 3
			while track.Length <= 0 and os.clock() < giveUp do
				task.wait()
			end
			if myTrack == track and track.Length > 0 then
				track.TimePosition = workspace:GetServerTimeNow() % track.Length -- same clock for everybody
			end
		end)
	end
end

----------------------------------------------------------------------
-- Start / stop
----------------------------------------------------------------------
local function apply(char: Model)
	local id = char:GetAttribute("Emote")
	local def = if char:GetAttribute("EmoteAt") and type(id) == "string" then Emotes.ById[id] else nil
	local pose = if def and isR15(char) then def.Pose else nil
	setPose(char, pose)
	if char == me.Character then
		stopTrack()
		myEmote = if def then def.Id else nil
		local default = def and not pose and (def.Default or def.Fallback)
		if def and default then
			playDefault(char, default, def.Seconds == nil)
		end
	end
end

local function stopMine(char: Model)
	myEmote = nil
	stopTrack()
	setPose(char, nil)
	Remotes.Event("Emote"):FireServer(nil)
end

RunService.Stepped:Connect(function(time, dt)
	local char = me.Character
	local hum = myEmote and char and char:FindFirstChildOfClass("Humanoid")
	if char and hum and (hum.MoveDirection.Magnitude > 0.1 or hum.Jump or hum.FloorMaterial == Enum.Material.Air) then
		stopMine(char)
	end
	animate(time, dt) -- after the Animator, before physics
end)

local function hookCharacter(char: Model)
	if char == me.Character then -- respawned in the middle of a dance
		myEmote = nil
		stopTrack()
	end
	char:GetAttributeChangedSignal("EmoteAt"):Connect(function()
		apply(char)
	end)
	if char:GetAttribute("EmoteAt") then
		apply(char)
	end
end
local function hook(p: Player)
	p.CharacterAdded:Connect(hookCharacter)
	if p.Character then
		hookCharacter(p.Character)
	end
end
for _, p in Players:GetPlayers() do
	hook(p)
end
Players.PlayerAdded:Connect(hook)
