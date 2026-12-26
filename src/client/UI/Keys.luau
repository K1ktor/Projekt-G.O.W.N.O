-- Keys: the ONE list of keyboard keys and gamepad buttons in the game. A new key = a line in Keys.List,
-- then `Keys.Bind("Id", fn)` in the feature. `lune run tests/keys_test` fails when two of them clash or when a
-- client file listens to a key on its own.
--
-- When:  World  = walking around; ignored while the HUD is hidden (crate scene, tower, photo) and in a Domain Clash
--        Foot   = like World, but not while sitting or driving (may share a key with Drive)
--        Drive  = only while driving (bound by the car UI), together with the World keys
--        Garage = only while the garage is open, wins over World and walking
--        Prompt = a ProximityPrompt next to something, together with the World keys
--        Always = also while the HUD is hidden
-- Scenes that take the whole keyboard (crate opening, photo mode, dance battle, clash) keep their own sinks.
-- Everything goes through ContextActionService: Roblox's camera eats I, O and the arrows, UserInputService never
-- hands them to us as "not processed".
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local K = Enum.KeyCode

export type Entry = { Id: string, Key: Enum.KeyCode?, Alt: Enum.KeyCode?, Pad: Enum.KeyCode?, When: string, Does: string? }

local Keys = {}

-- Does = text in Settings -> Controls (nil = not shown)
Keys.List = {
	{ Id = "Crates", Key = K.C, When = "World", Does = "Crate shop" },
	{ Id = "Inventory", Key = K.I, When = "World", Does = "Inventory" },
	{ Id = "Garage", Key = K.G, When = "World", Does = "Garage" },
	{ Id = "Menu", Key = K.M, Pad = K.DPadLeft, When = "World", Does = "Menu" },
	{ Id = "Lock", Key = K.L, When = "World", Does = "Lock your base" },
	{ Id = "Car", Key = K.F, When = "World", Does = "Spawn your car" },
	{ Id = "Home", Key = K.B, When = "World", Does = "Go to base" },
	{ Id = "Domain", Key = K.Q, Pad = K.DPadRight, When = "World", Does = "Domain" },
	{ Id = "Emotes", Key = K.T, Pad = K.DPadDown, When = "World", Does = "Dance" },
	{ Id = "Feed", Key = K.N, When = "World", Does = "Phone (Honkle)" },
	{ Id = "Firework", Key = K.X, When = "World", Does = "Shoot a firework" },
	{ Id = "Pranks", Key = K.J, When = "World", Does = "Pranks" },
	{ Id = "Photo", Key = K.P, When = "World", Does = "Photo mode" },
	{ Id = "Mount", Key = K.Z, When = "Foot", Does = "Hop on / off your mount" },
	{ Id = "Fish", Key = K.R, Pad = K.ButtonY, When = "Foot", Does = "Fish (at an edge)" },
	{ Id = "ThrowRose", Key = K.U, Pad = K.ButtonB, When = "Foot", Does = "Throw a rose (concert)" },
	{ Id = "ThrowTomato", Key = K.Y, Pad = K.ButtonL3, When = "Foot", Does = "Throw a tomato (concert)" },
	{ Id = "Disguise", Key = K.H, When = "Foot", Does = "Hide as a prop" },
	{ Id = "PetCat", Key = K.K, Pad = K.DPadUp, When = "Prompt", Does = "Pet the cat, feed fish, talk to locals" },
	{ Id = "Kick", Key = K.V, When = "Prompt", Does = "Kick a KICK ME sign" },
	{ Id = "Ability", Key = K.LeftShift, Pad = K.ButtonB, When = "Drive", Does = "Car power" },
	{ Id = "Drift", Key = K.LeftControl, Pad = K.ButtonL3, When = "Drive", Does = "Drift (hold)" },
	{ Id = "Horn", Key = K.H, Pad = K.ButtonY, When = "Drive", Does = "Horn" },
	{ Id = "Radio", Key = K.R, When = "Drive", Does = "Next radio station" },
	{ Id = "PrevCar", Key = K.Left, Alt = K.A, When = "Garage" },
	{ Id = "NextCar", Key = K.Right, Alt = K.D, When = "Garage" },
	{ Id = "DevConsole", Key = K.Backquote, When = "Always" },
} :: { Entry }

-- Taken by Roblox itself or by prompts: never give these to a feature.
Keys.Reserved = {
	K.W, K.A, K.S, K.D, K.Up, K.Down, K.Left, K.Right, K.Space, K.E, K.O, K.Tab, K.Slash, K.Period, K.Escape,
	K.One, K.Two, K.Three, K.Four, K.Five, K.Six, K.Seven, K.Eight, K.Nine, K.Zero, K.Backspace, K.F9, K.F11, K.F12,
	K.ButtonA, K.ButtonX, K.ButtonL1, K.ButtonR1, K.ButtonL2, K.ButtonR2, K.ButtonR3, K.ButtonStart, K.ButtonSelect,
} :: { Enum.KeyCode }

local NAMES = { LeftShift = "SHIFT", LeftControl = "CTRL", Backquote = "`" }
local PRIORITY = { World = 0, Foot = 0, Always = 0, Prompt = 0, Drive = 10, Garage = 20 } -- above High

local byId: { [string]: Entry } = {}
for _, e in Keys.List do
	byId[e.Id] = e
end

-- HUD sets this: true = the HUD is hidden, World keys do nothing
Keys.HudHidden = function(): boolean
	return false
end

function Keys.Get(id: string): Entry
	return assert(byId[id], "Keys: unknown id " .. id)
end

-- "SHIFT", "G"...
function Keys.Label(id: string): string
	local key = Keys.Get(id).Key
	return if key then NAMES[key.Name] or key.Name else ""
end

local function asleep(e: Entry): boolean
	if e.When ~= "World" and e.When ~= "Foot" then
		return false
	end
	local me = Players.LocalPlayer
	if Keys.HudHidden() or me:GetAttribute("InDomainClash") == true then
		return true
	end
	local hum = if e.When == "Foot" and me.Character then me.Character:FindFirstChildOfClass("Humanoid") else nil
	return hum ~= nil and hum.SeatPart ~= nil
end

-- fn(true) on press, fn(false) on release. Only one owner per id; bind again = replace.
function Keys.Bind(id: string, fn: (down: boolean) -> ())
	local e = Keys.Get(id)
	local codes = {}
	for _, code in { e.Key or false, e.Alt or false, e.Pad or false } do
		if code then
			table.insert(codes, code)
		end
	end
	ContextActionService:BindActionAtPriority("Key_" .. id, function(_: string, state: Enum.UserInputState)
		if state ~= Enum.UserInputState.Begin then
			task.spawn(fn, false) -- a release (or Cancel) always arrives, so nothing stays held
			return Enum.ContextActionResult.Pass
		end
		if UserInputService:GetFocusedTextBox() or asleep(e) then
			return Enum.ContextActionResult.Pass
		end
		task.spawn(fn, true)
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + PRIORITY[e.When], table.unpack(codes))
end

-- like Bind, for things that only care about the press
function Keys.OnPress(id: string, fn: () -> ())
	Keys.Bind(id, function(down: boolean)
		if down then
			fn()
		end
	end)
end

function Keys.Unbind(id: string)
	ContextActionService:UnbindAction("Key_" .. id)
end

return Keys
