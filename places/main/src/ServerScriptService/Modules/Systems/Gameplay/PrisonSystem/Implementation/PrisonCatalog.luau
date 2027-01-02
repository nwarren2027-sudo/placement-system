--!strict

type DutyStep = {
	Text: string,
	Place: string,
	Position: Vector3,
	Action: string,
	Seconds: number,
	Carry: string?,
}
type Duty = { Name: string, Icon: string, Position: Vector3, Steps: { DutyStep } }

local Module = {}

-- For being caught at each alert. Working and training take time off.
Module.SentenceSeconds = { 90, 180, 300 }
Module.DutySeconds = 30
Module.WorkoutSeconds = 15

-- The intake hall, and the forecourt of Police HQ for those who get out.
Module.Arrival = CFrame.new(3092, 16.4, -3465) * CFrame.Angles(0, math.pi / 2, 0)
Module.Return = CFrame.new(-1480, 14.8, -1490) * CFrame.Angles(0, math.pi, 0)
-- Inside the wall, and behind the visitors' building. Seen from above.
Module.Min, Module.Max = Vector2.new(2598, -3724), Vector2.new(3202, -3406)

-- Roblox's own jumpsuit, without its print.
Module.Jumpsuit = 104893588564095
Module.JumpsuitColor = Color3.fromRGB(232, 112, 38)

-- The bench presses in the yard.
Module.Benches = {
	Vector3.new(2768, 15, -3679),
	Vector3.new(2784, 15, -3679),
	Vector3.new(2800, 15, -3679),
}
-- In the order the screen lists them.
Module.DutyOrder = { "Laundry", "Kitchen", "Workshop" }
Module.Duties = {
	Laundry = {
		Name = "Laundry",
		Icon = "🧺",
		Position = Vector3.new(3036, 16, -3660),
		Steps = {
			{
				Text = "Collect the dirty laundry",
				Place = "Laundry room",
				Position = Vector3.new(3024, 15, -3659),
				Action = "Collect",
				Seconds = 2,
			},
			{
				Text = "Wash it",
				Place = "Washing machines",
				Position = Vector3.new(3047, 15, -3673),
				Action = "Wash",
				Seconds = 4,
				Carry = "Groceries",
			},
			{
				Text = "Bring the clean clothes to Cell Block B",
				Place = "Cell Block B",
				Position = Vector3.new(2999, 15, -3530),
				Action = "Hand out",
				Seconds = 2,
				Carry = "Groceries",
			},
		},
	},
	Kitchen = {
		Name = "Kitchen",
		Icon = "🍳",
		Position = Vector3.new(2892, 16, -3627),
		Steps = {
			{
				Text = "Cook lunch",
				Place = "Stoves",
				Position = Vector3.new(2869, 15, -3627),
				Action = "Cook",
				Seconds = 5,
			},
			{
				Text = "Serve it in the cafeteria",
				Place = "Cafeteria",
				Position = Vector3.new(2912, 15, -3591),
				Action = "Serve",
				Seconds = 3,
				Carry = "Meal",
			},
			{
				Text = "Wash the dishes",
				Place = "Kitchen sink",
				Position = Vector3.new(2904, 15, -3627),
				Action = "Wash up",
				Seconds = 4,
			},
		},
	},
	Workshop = {
		Name = "Workshop",
		Icon = "🔨",
		Position = Vector3.new(3080, 16, -3667),
		Steps = {
			{
				Text = "Cut the wood",
				Place = "Workbench",
				Position = Vector3.new(3108, 15, -3667),
				Action = "Cut",
				Seconds = 3,
			},
			{
				Text = "Build the crate",
				Place = "Workbench",
				Position = Vector3.new(3094, 15, -3681),
				Action = "Build",
				Seconds = 3,
				Carry = "Parts",
			},
			{
				Text = "Bring the crate to the property room",
				Place = "Property room",
				Position = Vector3.new(3052, 15, -3475),
				Action = "Put down",
				Seconds = 2,
				Carry = "Crate",
			},
		},
	},
} :: { [string]: Duty? }

function Module.isInside(position: Vector3): boolean
	return position.X >= Module.Min.X
		and position.X <= Module.Max.X
		and position.Z >= Module.Min.Y
		and position.Z <= Module.Max.Y
end

return Module
