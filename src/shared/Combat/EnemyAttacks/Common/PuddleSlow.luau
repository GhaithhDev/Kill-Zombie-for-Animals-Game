--[[
	PuddleSlow

	Slows the local player while they stand in a slowing puddle (the
	Swampjaw's mud). Each client slows only its own character: it sets the
	Humanoid's WalkSpeed to the game's base speed
	(PlayerWalkSpeed.Base: the default plus speed upgrades) times the puddle's multiplier, and puts
	it back when they step out or the puddle dries up. A slow is a nuisance,
	not damage, so it's safe for the client to own it.

	Other code also holds WalkSpeed (knockback's stun, cutscenes, the intro):
	while it's 0 the slow leaves it alone, and when someone sets a fresh value
	the slow takes that over. On stepping out it only restores the base speed
	if WalkSpeed is still what the slow set, or waits while it's held at 0
	(a cutscene that saved the slowed speed gets fixed when it restores it).
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlayerWalkSpeed = require(ReplicatedStorage.Shared.Modules.PlayerWalkSpeed)

local FLAT = Vector3.new(1, 0, 1)
-- WalkSpeed is stored less precisely than a Lua number, so speeds this
-- close count as the same.
local SAME_SPEED = 0.01

local PuddleSlow = {}

type Puddle = { Center: Vector3, Radius: number, Multiplier: number, Ends: number }

local puddles: { Puddle } = {}
local connection: RBXScriptConnection? = nil
-- The WalkSpeed the slow last set, while it's in charge of it.
local slowedTo: number? = nil

local function same(a: number, b: number): boolean
	return math.abs(a - b) < SAME_SPEED
end

local function humanoid(): Humanoid?
	local character = Players.LocalPlayer.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

-- The strongest slow on the local player now, or nil when they're in none.
local function slowHere(): number?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return nil
	end
	local strongest = nil
	for _, puddle in puddles do
		if ((root.Position - puddle.Center) * FLAT).Magnitude <= puddle.Radius then
			strongest = math.min(strongest or 1, puddle.Multiplier)
		end
	end
	return strongest
end

local function step()
	local now = os.clock()
	for index = #puddles, 1, -1 do
		if now >= puddles[index].Ends then
			table.remove(puddles, index)
		end
	end

	local hum = humanoid()
	local multiplier = slowHere()
	if hum then
		local base = PlayerWalkSpeed.Base(Players.LocalPlayer)
		if multiplier then
			-- Held still by something else (a stun, a cutscene): leave it.
			if hum.WalkSpeed > 0 then
				local target = base * multiplier
				if not same(hum.WalkSpeed, target) then
					hum.WalkSpeed = target
				end
				slowedTo = target
			end
		elseif slowedTo then
			if same(hum.WalkSpeed, slowedTo) then
				hum.WalkSpeed = base
				slowedTo = nil
			elseif hum.WalkSpeed ~= 0 then
				-- Someone set a fresh speed meanwhile; it's theirs.
				slowedTo = nil
			end
		end
	end

	if #puddles == 0 and not slowedTo and connection then
		connection:Disconnect()
		connection = nil
	end
end

-- A puddle centred on `center` (flat), `radius` studs across from its
-- middle, slowing to `multiplier` of the base speed for `seconds`.
function PuddleSlow.Add(center: Vector3, radius: number, multiplier: number, seconds: number)
	table.insert(puddles, { Center = center, Radius = radius, Multiplier = multiplier, Ends = os.clock() + seconds })
	if not connection then
		connection = RunService.Heartbeat:Connect(step)
	end
end

return PuddleSlow
