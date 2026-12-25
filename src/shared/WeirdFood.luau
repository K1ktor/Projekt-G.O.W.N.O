-- WeirdFood: the menu of the food trucks on the hub (FoodService, UI/FoodMenu, WeirdFood.client). You pay per dish,
-- nothing is saved. A dish only changes how you LOOK for a while: no speed, no jump, no hitbox, no income.
-- New dish = a line here + an entry in LOOKS of client/WeirdFood.client. Prices are flat and small on purpose.
local WeirdFood = {}

export type Dish = { Id: string, Name: string, Emoji: string, Text: string, Price: number, Color: Color3 }

WeirdFood.List = {
	{ Id = "soda", Name = "Helium Soda", Emoji = "🥤", Text = "Your feet will miss the floor.", Price = 250, Color = Color3.fromRGB(70, 180, 240) },
	{ Id = "chili", Name = "Dragon Chili", Emoji = "🌶️", Text = "Please don't breathe on anyone.", Price = 300, Color = Color3.fromRGB(240, 70, 50) },
	{ Id = "burger", Name = "XXXL Burger", Emoji = "🍔", Text = "You don't eat it. You become it.", Price = 400, Color = Color3.fromRGB(240, 150, 50) },
	{ Id = "slushie", Name = "Brain Freeze", Emoji = "🧊", Text = "Head goes in the ice cube.", Price = 500, Color = Color3.fromRGB(110, 200, 255) },
	{ Id = "burrito", Name = "Bean Burrito", Emoji = "🌯", Text = "Warn your friends first.", Price = 600, Color = Color3.fromRGB(130, 190, 60) },
	{ Id = "melon", Name = "Watermelon", Emoji = "🍉", Text = "Swallowed in one bite. It shows.", Price = 750, Color = Color3.fromRGB(60, 180, 90) },
	{ Id = "gum", Name = "Bubble Gum Soup", Emoji = "🫧", Text = "Blow. Bigger. Bigger! Oops.", Price = 900, Color = Color3.fromRGB(255, 120, 190) },
	{ Id = "popcorn", Name = "Popcorn Surprise", Emoji = "🍿", Text = "The surprise: it's still popping.", Price = 1_000, Color = Color3.fromRGB(230, 70, 70) },
	{ Id = "egg", Name = "Mystery Egg", Emoji = "🥚", Text = "Congratulations, you are a parent.", Price = 1_200, Color = Color3.fromRGB(240, 200, 80) },
	{ Id = "donut", Name = "Disco Donut", Emoji = "🍩", Text = "The party is inside you now.", Price = 1_500, Color = Color3.fromRGB(180, 90, 250) },
	{ Id = "cake", Name = "Upside-Down Cake", Emoji = "🍰", Text = "Finally, a cake that does what it says.", Price = 2_000, Color = Color3.fromRGB(255, 160, 90) },
} :: { Dish }

-- a random dish from the list, every one with the same chance
WeirdFood.Surprise = { Id = "surprise", Name = "Chef's Secret", Emoji = "❓", Price = 350, Color = Color3.fromRGB(110, 110, 140), Text = `1 random dish out of {#WeirdFood.List}, same chance for each.` } :: Dish

WeirdFood.ById = { surprise = WeirdFood.Surprise } :: { [string]: Dish }
for _, d in WeirdFood.List do
	WeirdFood.ById[d.Id] = d
end

WeirdFood.Seconds = 40 -- how long one dish works
WeirdFood.Gap = 1.5 -- s between two orders
WeirdFood.Reach = 12 -- studs to the counter for the prompt; the server allows a bit more

WeirdFood.CounterName = "FoodCounter" -- part of every food truck model (IslandDecor/HubProps)
WeirdFood.PromptName = "WeirdFoodPrompt"

return WeirdFood
