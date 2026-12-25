--!strict
-- Dramas: two influencers in the player's base start a silly fight and the owner may settle it. All numbers and texts;
-- the server part is DramaService, the bubbles and the card are UI/Drama.
-- Every choice goes well or badly by dice. Well = a short income bonus or a small tip, badly = a rain cloud over
-- both heads and nothing else: nobody leaves, no cash is taken. Not answering is free and makes the next one rarer.
-- Rules for texts: English, kid-friendly, no brands, no real people, no emoji in the bubbles.
--   Fight = what they shout in turns (first line: influencer A), at most LINE characters.
--   Ask, Good, Bad = one sentence on the card, at most TEXT characters. Choice.Text = a button, at most BUTTON.
local Dramas = {}

Dramas.Enabled = true
Dramas.FirstAfter = 10 * 60 -- s in the server before the first one
Dramas.IntervalMin = 12 * 60 -- s between the end of a drama and the next one
Dramas.IntervalMax = 18 * 60
Dramas.IgnoredMax = 3 -- ignored dramas in a row make the break up to this many times longer
Dramas.Retry = 20 -- s until the next try when the moment was wrong
Dramas.Seconds = 45 -- time to choose, then they make up by themselves
Dramas.CardAfter = 5 -- s of shouting before the card slides in
Dramas.SponsorGap = 20 -- s: no drama when a sponsor call is this close

Dramas.Near = 60 -- studs from the owner to the first influencer
Dramas.PairReach = 45 -- studs between the two

Dramas.GoodChance = 0.65
Dramas.TipChance = 0.4 -- of the good endings; the others are Buzz
Dramas.BuzzMult = 1.25 -- income while the internet talks about it
Dramas.BuzzSeconds = 120
Dramas.TipSeconds = 30 -- tip = this many seconds of income
Dramas.MinTip = 100
Dramas.CloudSeconds = 45

Dramas.LINE, Dramas.TEXT, Dramas.BUTTON = 46, 78, 30

export type Choice = { Text: string, Good: string, Bad: string }
export type Drama = { Id: string, Title: string, Fight: { string }, Ask: string, Choices: { Choice } }

Dramas.List = {
	{ Id = "ring_light", Title = "THE RING LIGHT", Fight = {
		"Who took my ring light?",
		"It followed me home.",
		"It has my name on it!",
		"Your name is On/Off Switch?",
	}, Ask = "One ring light, two shiny faces. Who gets it?", Choices = {
		{ Text = "Cut it in half", Good = "Two half moons! Everybody looks mysterious now.", Bad = "Now you own two broken lamps and two sad faces." },
		{ Text = "Take turns, 5 seconds each", Good = "It looks like a disco. The fans love the disco.", Bad = "They spent the whole day counting to five." },
		{ Text = "Give them a candle", Good = "Candle videos are a thing now. You did that.", Bad = "Somebody sneezed. It is very dark in here." },
	} },
	{ Id = "apology", Title = "THE FAKE APOLOGY", Fight = {
		"Your apology video had a dance break!",
		"It was a very sorry dance.",
		"You winked at the end!",
		"I had glitter in my eye.",
	}, Ask = "Was that apology real? You are the judge.", Choices = {
		{ Text = "Film it again, no glitter", Good = "One take, one real tear. The internet forgives.", Bad = "Take 94. Everybody is sorry now, even the camera." },
		{ Text = "The dance was great", Good = "The Sorry Dance is a trend. Everyone is so sorry!", Bad = "The other one wants a dance too. It is not good." },
		{ Text = "Hug it out", Good = "A three-minute hug. Nobody blinked. Beautiful.", Bad = "They got stuck. The hug had to be cut from the video." },
	} },
	{ Id = "sandwich", Title = "THE LAST SANDWICH", Fight = {
		"Somebody ate my sandwich!",
		"It was a fan meetup. For my mouth.",
		"There was a note on it!",
		"The note was the best part.",
	}, Ask = "A sandwich is gone. There are crumbs. Your verdict?", Choices = {
		{ Text = "Make a giant sandwich", Good = "Two metres of sandwich. Peace was never so tasty.", Bad = "Two metres of sandwich fell on the good carpet." },
		{ Text = "Check the cameras", Good = "It was a pigeon! The pigeon has fans now.", Bad = "The cameras show you. Eating it. Awkward." },
		{ Text = "Sandwiches are banned", Good = "Soup stream! Everybody tuned in for the slurping.", Bad = "Secret sandwiches are everywhere. You smell pickles." },
	} },
	{ Id = "dance", Title = "STOLEN DANCE MOVE", Fight = {
		"You stole my elbow move!",
		"Everybody has elbows.",
		"I invented the left one!",
		"I only used the right one!",
	}, Ask = "Who invented the elbow move?", Choices = {
		{ Text = "Dance battle, right now", Good = "It ended in a draw and a very big high five.", Bad = "Both slipped on the same banana. Same elbow." },
		{ Text = "My grandma invented it", Good = "Your grandma is trending. She sends cookies.", Bad = "They called her. She says you never visit." },
		{ Text = "Elbows for everybody", Good = "The Free Elbow Dance is born. The whole base shakes.", Bad = "Three lamps down. Elbows are off the menu." },
	} },
	{ Id = "wifi", Title = "WHO SLOWED THE WI-FI?", Fight = {
		"My stream has three pixels!",
		"Those are my best three pixels.",
		"Stop downloading the whole internet!",
		"I only need half of it.",
	}, Ask = "The Wi-Fi is crying. What now?", Choices = {
		{ Text = "Turn it off and on", Good = "It worked! You are now the official base wizard.", Bad = "It is off. Nobody remembers how to do the on." },
		{ Text = "Put a crown on the router", Good = "The router feels royal. Full bars for everybody!", Bad = "The router wants a throne now. And a day off." },
		{ Text = "Everybody go outside", Good = "They filmed a tree. The tree got a million views.", Bad = "They are back. They say the sun has no skip button." },
	} },
	{ Id = "hat", Title = "SAME HAT, SAME DAY", Fight = {
		"We are wearing the same thing!",
		"I wore it first. In my dreams.",
		"I dream earlier than you!",
		"I nap at noon. Beat that.",
	}, Ask = "Two stars, one outfit. Somebody has to change.", Choices = {
		{ Text = "Call it a uniform", Good = "Fans ask where to buy the uniform. Genius.", Bad = "Now they both have to salute. They hate saluting." },
		{ Text = "Wear it upside down", Good = "Upside-down fashion week starts in your base!", Bad = "One of them walked into a wall. Politely." },
		{ Text = "Say you are twins", Good = "The twin channel is a hit. They finish each other's snacks.", Bad = "Their moms called. Their moms have questions." },
	} },
	{ Id = "thumbnail", Title = "THE SHOCKED FACE", Fight = {
		"That shocked face is MY face!",
		"I was really shocked!",
		"By what?",
		"By how good my face looked!",
	}, Ask = "Who owns the shocked face with the open mouth?", Choices = {
		{ Text = "Only bored faces today", Good = "Bored faces are fresh! Everybody clicks. Yawn.", Bad = "Even the video fell asleep." },
		{ Text = "Bigger mouth wins", Good = "The winner fits four donuts. The loser got the fifth.", Bad = "A fly won. Nobody wants to talk about it." },
		{ Text = "Draw a red arrow on it", Good = "Nobody knows what the arrow means. Everybody clicks!", Bad = "The arrow points at you. Why is it pointing at you?" },
	} },
	{ Id = "prank", Title = "THE PRANK WAR", Fight = {
		"There is jelly in my shoes!",
		"It is called comfort.",
		"I put a duck in your studio.",
		"So THAT is my new manager?",
	}, Ask = "Jelly, ducks, chaos. Stop the prank war?", Choices = {
		{ Text = "Sign a peace treaty", Good = "Signed in ketchup. The most viewed ketchup ever.", Bad = "The pen was a prank pen. Everybody is blue now." },
		{ Text = "The duck decides", Good = "The duck said quack. Everybody agrees with the duck.", Bad = "The duck took over the studio. The duck is strict." },
		{ Text = "More jelly!", Good = "Jelly pool party! Even the neighbours came.", Bad = "Your socks are strawberry. Forever strawberry." },
	} },
	{ Id = "followers", Title = "WHO IS MORE FAMOUS?", Fight = {
		"I have one more follower than you!",
		"That one is your mom.",
		"My mom has great taste!",
		"She follows me too!",
	}, Ask = "They want you to pick your favourite. Careful!", Choices = {
		{ Text = "You are both number one", Good = "Two number ones! Math teachers cry, fans cheer.", Bad = "Who is the first number one? Here we go again..." },
		{ Text = "Ask the mom", Good = "Mom picked both and brought soup. Best episode ever.", Bad = "Mom picked the cat." },
		{ Text = "My favourite is the lamp", Good = "Team Lamp has a fan club. The lamp stays humble.", Bad = "The lamp got a big ego and a bigger power bill." },
	} },
	{ Id = "snoring", Title = "SNORING ON A LIVE STREAM", Fight = {
		"You snored in my live stream!",
		"That was a guest verse.",
		"For two hours?",
		"It was the long version.",
	}, Ask = "The snoring got more likes than the stream.", Choices = {
		{ Text = "Release it as a song", Good = "Number one in the sleepy charts! Zzz-tastic.", Bad = "Everybody who heard it fell asleep. Even you." },
		{ Text = "Nap time for everybody", Good = "The Big Nap Stream. Fans never felt so rested.", Bad = "Now two of them snore. In harmony. It is loud." },
		{ Text = "Buy earplugs", Good = "Silence at last. They call it a premium feature.", Bad = "WHAT? THEY CAN'T HEAR YOU! WHAT?" },
	} },
	{ Id = "plant", Title = "THE PLANT FRIEND", Fight = {
		"You replaced me with a plant!",
		"The plant listens to me.",
		"I listen! What did you say?",
		"See? The plant knows.",
	}, Ask = "A best friend was replaced by a potted plant.", Choices = {
		{ Text = "Invite the plant too", Good = "A trio! The plant gets the best close-ups.", Bad = "The plant did not say hello. How rude." },
		{ Text = "Give the plant a break", Good = "The plant is on holiday. The friends are back!", Bad = "They both miss the plant now. A lot." },
		{ Text = "Water everybody", Good = "Splash stream! Everybody grew by one follower.", Bad = "Wet hair, wet camera, one happy plant." },
	} },
	{ Id = "secret", Title = "THE LEAKED SECRET", Fight = {
		"You told everybody my secret!",
		"I told them it is a secret!",
		"In a video!",
		"A very quiet video!",
	}, Ask = "The secret: somebody sleeps with a night light.", Choices = {
		{ Text = "I have three night lights", Good = "Night lights are cool now! The base glows with pride.", Bad = "Now they talk about YOU. In a very quiet video." },
		{ Text = "Tell a bigger secret", Good = "The floor is made of floor! Everybody is shocked.", Bad = "You ran out of secrets. It took four seconds." },
		{ Text = "Pinky promise, both of you", Good = "The strongest promise there is. Case closed.", Bad = "They used the wrong finger. It does not count." },
	} },
} :: { Drama }

-- what they say after the choice (A, then B) and when nobody settled it
Dramas.Happy = {
	{ "Okay, that was fun.", "Same time next week?" },
	{ "Best friends again!", "We were always best friends." },
	{ "You are the best boss.", "I was about to say that!" },
	{ "I forgive you.", "I forgive you louder!" },
}
Dramas.Sulk = {
	{ "Hmph.", "Double hmph." },
	{ "I am not talking to anybody.", "You are talking right now." },
	{ "Great. Now it is raining.", "Inside. How is it raining inside?" },
	{ "I will remember this.", "Remember what?" },
}
Dramas.Forgot = {
	{ "Wait, why are we fighting?", "No idea. Snack?" },
	{ "This got boring.", "Yeah. Truce?" },
	{ "Nobody is even filming.", "Oh. Then never mind." },
}

Dramas.Titles = { Buzz = "THE INTERNET LOVES IT!", Tip = "THE FANS SENT A TIP!", Cloud = "WELL... THAT WENT BADLY" }

function Dramas.Tip(incomePerSecond: number): number
	local raw = math.max(Dramas.MinTip, incomePerSecond * Dramas.TipSeconds)
	local unit = 10 ^ math.max(0, math.floor(math.log10(raw)) - 1) -- two significant digits
	return math.floor(raw / unit + 0.5) * unit
end

return Dramas
