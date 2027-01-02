--!strict

-- Speeds are in studs per second, which is close to km/h.
local Module = {}

-- Model is the name in MapTools.Props.
Module.Vehicles = {
	Sports = {
		Model = "CarWhite",
		Name = "Sports Car",
		Handling = {
			Mass = 300,
			TopSpeed = 170,
			ReverseSpeed = 35,
			Acceleration = 62,
			Braking = 125,
			Grip = 1.1,
			SteerAngle = 34,
			Drive = "Rear",
			Sag = 0.32,
		},
		Seats = { Vector3.new(-1.45, 1.1, 1.4), Vector3.new(1.45, 1.1, 1.4) },
		FloorHeight = 1,
		WindowHeight = 3.2,
		Cabin = NumberRange.new(-1, 4),
	},
	Sedan = {
		Model = "Sedan",
		Name = "Sedan",
		Handling = {
			Mass = 340,
			TopSpeed = 125,
			ReverseSpeed = 30,
			Acceleration = 38,
			Braking = 95,
			Grip = 0.85,
			SteerAngle = 34,
			Drive = "Front",
			Sag = 0.5,
		},
		Seats = {
			Vector3.new(-1.5, 1.5, -0.4),
			Vector3.new(1.5, 1.5, -0.4),
			Vector3.new(-1.5, 1.5, 2.9),
			Vector3.new(1.5, 1.5, 2.9),
		},
		FloorHeight = 1.1,
		WindowHeight = 3.5,
		Cabin = NumberRange.new(-2, 4.5),
		WheelSpots = { FrontZ = -4.9, RearZ = 5, Side = 2.95, Radius = 1.3 },
	},
	Pickup = {
		Model = "PickupBronze",
		Name = "Pickup Truck",
		Handling = {
			Mass = 460,
			TopSpeed = 110,
			ReverseSpeed = 30,
			Acceleration = 44,
			Braking = 80,
			Grip = 0.8,
			SteerAngle = 31,
			Drive = "All",
			Sag = 0.7,
		},
		Seats = {
			Vector3.new(-1.3, 2.9, -1.6),
			Vector3.new(1.3, 2.9, -1.6),
			Vector3.new(-1.3, 2.9, 1),
			Vector3.new(1.3, 2.9, 1),
		},
		FloorHeight = 2,
		WindowHeight = 4.7,
		Cabin = NumberRange.new(-3, 2.5),
	},
	Van = {
		Model = "Van",
		Name = "Van",
		Handling = {
			Mass = 520,
			TopSpeed = 95,
			ReverseSpeed = 25,
			Acceleration = 27,
			Braking = 70,
			Grip = 0.65,
			SteerAngle = 31,
			Drive = "Rear",
			Sag = 0.7,
		},
		Seats = { Vector3.new(-1.7, 2.6, -2.4), Vector3.new(1.7, 2.6, -2.4) },
		FloorHeight = 1.3,
		WindowHeight = 4.2,
		Cabin = NumberRange.new(-4, 8.4),
		WheelSpots = { FrontZ = -6, RearZ = 5.5, Side = 3.28, Radius = 1.5 },
	},
} :: { [string]: any }

return Module
