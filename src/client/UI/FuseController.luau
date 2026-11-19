--[[
	FuseController

	Drives Main.Frames.Fuse, opened by walking onto the fuse station
	(PopupController pairs it with Workspace.Functional.OpenFrames.Fuse by name).

	The frame shows one of two views at a time: FusePanel (the three slots and
	the Fuse button) and PetPicker, opened from an empty slot's + and left again
	by picking a pet or pressing Back. The picker lists the animal Tools in the
	Backpack and character, the same source SellAnimalsController uses. Once one
	is picked, every animal that isn't the same species at the same size is
	dimmed; Huge ones (nothing bigger to make) are always dimmed and tagged MAX.

	Reads from StarterGui.Main.Frames.Fuse: FusePanel{Hint, Slots.Slot1..3
	{AnimalPicture, Size, AddButton, RemoveButton}, Stats{Selected, Result},
	FuseButton}, PetPicker{PetList.UIGridLayout.PetCard{AnimalPicture,
	AnimalName, Size, Dim, Select}, EmptyText, BackButton}.
	(Ported from Throw Food for Animals; sizes instead of weights.)
]]

--//Services
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

--//Configs
local AnimalsConfig = require(ReplicatedStorage.Shared.Configs.AnimalsConfig)
local FuseConfig = require(ReplicatedStorage.Shared.Configs.FuseConfig)
local RemoteConfig = require(ReplicatedStorage.Shared.Configs.RemoteConfig)

--//Packages
local Net = require(ReplicatedStorage.Shared.Packages.Net)
local TextTemplate = require(ReplicatedStorage.Shared.Packages.TextTemplate)

--//Controllers
local FuseRevealController = require(script.Parent.Parent.Animals.FuseRevealController)
local PopupController = require(script.Parent.PopupController)
local UIRef = require(script.Parent.UIRef)

local TEXT = FuseConfig.TEXT

local localPlayer = Players.LocalPlayer

type PetEntry = { Id: string, Name: string, Size: string }

local FuseController = {}

local fuseFrame: Frame
local fusePanel: Frame
local petPicker: Frame
local petList: ScrollingFrame
local cardTemplate: Frame
local emptyText: TextLabel
local hintLabel: TextLabel
local slots: { Frame } = {}
local selectedLabel: TextLabel
local resultLabel: TextLabel

local pets: { [string]: PetEntry } = {}
local selected: { string } = {}
local isFusing = false
local refreshQueued = false

local function DisplayName(pet: PetEntry): string
	return AnimalsConfig.GetDisplayName(pet.Name, pet.Size)
end

local function SizeIndex(size: string): number
	return table.find(AnimalsConfig.SIZE_ORDER, size) or 0
end

-- The first picked pet, which every other pick must match.
local function SelectedLead(): PetEntry?
	return selected[1] and pets[selected[1]]
end

local function CanFuse(pet: PetEntry): boolean
	return AnimalsConfig.NextSize(pet.Size) ~= nil
end

local function Matches(pet: PetEntry, lead: PetEntry?): boolean
	return CanFuse(pet) and (lead == nil or (pet.Name == lead.Name and pet.Size == lead.Size))
end

local function CollectPets()
	table.clear(pets)
	for _, container in { localPlayer:FindFirstChildOfClass("Backpack"), localPlayer.Character } do
		if not container then
			continue
		end
		for _, tool in container:GetChildren() do
			local animalId = tool:IsA("Tool") and tool:GetAttribute("AnimalId")
			local animalName = animalId and tool:GetAttribute("AnimalName")
			local size = animalId and tool:GetAttribute("Size")
			if typeof(animalId) == "string" and typeof(animalName) == "string" and AnimalsConfig.IsSize(size) then
				pets[animalId] = { Id = animalId, Name = animalName, Size = size }
			end
		end
	end

	for index = #selected, 1, -1 do
		if not pets[selected[index]] then
			table.remove(selected, index)
		end
	end
end

local function RenderSlots()
	for index, slot in slots do
		local pet = selected[index] and pets[selected[index]]
		local picture = slot:FindFirstChild("AnimalPicture") :: ImageLabel
		local petConfig = pet and AnimalsConfig.Pets[pet.Name]
		picture.Visible = pet ~= nil
		picture.Image = if petConfig then petConfig.Image else ""
		;(slot:FindFirstChild("AddButton") :: TextButton).Visible = pet == nil
		;(slot:FindFirstChild("RemoveButton") :: TextButton).Visible = pet ~= nil
		;(slot:FindFirstChild("Size") :: TextLabel).Text = if pet then pet.Size else ""
	end

	local lead = SelectedLead()
	if not lead then
		hintLabel.Text = TEXT.HINT_EMPTY
		selectedLabel.Text = TEXT.SELECTED_EMPTY
		resultLabel.Text = TEXT.RESULT_EMPTY
		return
	end

	local missing = FuseConfig.PETS_REQUIRED - #selected
	hintLabel.Text = if missing > 0
		then TextTemplate.Fill(TEXT.HINT_MORE, { missing = missing, name = DisplayName(lead) })
		else TEXT.HINT_READY
	selectedLabel.Text = TextTemplate.Fill(TEXT.SELECTED, { name = DisplayName(lead) })
	local nextSize = AnimalsConfig.NextSize(lead.Size)
	resultLabel.Text = TextTemplate.Fill(TEXT.RESULT, { name = AnimalsConfig.GetDisplayName(lead.Name, nextSize) })
end

local function ShowPanel()
	petPicker.Visible = false
	fusePanel.Visible = true
end

local function PickPet(animalId: string)
	local pet = pets[animalId]
	if not pet or #selected >= FuseConfig.PETS_REQUIRED then
		return
	end
	if not CanFuse(pet) then
		hintLabel.Text = TEXT.HINT_MAX
		return
	end
	if not Matches(pet, SelectedLead()) then
		return
	end
	table.insert(selected, animalId)
	RenderSlots()
	ShowPanel()
end

-- Pets already in a slot are left out, and ones that can't go with the pick
-- are dimmed rather than hidden so it's clear why they can't be picked.
-- Grouped by species, then biggest first, so the threes sit together.
local function RenderCards()
	for _, child in petList:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local sorted: { PetEntry } = {}
	for _, pet in pets do
		if not table.find(selected, pet.Id) then
			table.insert(sorted, pet)
		end
	end
	table.sort(sorted, function(a, b)
		if a.Name ~= b.Name then
			return a.Name < b.Name
		end
		if a.Size ~= b.Size then
			return SizeIndex(a.Size) > SizeIndex(b.Size)
		end
		return a.Id < b.Id
	end)

	local lead = SelectedLead()
	for order, pet in sorted do
		local petConfig = AnimalsConfig.Pets[pet.Name]

		local card = cardTemplate:Clone()
		card.Name = pet.Id
		card.LayoutOrder = order
		;(card:FindFirstChild("AnimalName") :: TextLabel).Text = pet.Name
		;(card:FindFirstChild("Size") :: TextLabel).Text = if CanFuse(pet) then pet.Size else `{pet.Size} ({TEXT.MAX_TAG})`
		;(card:FindFirstChild("AnimalPicture") :: ImageLabel).Image = if petConfig then petConfig.Image else ""
		;(card:FindFirstChild("Dim") :: Frame).Visible = not Matches(pet, lead)
		;(card:FindFirstChild("Select") :: TextButton).Activated:Connect(function()
			PickPet(pet.Id)
		end)
		card.Parent = petList
	end

	emptyText.Visible = #sorted == 0
end

local function ShowPicker()
	if isFusing then
		return
	end
	RenderCards()
	petList.CanvasPosition = Vector2.zero
	fusePanel.Visible = false
	petPicker.Visible = true
end

-- Deferred so a respawn handing back a whole inventory of Tools at once
-- rebuilds once rather than once per Tool.
local function QueueRefresh()
	if refreshQueued or not fuseFrame.Visible then
		return
	end
	refreshQueued = true
	task.defer(function()
		refreshQueued = false
		CollectPets()
		RenderSlots()
		if petPicker.Visible then
			RenderCards()
		end
	end)
end

local function WatchContainer(container: Instance)
	container.ChildAdded:Connect(QueueRefresh)
	container.ChildRemoved:Connect(QueueRefresh)
	QueueRefresh()
end

local function OnFuseActivated()
	if isFusing or #selected < FuseConfig.PETS_REQUIRED then
		return
	end

	-- Read now: the server takes the pets, so they're gone from the Backpack by
	-- the time it answers.
	local petNames = {}
	for _, animalId in selected do
		table.insert(petNames, pets[animalId].Name)
	end

	isFusing = true
	local ok, result = pcall(Net.Invoke, Net, RemoteConfig.Fuse.FusePets.Name, table.clone(selected))
	if ok and result then
		table.clear(selected)
		RenderSlots()
		PopupController.Close(fuseFrame)
		FuseRevealController.Play(petNames, result)
	elseif not ok then
		warn(`FuseController: fusing failed: {result}`)
	end
	isFusing = false
end

local function BuildUI(mainFrames: Instance)
	fuseFrame = mainFrames:WaitForChild(FuseConfig.STATION_NAME) :: Frame

	fusePanel = fuseFrame:WaitForChild("FusePanel") :: Frame
	hintLabel = fusePanel:WaitForChild("Hint") :: TextLabel

	local slotsFrame = fusePanel:WaitForChild("Slots")
	for index = 1, FuseConfig.PETS_REQUIRED do
		local slot = slotsFrame:WaitForChild(`Slot{index}`) :: Frame
		slots[index] = slot
		;(slot:WaitForChild("AddButton") :: TextButton).Activated:Connect(ShowPicker)
		;(slot:WaitForChild("RemoveButton") :: TextButton).Activated:Connect(function()
			if selected[index] and not isFusing then
				table.remove(selected, index)
				RenderSlots()
			end
		end)
	end

	local statsFrame = fusePanel:WaitForChild("Stats")
	selectedLabel = statsFrame:WaitForChild("Selected") :: TextLabel
	resultLabel = statsFrame:WaitForChild("Result") :: TextLabel

	;(fusePanel:WaitForChild("FuseButton") :: TextButton).Activated:Connect(OnFuseActivated)

	petPicker = fuseFrame:WaitForChild("PetPicker") :: Frame
	petList = petPicker:WaitForChild("PetList") :: ScrollingFrame
	cardTemplate = petList:WaitForChild("UIGridLayout"):WaitForChild("PetCard") :: Frame
	emptyText = petPicker:WaitForChild("EmptyText") :: TextLabel
	;(petPicker:WaitForChild("BackButton") :: TextButton).Activated:Connect(ShowPanel)
end

function FuseController.Start()
	BuildUI(UIRef.Await({ "Main", "Frames" }))
	RenderSlots()

	fuseFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if fuseFrame.Visible then
			QueueRefresh()
		else
			ShowPanel()
		end
	end)

	local backpack = localPlayer:FindFirstChildOfClass("Backpack")
	if backpack then
		WatchContainer(backpack)
	end
	localPlayer.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			WatchContainer(child)
		end
	end)

	if localPlayer.Character then
		WatchContainer(localPlayer.Character)
	end
	localPlayer.CharacterAdded:Connect(WatchContainer)
end

return FuseController
