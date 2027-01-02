--!strict

const InteractionClientService = require("../SystemPackage/InteractionClientService")
const NoticeClientService = require(
	"@game/ServerScriptService/Modules/Systems/Presentation/HudSystem/SystemPackage/NoticeClientService"
)

local Module = {}

-- In Start, once NoticeClientService has made the place its messages go.
function Module:Start()
	InteractionClientService:ObserveNotice(function(message)
		NoticeClientService:Show(message)
	end)
end

return Module
