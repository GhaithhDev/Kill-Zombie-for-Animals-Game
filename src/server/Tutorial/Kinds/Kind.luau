--!strict
--[[
	The interface every server tutorial kind follows (a step's Kind in
	TutorialConfig names a module beside this one). Not a kind itself.

	- Validate(step): optional, at Start; errors on a bad config entry.
	- Connect(step, context): hooks whatever finishes this step and calls
	  context.Complete(player, step.Id) when it happens. A step can finish out
	  of order; it just counts as done when its turn comes.
	- IsDone(player, step, context): whether the step is already satisfied (a
	  rejoin, or done another way: a teammate cleared the stage, the animal was
	  sold), so the tutorial can never stall on it. Checked whenever the step
	  becomes current, and again whenever a kind calls context.Recheck(player)
	  because something that could satisfy it changed.
	- Activate(player, step, context): optional, runs once each time the step
	  becomes current (Buy tops the Cash up). context.Once(player, key) is true
	  the first time it's asked for that key, ever (saved), for one-off grants.
]]

export type Context = {
	Services: any,
	Complete: (player: Player, stepId: string) -> (),
	Recheck: (player: Player) -> (),
	Once: (player: Player, key: string) -> boolean,
}

return {}
