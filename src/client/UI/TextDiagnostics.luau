--!strict
--[[
	TextDiagnostics (temporary)

	Prints one line to the client console 15 seconds after joining, so a phone
	can show what the text fixes see: open the console on a phone by typing
	/console in chat, Client tab, and look for [TextDiag]. VERSION says
	which build the server runs. Delete this module once the flicker is settled.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TextService = game:GetService("TextService")
local Workspace = game:GetService("Workspace")

local VERSION = "text-fix-5"

local TextDiagnostics = {}

local function describe(label: Instance?): string
	if not label or not (label:IsA("TextLabel") or label:IsA("TextButton")) then
		return "missing"
	end
	return string.format(
		"ts=%d scaled=%s snap=%s abs=%dx%d bounds=%dx%d fits=%s",
		label.TextSize,
		tostring(label.TextScaled),
		tostring(label:GetAttribute("TextSnap")),
		label.AbsoluteSize.X,
		label.AbsoluteSize.Y,
		label.TextBounds.X,
		label.TextBounds.Y,
		tostring(label.TextFits)
	)
end

function TextDiagnostics.Start()
	task.delay(15, function()
		local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
		local camera = Workspace.CurrentCamera
		local probe = playerGui:FindFirstChild("BillboardTextScalerProbe") :: ScreenGui?
		local font = Font.new("rbxasset://fonts/families/FredokaOne.json")
		local ok20, offset20 = pcall(TextService.GetTextSizeOffsetAsync, TextService, 20, font)
		local ok40, offset40 = pcall(TextService.GetTextSizeOffsetAsync, TextService, 40, font)

		local hud = playerGui:FindFirstChild("HUD")
		local weapons = hud and hud:FindFirstChild("Weapons", true)
		local weaponsLabel = weapons and weapons:FindFirstChild("TextLabel", true)
		local special = hud and hud:FindFirstChild("SpecialAttack", true)
		local specialLabel = special and special:FindFirstChild("TextLabel", true)

		local padSize = "none"
		local pads = Workspace:FindFirstChild("Functional")
		pads = pads and pads:FindFirstChild("WeaponPads")
		if pads then
			for _, gui in pads:GetDescendants() do
				if gui:IsA("BillboardGui") then
					padSize = tostring(gui.Size)
					break
				end
			end
		end

		print(
			string.format(
				"[TextDiag] %s | textSize=%s offset20=%s offset40=%s | viewport=%s probe=%s | weapons: %s | special: %s | pad=%s",
				VERSION,
				tostring(GuiService.PreferredTextSize),
				ok20 and tostring(offset20) or "err",
				ok40 and tostring(offset40) or "err",
				tostring(camera and camera.ViewportSize),
				tostring(probe and probe.AbsoluteSize),
				describe(weaponsLabel),
				describe(specialLabel),
				padSize
			)
		)
	end)
end

return TextDiagnostics
