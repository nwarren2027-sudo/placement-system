--!strict

-- The phone's page about the city today, and what events look like.

const HoursCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Economy/OpeningHoursSystem/Implementation/HoursCatalog"
)
const DayNightSharedService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/DayNightSystem/SystemPackage/DayNightSharedService"
)
const NavigationClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NavigationClientService"
)
const OpeningHours = require(
	"@game/ServerScriptService/Modules/Systems/Economy/OpeningHoursSystem/SystemPackage/OpeningHours"
)
const Panel = require("@game/ServerScriptService/Modules/Utilities/Panel")
const PartyView = require("./PartyView")
const PhoneClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/PhoneClientService"
)
const WeatherCatalog = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/WeatherSystem/Implementation/WeatherCatalog"
)
const WorldEventClientService = require("../SystemPackage/WorldEventClientService")

const APP_NAME = "City"
const REFRESH_SECONDS = 15

local Module = {}

local function addEvent(page: Instance)
	local view = WorldEventClientService:GetView()
	if not view then
		Panel.createRow(page, 1, "Nothing special right now", "You get a message when it is.", {})
		return
	end
	local minutes = math.ceil((view.EndsAt - workspace:GetServerTimeNow()) / 60)
	local options = {}
	local position = view.Position
	if position then
		table.insert(options, {
			Text = "Show me",
			OnPressed = function()
				NavigationClientService:SetWaypoint({
					Name = view.Place or view.Title,
					Position = Vector2.new(position.X, position.Z),
				})
			end,
		})
	end
	Panel.createRow(
		page,
		1,
		`{view.Icon} {view.Title} · {math.max(minutes, 1)} min left`,
		view.Text,
		options
	)
end

local function render(page: Instance)
	addEvent(page)
	local weather = WeatherCatalog[workspace:GetAttribute("Weather") :: string]
	if weather then
		Panel.createRow(page, 2, `{weather.Icon} {weather.Name}`, "The weather right now", {})
	end
	local now = DayNightSharedService:GetNow()
	for index, kind in HoursCatalog.Summary do
		local hours = kind.Hours
		local isOpen = not hours or OpeningHours.isOpen(hours, now)
		Panel.createRow(
			page,
			2 + index,
			`{if isOpen then "🟢" else "🔴"} {kind.Name}`,
			if hours
				then `{if isOpen then "Open" else "Closed"} · {OpeningHours.format(hours.Opens)} to {OpeningHours.format(
					hours.Closes
				)}`
				else "Open all day and night",
			{}
		)
	end
end

local function refresh()
	PhoneClientService:Refresh(APP_NAME)
end

function Module:Init()
	PhoneClientService:AddApp({ Name = APP_NAME, Icon = "🌴", Order = 1.5, Render = render })
	workspace:GetAttributeChangedSignal("Weather"):Connect(refresh)
	WorldEventClientService:ObserveChanged(function(view)
		refresh()
		PartyView.stop()
		if view and view.Id == "BeachParty" and view.Position then
			PartyView.start(view.Position)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(REFRESH_SECONDS)
			refresh()
		end
	end)
end

return Module
