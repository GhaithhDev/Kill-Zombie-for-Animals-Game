--!strict
--[[
	The interface every client tutorial kind follows (a step's Kind in
	TutorialConfig names a module beside this one). Not a kind itself.

	- Guide(step, device): called every TutorialConfig.POINTER.REFRESH_INTERVAL
	  while the step is current and nothing else has the camera. Returns what to
	  show: the banner's Hint, a world Target for the arrow and beam (with its
	  Label, and ShowBox false for something too big to outline) and/or a Button
	  to spotlight. A kind may also help along here (Place takes the animal out
	  of the backpack once the player is at their base).
]]

export type Target = BasePart | Model | Vector3

export type Guide = {
	Hint: string?,
	Target: Target?,
	Label: string?,
	ShowBox: boolean?,
	Button: GuiObject?,
}

return {}
