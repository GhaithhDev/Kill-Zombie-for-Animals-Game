local PartyConfig = {}

-- Most players one party can hold, leader included.
PartyConfig.MAX_SIZE = 4

-- An invite can be accepted for this many seconds.
PartyConfig.INVITE_TIMEOUT = 30
-- A leader can't invite the same player again until this many seconds after
-- their last invite to them.
PartyConfig.INVITE_COOLDOWN = 5

-- Main.Frames.PartyInvite's message. {name} becomes the leader's display name.
PartyConfig.INVITE_TEXT = "@{name} invited you to their party"
-- Main.Frames.Party's member count. {count} and {max} are filled in.
PartyConfig.COUNT_TEXT = "{count}/{max}"
-- The Invite button on a row for a player who already has your invite.
PartyConfig.INVITED_TEXT = "Invited"
PartyConfig.INVITE_BUTTON_TEXT = "Invite"

-- Sounds under SoundService.SFX.
PartyConfig.BUTTON_SOUND = "Click"
PartyConfig.INVITE_SOUND = "Info"

-- Toasts the server sends. {name} is the other player's display name.
PartyConfig.MESSAGES = {
	NotLeader = "Only the party leader can do that.",
	PartyFull = "Your party is full.",
	InviteSent = "Invite sent to {name}.",
	AlreadyInParty = "{name} is already in your party.",
	InviteCooldown = "Wait a moment before inviting {name} again.",
	InviteExpired = "That invite has expired.",
	TargetPartyFull = "That party is full.",
	Declined = "{name} declined your invite.",
	Joined = "{name} joined the party!",
	YouJoined = "You joined {name}'s party!",
	Left = "{name} left the party.",
	YouLeft = "You left the party.",
	Kicked = "{name} was removed from the party.",
	YouWereKicked = "You were removed from the party.",
	Disbanded = "The party was disbanded.",
	NewLeader = "{name} is the new party leader.",
}

return PartyConfig
