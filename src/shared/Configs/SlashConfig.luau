--[[
	SlashConfig

	How the melee slash effects move and how big they are (the Slash juice
	component, Combat/Juice/Slash). Which effect each chain step plays, and in
	what colour, is the weapon's own `Slash` juice entry in WeaponsConfig; this
	file holds what every weapon shares. Times are seconds on the juice clock
	(slow motion slows them, hit-stop holds them); distances are studs; angles
	are degrees. Sizes are for a weapon whose Size is 1: its Size, and
	FINISHER.SCALE on a finisher, multiply them.

	The look (textures, glow, brightness, particle shapes) is on the templates
	in ReplicatedStorage.Shared.Assets.Effects.Slash (Studio), so it's tuned by
	editing them:
	  Holder      an invisible anchored part each beam effect hangs its
	              attachments on
	  GlowBeam    the coloured glow of an arc (VFX Studio "trail" #36: wispy
	              energy strands)
	  CoreBeam    its white-hot edges (VFX Studio "trail" #3: crisp thin lines)
	  StreakGlow, StreakCore
	              a camera-facing streak (VFX Studio "trail" textures: wispy
	              energy strands under a bright soft band): a thrust's spear
	              and the streak across a hit enemy
	  ImageQuad   an invisible thin part with a glowing SurfaceGui image on both
	              faces, for ARC.LAYERS (TextureQuad sets its image)
	  Sparks      ParticleEmitter of needle shards (VFX Studio "shard" #4) that
	              fly along their velocity
	  Flare       ParticleEmitter of a star flare (VFX Studio), the flash of a hit
	  Burst       ParticleEmitter of a spiky radial burst (VFX Studio) behind it
	Every texture is from the VFX Studio plugin's library. A Beam lays its
	texture's height along its length and its width across it (the texture's
	left on the attachments' SecondaryAxis side, which BeamArc points outward),
	so beam textures are tall strips, like VFX Studio's "trail" results.
	The arcs' glow is only partly additive (GlowBeam LightEmission 0.45), so its
	colour survives against the bright daytime ground; the cores, streaks and
	particles are fully additive (LightEmission 1), white-hot. A Brightness
	above the Lighting Bloom's Threshold blooms. Particles keep the time scale
	they were emitted with and don't pause for hit-stop.
]]

local SlashConfig = {}

-- The colour of the cores, the streaks' centres and the white sparks.
SlashConfig.CORE_COLOR = Color3.new(1, 1, 1)

-- Studs: teammates' slashes further than this from the camera aren't drawn.
SlashConfig.REMOTE_MAX_DISTANCE = 150

-- Seconds an effect runs before hit-stop can hold it. Hit-stop starts the
-- same frame a slash does, and a slash held at its very start is invisible
-- (no width yet); this lets it open first, then freezes it.
SlashConfig.FREEZE_AFTER = 0.04

-- Share of the way through a sweep (or a thrust's growth) at which its shards
-- are flung off the head (or the tip).
SlashConfig.SPARK_AT = 0.97

-- Arc: a crescent swept along the swing. Its head travels TRAVEL degrees
-- through the swing over SWEEP_TIME (Quad Out), drawing the arc behind it up
-- to SPAN degrees long; then the tail chases the head (DISSOLVE of the way) as
-- it thins and fades over FADE_TIME. It's widest near its head (PEAK of the
-- way along), thin at its tail and rounded at its head.
SlashConfig.ARC = {
	SEGMENTS = 8, -- beams along the arc (more is smoother, each costs a little)
	TRAVEL = 230, -- degrees the head moves through the sweep
	SPAN = 150, -- degrees the drawn arc reaches at most
	SWEEP_TIME = 0.11, -- seconds for the head's travel
	GROW_TIME = 0.05, -- seconds for its width to open from nothing
	FADE_TIME = 0.2, -- seconds to dissolve after the sweep
	DISSOLVE = 0.85, -- share of the span the tail eats while fading
	FADE_WIDTH = 0.4, -- its width at the end of the fade, as a share
	RADIUS = 6, -- studs from the centre to its outer edge
	WIDTH = 3.2, -- studs across at its widest
	TAIL_WIDTH = 0.04, -- share of WIDTH at the very tail
	HEAD_WIDTH = 0.3, -- share of WIDTH at the very head
	PEAK = 0.78, -- where along it (0 tail, 1 head) it's widest
	TAIL_FADE = 0.6, -- how fast it fades toward its tail (higher fades more of it)
	FORWARD = 0.5, -- studs ahead of the root its centre sits
	PITCH = 22, -- degrees its far side tips up toward the camera behind the player, so a flat swing isn't seen edge-on
	HEIGHT = 0.3, -- studs above the HumanoidRootPart's centre (a step's Height overrides it)
	DRIFT = 1, -- studs it slides forward over its life
	-- Crescent images from VFX Studio's library laid with the beam crescent
	-- (TextureQuad, flat squares in the arc's plane), turning with its middle.
	-- Each: Image (an asset id), Size (the square's side, times the arc's
	-- radius), Edge (how far out from the square's centre the crescent's outer
	-- edge is, as a share of its side: the square is placed so that edge sits
	-- on the arc's circle), TextureAngle (degrees clockwise from the image's
	-- top where its crescent's middle points), Lag (degrees it trails the
	-- arc's middle), Transparency (at its brightest), Brightness (above 1
	-- glows) and Tint (true: the weapon's colour; false: CORE_COLOR).
	LAYERS = {
		-- VFX Studio slash #8: a soft glowing crescent.
		{ Image = "rbxassetid://12402894729", Size = 2.4, Edge = 0.17, TextureAngle = 0, Lag = 8, Transparency = 0.05, Brightness = 3, Tint = true },
		-- VFX Studio slash #9: a sharp, thin crescent, the white-hot edge.
		{ Image = "rbxassetid://12402896266", Size = 2.0, Edge = 0.2, TextureAngle = 0, Lag = 0, Transparency = 0, Brightness = 4, Tint = false },
	},
	HEAD_SPARKS = 7, -- shards flung off the head as the sweep ends
	HEAD_SPREAD = 40, -- degrees those shards stray from the way the head was moving
}

-- Ring: a finisher's shockwave at a thrust's tip (facing along it) or on the
-- ground under a smash: ring images from VFX Studio's library growing from
-- START_RADIUS to END_RADIUS (Quad Out) while they turn and fade.
SlashConfig.RING = {
	TIME = 0.35, -- seconds to grow and fade
	START_RADIUS = 1, -- studs, its outer edge as it appears
	END_RADIUS = 7, -- studs, its outer edge as it vanishes
	-- The images, drawn first to last, each a flat square (TextureQuad):
	-- Image (an asset id), Edge (the ring's outer radius as a share of the
	-- image's side: the square is sized so that edge is the ring's radius),
	-- Spin (degrees it turns over its life), FadePower (higher holds it bright
	-- longer before it fades), Transparency (at its brightest), Brightness
	-- (above 1 glows) and Tint (true: the weapon's colour; false: CORE_COLOR).
	LAYERS = {
		-- VFX Studio "impact" #22: a spiky burst ring.
		{ Image = "rbxassetid://9573351641", Edge = 0.48, Spin = 60, FadePower = 1, Transparency = 0, Brightness = 3, Tint = true },
		-- VFX Studio "ring" #12: a clean glowing ring, the white-hot edge.
		{ Image = "rbxassetid://100035775651006", Edge = 0.47, Spin = 0, FadePower = 1.5, Transparency = 0, Brightness = 4, Tint = false },
	},
	GROUND_PROBE = 12, -- studs down from the arc's end to look for the ground
	PROBE_LIFT = 2, -- studs above that point the ray starts, for an arc ending below the floor
	GROUND_OFFSET = 0.15, -- studs above the ground it lies, so it doesn't flicker into it
	DUST_COLOR = Color3.fromRGB(200, 185, 160), -- the puff where a ground ring starts
	DUST_PARTICLES = 14, -- particles in that puff
	SPARKS = 12, -- shards bursting out from its centre
}

-- Thrust: a spear of light shooting out ahead, from START studs in front of
-- the root to START + LENGTH, over GROW_TIME; it then thins and fades.
SlashConfig.THRUST = {
	GROW_TIME = 0.06, -- seconds to shoot out to full length
	HOLD_TIME = 0.04, -- seconds it stays at full brightness
	FADE_TIME = 0.18, -- seconds to thin and fade out
	START = 0.8, -- studs in front of the root where its back end sits
	LENGTH = 9, -- studs long at full length
	WIDTH = 2.4, -- studs across the glow at its widest
	CORE_WIDTH = 0.9, -- studs across the white core
	TIP_WIDTH = 0.15, -- share of those widths left at the tip, so it comes to a point
	HEIGHT = 0.1, -- studs above the HumanoidRootPart's centre (a step's Height overrides it)
	DRIFT = 1.5, -- studs it slides forward over its life
	TIP_SPARKS = 9, -- shards bursting forward from its tip
	TIP_SPREAD = 35, -- degrees those shards stray from straight ahead
}

-- Impact: what a swing does to each enemy it hits (local player only): a star
-- flare and a spiky burst (VFX Studio textures on the Flare and Burst
-- emitters), shards bursting out and a bright streak across it along the
-- swing (crossed on a thrust or a finisher). The streak snaps out over
-- GROW_TIME and thins away over FADE_TIME.
SlashConfig.IMPACT = {
	FLARE_SIZE = 4.5, -- studs across the star flare at its biggest
	BURST_SIZE = 7, -- studs across the spiky burst at its biggest
	SPARKS = 9, -- shards per hit
	GROW_TIME = 0.05, -- seconds for the streak to snap out
	FADE_TIME = 0.17, -- seconds for it to thin away
	LENGTH_SHARE = 1.1, -- streak length, as a share of the enemy's widest side
	MIN_LENGTH = 4, -- studs, after the weapon's Size and the finisher scale
	MAX_LENGTH = 18, -- studs, likewise (a boss's streak stops here)
	WIDTH = 1.6, -- studs across the glow
	CORE_WIDTH = 0.6, -- studs across the white core
	CROSS_ANGLE = 70, -- degrees between a cross's two streaks
	MAX_PER_SWING = 4, -- enemies one swing draws impacts on, at most
}

-- Sparks and flares: emitted from a throwaway attachment, which goes once the
-- longest-lived particle could be gone.
SlashConfig.PARTICLES = {
	CLEANUP_AFTER = 0.6, -- seconds (on the juice clock)
}

-- The last step of a chain marked Finisher: everything bigger and brighter.
SlashConfig.FINISHER = {
	SCALE = 1.25, -- arc radius and width, thrust, ring and impact size
	SPARKS_MULTIPLIER = 2, -- times every shard count
}

return SlashConfig
