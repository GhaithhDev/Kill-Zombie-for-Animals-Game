--[[
	FunnelAnalytics

	Logs the game's Creator Hub funnels (Analytics > Funnels), ported from Throw
	Food for Animals. Every call is pcall'd so an analytics failure can never
	break the gameplay it reports on. The onboarding funnel is one-time (no
	funnel session id), so Roblox counts each step once per user and logging a
	step again (a rejoin) is harmless.

	- Onboarding: TutorialService logs reaching the tutorial, the end of the
	  opening cutscene, then each TutorialConfig.Steps entry.
]]

--//Services
local AnalyticsService = game:GetService("AnalyticsService")

local FunnelAnalytics = {}

function FunnelAnalytics.LogOnboardingStep(player: Player, step: number, stepName: string)
	local ok, err = pcall(AnalyticsService.LogOnboardingFunnelStepEvent, AnalyticsService, player, step, stepName)
	if not ok then
		warn(`FunnelAnalytics: onboarding step {step} ({stepName}) failed to log - {err}`)
	end
end

return FunnelAnalytics
