--[[
	EncounterSnapshot

	Packs enemy positions into a buffer for the EnemySnapshot unreliable
	remote, and unpacks them on the client. One packet:

	  f64 server time   u32 encounter id   u16 count
	  per enemy:  u32 id   f32 x   f32 z   u8 yaw

	Only X and Z travel; each client finds the ground under them itself.
	Unreliable remotes carry well under a kilobyte, so Encode splits large
	groups into several packets.
]]

local EncounterSnapshot = {}

local HEADER_SIZE = 8 + 4 + 2
local ENTRY_SIZE = 4 + 4 + 4 + 1
local MAX_PER_PACKET = 50
local TAU = math.pi * 2

export type Entry = { Id: number, X: number, Z: number, Yaw: number }

local function encodeYaw(yaw: number): number
	return math.floor((yaw % TAU) / TAU * 256 + 0.5) % 256
end

-- `entries` hold Id, X, Z and Yaw (radians, as for CFrame.Angles(0, yaw, 0)).
function EncounterSnapshot.Encode(serverTime: number, encounterId: number, entries: { Entry }): { buffer }
	local packets = {}
	for first = 1, math.max(1, #entries), MAX_PER_PACKET do
		local last = math.min(#entries, first + MAX_PER_PACKET - 1)
		local count = math.max(0, last - first + 1)
		local packet = buffer.create(HEADER_SIZE + count * ENTRY_SIZE)
		buffer.writef64(packet, 0, serverTime)
		buffer.writeu32(packet, 8, encounterId)
		buffer.writeu16(packet, 12, count)

		local offset = HEADER_SIZE
		for i = first, last do
			local entry = entries[i]
			buffer.writeu32(packet, offset, entry.Id)
			buffer.writef32(packet, offset + 4, entry.X)
			buffer.writef32(packet, offset + 8, entry.Z)
			buffer.writeu8(packet, offset + 12, encodeYaw(entry.Yaw))
			offset += ENTRY_SIZE
		end
		table.insert(packets, packet)
	end
	return packets
end

-- Returns nil for anything that isn't a well-formed packet.
function EncounterSnapshot.Decode(packet: any): (number?, number?, { Entry }?)
	if typeof(packet) ~= "buffer" or buffer.len(packet) < HEADER_SIZE then
		return nil, nil, nil
	end
	local count = buffer.readu16(packet, 12)
	if buffer.len(packet) ~= HEADER_SIZE + count * ENTRY_SIZE then
		return nil, nil, nil
	end

	local entries = table.create(count)
	local offset = HEADER_SIZE
	for i = 1, count do
		entries[i] = {
			Id = buffer.readu32(packet, offset),
			X = buffer.readf32(packet, offset + 4),
			Z = buffer.readf32(packet, offset + 8),
			Yaw = buffer.readu8(packet, offset + 12) / 256 * TAU,
		}
		offset += ENTRY_SIZE
	end
	return buffer.readf64(packet, 0), buffer.readu32(packet, 8), entries
end

-- The yaw that makes CFrame.Angles(0, yaw, 0) look along `direction`.
function EncounterSnapshot.YawOf(direction: Vector3): number
	return math.atan2(-direction.X, -direction.Z)
end

return EncounterSnapshot
