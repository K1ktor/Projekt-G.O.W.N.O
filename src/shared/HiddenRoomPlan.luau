-- HiddenRoomPlan: hidden rooms on the islands (HiddenRoomService, UI/HiddenRooms, models IslandDecor/HiddenRoomDoors + HiddenRoomSets).
-- Every room has its own way in (Trick) and is never marked anywhere: players tell each other. Rewards: Config.HiddenRooms.
-- The entrances stand on the islands. The rooms float RoomHeight studs above them, far outside the streaming radius, so they
-- cost nothing until somebody goes in; both have the same X and Z, so the player still counts as being on that island.
-- Ids are saved in data.HiddenRooms: add new rooms at the END, never rename. In-game word: "hidden", never "secret" (a rarity).
local HiddenRoomPlan = {}

export type Room = {
	Id: string,
	Zone: string,
	Name: string,
	Emoji: string,
	Color: Color3,
	Trick: "Lever" | "Dance" | "Knock" | "Seat" | "Jump" | "Bells" | "Still",
	Base: { number }, -- x, z from the middle of the island, yaw in degrees (of the landmark the entrance belongs to)
	Door: { number }, -- x, y, z, yaw in the space of Base; the entrance looks along its local -Z
	Out: number, -- studs in front of the entrance where people come out
	Clear: number, -- radius around the entrance nothing random may stand in
	Prompt: string, -- button of the toy inside
	Sound: string,
	Lines: { string }, -- what the one who lives there says when you press it
}

HiddenRoomPlan.List = {
	{
		Id = "luck", Zone = "hub", Name = "The Luck Department", Emoji = "🦆", Color = Color3.fromRGB(255, 214, 60), Trick = "Lever",
		Base = { -806, -256, -145 }, Door = { 0, 0, 8, 180 }, Out = 6, Clear = 12, -- back of the giant arcade in the corner
		Prompt = "Ask the duck", Sound = "HornDuck",
		Lines = {
			"Quack. (It means: Common.)",
			"QUACK! (It means: also Common, but louder.)",
			"I look at the crate. The crate looks at me. That's the job.",
			"Lucky? I ate your lucky clover. It was salad.",
			"Who let you in? Kevin? It was Kevin.",
			"I once said 'Mythic' by accident. Best day of somebody's life.",
		},
	},
	{
		Id = "litter", Zone = "desert", Name = "The Royal Litter Box", Emoji = "🐈", Color = Color3.fromRGB(255, 190, 90), Trick = "Dance",
		Base = { 368, 226, 40 }, Door = { -1, 3, 32, 180 }, Out = 13, Clear = 16, -- cat flap in the back of the sphinx cat
		Prompt = "Dig in the sand", Sound = "PrankPaper",
		Lines = {
			"You found... oh. Oh no. Put it back.",
			"You found a sandal. It is 3,000 years old. It smells like 4,000.",
			"You found the pharaoh's homework. He got a D.",
			"You found a smaller litter box. It never ends.",
			"You found a toy mouse. It says: 'Help.'",
			"You found nothing. The cat is watching. Look busy.",
		},
	},
	{
		Id = "staff", Zone = "jungle", Name = "Dino Staff Room", Emoji = "🦖", Color = Color3.fromRGB(140, 235, 90), Trick = "Knock",
		Base = { 290, -165, 60 }, Door = { 7.6, 0, 0, -90 }, Out = 8, Clear = 14, -- zipper in the side of the stegosaurus
		Prompt = "Clock in", Sound = "Purchase",
		Lines = {
			"Welcome to the team! Your pay is one leaf a year.",
			"Rule one: never take your head off near the guests.",
			"Don't wake Rex. He isn't acting. He's just tired.",
			"You're late. By 66 million years.",
			"The triceratops is three interns in one suit.",
			"Lunch is at noon. Lunch is NOT the visitors. We talked about this.",
		},
	},
	{
		Id = "slumber", Zone = "boo", Name = "Ghost Pajama Party", Emoji = "👻", Color = Color3.fromRGB(255, 150, 210), Trick = "Seat",
		Base = { -266, 185, 0 }, Door = { 0, 0.5, 1, 0 }, Out = 11, Clear = 8, -- open coffin in the free spot of the graveyard
		Prompt = "Say BOO!", Sound = "GhostLaugh",
		Lines = {
			"AAAAH! A HUMAN! Is it real?!",
			"Humans aren't real, Gary. Go back to sleep.",
			"Please don't tell anyone we own a night light.",
			"Do you want a pillow? You fell through the last one.",
			"We watched a scary movie. It was about taxes.",
			"Boo? BOO?! That's OUR word!",
		},
	},
	{
		Id = "dentist", Zone = "candy", Name = "Dr. Molar, Dentist", Emoji = "🦷", Color = Color3.fromRGB(120, 230, 255), Trick = "Jump",
		Base = { 194, -174, 20 }, Door = { 0, 0, 0, 0 }, Out = 12, Clear = 17, -- cracked cookie near the cake castle
		Prompt = "Say AAAH", Sound = "Shot",
		Lines = {
			"I see 47 cavities. And a small car.",
			"Do you floss? The dance doesn't count.",
			"Candy Land has one dentist. I own nine yachts.",
			"This won't hurt. I'll be in the other room.",
			"Good news: great teeth! Bad news: they're all caramel.",
			"Here's your sticker for being brave. It's made of sugar.",
		},
	},
	{
		Id = "snowman", Zone = "lava", Name = "Snowman Hiding Program", Emoji = "⛄", Color = Color3.fromRGB(150, 225, 255), Trick = "Bells",
		Base = { -182, 94, -30 }, Door = { 0, 0, 0, 0 }, Out = 8, Clear = 17, -- lonely fridge on the lava island
		Prompt = "Ask his name", Sound = "NpcWhistle",
		Lines = {
			"Steve. Human. I have warm blood and everything.",
			"The carrot? It's just how my nose looks. Rude.",
			"I'm not sweating. I'm MELTING. I mean sweating.",
			"I saw what the snowplow did. That's all I can say.",
			"Close the door! You're letting the lava in!",
			"They said: hide where nobody would look. So here I am.",
		},
	},
	{
		Id = "cloud", Zone = "cloud", Name = "The Cloud (Literally)", Emoji = "🐹", Color = Color3.fromRGB(130, 190, 255), Trick = "Still",
		Base = { 190, -218, 0 }, Door = { 0, 0, 0, 0 }, Out = 10, Clear = 17, -- buffering pad
		Prompt = "Pull the plug?", Sound = "Lock",
		Lines = {
			"WHY WOULD YOU DO THAT?! ...okay, it's back.",
			"The hamster would like to talk to your manager.",
			"Congrats, that was the lag you feel sometimes.",
			"Your 14,000 blurry screenshots are safe. Sadly.",
			"Have you tried turning it off and- NO! STOP!",
			"Somewhere, a video call just froze on a funny face.",
		},
	},
} :: { Room }

HiddenRoomPlan.Total = #HiddenRoomPlan.List
HiddenRoomPlan.ById = {} :: { [string]: Room }
for _, room in HiddenRoomPlan.List do
	HiddenRoomPlan.ById[room.Id] = room
end

HiddenRoomPlan.RoomHeight = 2500 -- above the island
HiddenRoomPlan.Size = Vector3.new(48, 18, 40) -- inside of a room; its floor is at local Y = 0, the way out at local +Z
HiddenRoomPlan.Spawn = CFrame.new(0, 3.5, 12) -- looks at the room
HiddenRoomPlan.StarTag = "HiddenRoomStar" -- models that hop when somebody presses the button (UI/HiddenRooms)
HiddenRoomPlan.SpinTag = "HiddenRoomSpin" -- models that turn around the X axis of their PrimaryPart

-- the tricks
HiddenRoomPlan.Dance = { Reach = 15, Seconds = 3 }
HiddenRoomPlan.Knock = { Count = 3, Within = 8, Replies = { "Nobody here. Just a dinosaur.", "Dinosaurs can't knock. Go away!", "...did you bring snacks? Fine." } }
HiddenRoomPlan.Seat = { Seconds = 3 }
HiddenRoomPlan.Jump = { Count = 3, Reach = 6, Up = 2.5, Down = 1, Replies = { "crack", "CRACK", "uh oh" } }
HiddenRoomPlan.Bells = { Order = { 1, 2, 3 }, Places = { 2, 3, 1 }, Within = 20 } -- Places = snowflakes on the bells from left to right
HiddenRoomPlan.Still = { Reach = 5, Seconds = 10, Move = 0.7 }

-- how many of the saved rooms (data.HiddenRooms) exist
function HiddenRoomPlan.Count(found: any): number
	local n = 0
	for _, room in HiddenRoomPlan.List do
		if type(found) == "table" and found[room.Id] then
			n += 1
		end
	end
	return n
end

-- entrance, on the ground of the island; `center` = middle of the island
function HiddenRoomPlan.BaseCFrame(room: Room, center: Vector3): CFrame
	return CFrame.new(center + Vector3.new(room.Base[1], 0, room.Base[2])) * CFrame.Angles(0, math.rad(room.Base[3]), 0)
end

function HiddenRoomPlan.DoorCFrame(room: Room, center: Vector3): CFrame
	local d = room.Door
	return HiddenRoomPlan.BaseCFrame(room, center) * CFrame.new(d[1], d[2], d[3]) * CFrame.Angles(0, math.rad(d[4]), 0)
end

-- ground point where people come out, and what they look at
function HiddenRoomPlan.OutPoint(room: Room, center: Vector3): Vector3
	local p = HiddenRoomPlan.DoorCFrame(room, center) * Vector3.new(0, 0, -room.Out)
	return Vector3.new(p.X, center.Y, p.Z)
end

-- middle of the floor
function HiddenRoomPlan.RoomCFrame(room: Room, center: Vector3): CFrame
	return CFrame.new(HiddenRoomPlan.DoorCFrame(room, center).Position * Vector3.new(1, 0, 1) + Vector3.new(0, center.Y + HiddenRoomPlan.RoomHeight, 0))
end

-- inside the walls (a bit of tolerance, heads and floors are not exact)
function HiddenRoomPlan.Inside(cf: CFrame, at: Vector3): boolean
	local p = cf:PointToObjectSpace(at)
	local s = HiddenRoomPlan.Size
	return math.abs(p.X) < s.X / 2 + 1 and math.abs(p.Z) < s.Z / 2 + 1 and p.Y > -1.5 and p.Y < s.Y + 1.5
end

-- counts jumps from the height of the body alone: a step up of Up studs and back down to Down. state = {} to start with
function HiddenRoomPlan.JumpStep(state: { Low: number?, InAir: boolean? }, y: number): boolean
	state.Low = math.min(state.Low or y, y)
	local over = y - (state.Low :: number)
	if state.InAir then
		if over < HiddenRoomPlan.Jump.Down then
			state.InAir = false
			return true
		end
	elseif over > HiddenRoomPlan.Jump.Up then
		state.InAir = true
	end
	return false
end

return HiddenRoomPlan
