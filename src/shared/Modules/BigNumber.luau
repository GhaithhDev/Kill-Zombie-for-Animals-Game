--[[
	BigNumber - mantissa/exponent big-number type for idle-game-scale currency math,
	the same representation break_infinity.js/break_eternity.js popularized for this
	genre. A BigNumber is just two plain doubles (mantissa normalized to [1, 10), plus
	an exponent), giving ~15-17 significant digits of precision across a huge range at
	the cost of two plain numbers - trivially ProfileStore-safe, unlike an
	arbitrary-precision integer library.
]]

local BigNumber = {}

export type BigNumber = { mantissa: number, exponent: number }

-- Above this exponent gap, adding the smaller BigNumber can't move the larger one's
-- mantissa at all (double precision is ~15-17 significant digits) - skip the work.
local INSIGNIFICANT_EXPONENT_GAP = 17

local SUFFIXES = { "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }

-- OrderedDataStore only accepts integers, so a BigNumber is packed into one
-- order-preserving integer: the exponent picks the decade band, the mantissa
-- fills it. Kept under 2^53 so the key stays an exactly-representable double.
local ORDERED_MANTISSA_SCALE = 1e12 -- mantissa [1, 10) -> [1e12, 1e13)
local ORDERED_EXPONENT_STRIDE = 1e13
local MAX_ORDERED_EXPONENT = 600 -- 600 * 1e13 = 6e15 < 2^53

function BigNumber.FromParts(mantissa: number, exponent: number): BigNumber
	if mantissa == 0 then
		return { mantissa = 0, exponent = 0 }
	end

	local shift = math.floor(math.log10(math.abs(mantissa)))
	mantissa = mantissa / (10 ^ shift)
	exponent += shift

	-- Correct float-error edge cases (e.g. mantissa landing on 9.9999999... or
	-- 0.9999999... after the shift above).
	if math.abs(mantissa) >= 10 then
		mantissa /= 10
		exponent += 1
	elseif math.abs(mantissa) < 1 then
		mantissa *= 10
		exponent -= 1
	end

	return { mantissa = mantissa, exponent = exponent }
end

function BigNumber.New(n: number): BigNumber
	return BigNumber.FromParts(n, 0)
end

function BigNumber.Zero(): BigNumber
	return { mantissa = 0, exponent = 0 }
end

-- Accepts either a BigNumber or a legacy plain Lua number (migration guard - a
-- profile saved before Cash became a BigNumber still has a plain number on disk;
-- profile:Reconcile() only fills missing keys, it won't retype an existing one).
function BigNumber.FromAny(value: number | BigNumber): BigNumber
	if type(value) == "number" then
		return BigNumber.New(value)
	end
	return value
end

function BigNumber.Add(a: BigNumber, b: BigNumber): BigNumber
	if a.mantissa == 0 then
		return b
	end
	if b.mantissa == 0 then
		return a
	end

	local bigger, smaller = a, b
	if smaller.exponent > bigger.exponent then
		bigger, smaller = smaller, bigger
	end

	if bigger.exponent - smaller.exponent > INSIGNIFICANT_EXPONENT_GAP then
		return bigger
	end

	local alignedMantissa = smaller.mantissa / (10 ^ (bigger.exponent - smaller.exponent))
	return BigNumber.FromParts(bigger.mantissa + alignedMantissa, bigger.exponent)
end

function BigNumber.Subtract(a: BigNumber, b: BigNumber): BigNumber
	if b.mantissa == 0 then
		return a
	end
	return BigNumber.Add(a, { mantissa = -b.mantissa, exponent = b.exponent })
end

-- Assumes both inputs are non-negative (true for every BigNumber this codebase
-- produces - Cash and upgrade costs never go negative).
function BigNumber.IsGreaterOrEqual(a: BigNumber, b: BigNumber): boolean
	if a.mantissa == 0 then
		return b.mantissa <= 0
	end
	if b.mantissa == 0 then
		return true
	end
	if a.exponent ~= b.exponent then
		return a.exponent > b.exponent
	end
	return a.mantissa >= b.mantissa
end

-- Truncates (never rounds up) to at most 2 decimal places and trims trailing
-- zeros - e.g. 1.455 -> "1.45", 1.4 -> "1.4", 2.0 -> "2". Goes through a
-- %.6f string first rather than math.floor(value * 100) / 100: 1.4 itself
-- isn't exactly representable as a double (it's ~1.39999999999999991...), so
-- multiplying by 100 and flooring can undershoot to "1.39" - formatting to 6
-- decimals first lets the C library's correct rounding recover the intended
-- value before we truncate the string.
local function FormatTruncated(value: number): string
	local integerPart, decimalPart = string.format("%.6f", value):match("^(-?%d+)%.(%d+)$")
	decimalPart = decimalPart:sub(1, 2):gsub("0+$", "")
	if decimalPart == "" then
		return integerPart
	end
	return `{integerPart}.{decimalPart}`
end

-- Compact display string: plain integer under 1000, then K/M/B/T/... suffixes
-- (up to 2 decimal places, trailing zeros trimmed), falling back to
-- scientific notation once the suffix table runs out.
function BigNumber.Format(n: BigNumber): string
	if n.exponent < 3 then
		return tostring(math.floor(n.mantissa * (10 ^ n.exponent)))
	end

	local suffixIndex = math.floor(n.exponent / 3)
	if suffixIndex <= #SUFFIXES then
		local scaledMantissa = n.mantissa * (10 ^ (n.exponent % 3))
		return FormatTruncated(scaledMantissa) .. SUFFIXES[suffixIndex]
	end

	return `{FormatTruncated(n.mantissa)}e{n.exponent}`
end

-- Packs a BigNumber into a single monotonic integer suitable for
-- OrderedDataStore:SetAsync. Anything below 1 (including zero) sits at the
-- floor - the leaderboard has no use for sub-currency-unit ranking.
function BigNumber.ToOrderedKey(n: BigNumber): number
	if n.mantissa <= 0 or n.exponent < 0 then
		return 0
	end

	local exponent = math.min(n.exponent, MAX_ORDERED_EXPONENT)
	return exponent * ORDERED_EXPONENT_STRIDE + math.floor(n.mantissa * ORDERED_MANTISSA_SCALE)
end

-- Inverse of ToOrderedKey, accurate to the ~12 significant digits the key
-- carries - enough to render a leaderboard row without storing a second,
-- display-only copy of the value.
function BigNumber.FromOrderedKey(key: number): BigNumber
	if key <= 0 then
		return BigNumber.Zero()
	end

	local exponent = math.floor(key / ORDERED_EXPONENT_STRIDE)
	local mantissa = (key % ORDERED_EXPONENT_STRIDE) / ORDERED_MANTISSA_SCALE
	return BigNumber.FromParts(mantissa, exponent)
end

return BigNumber
