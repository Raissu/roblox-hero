--!strict

type Bucket = { tokens: number, updated: number, denied: number }
local RateLimiter = {}

function RateLimiter.new()
	local buckets: { [Player]: { [string]: Bucket } } = {}
	local function allow(player: Player, action: string, rate: number, capacity: number): boolean
		local now = os.clock()
		local actions = buckets[player]
		if not actions then
			actions = {}
			buckets[player] = actions
		end
		local bucket = actions[action]
		if not bucket then
			bucket = { tokens = capacity, updated = now, denied = 0 }
			actions[action] = bucket
		end
		bucket.tokens = math.min(capacity, bucket.tokens + (now - bucket.updated) * rate)
		bucket.updated = now
		if bucket.tokens < 1 then
			bucket.denied += 1
			if bucket.denied == 1 or bucket.denied % 100 == 0 then
				warn(string.format("[WackenHero] event=limited user=%d action=%s count=%d", player.UserId, action, bucket.denied))
			end
			return false
		end
		bucket.tokens -= 1
		return true
	end
	return table.freeze({
		Allow = allow,
		Remove = function(player: Player)
			buckets[player] = nil
		end,
		Destroy = function()
			table.clear(buckets)
		end,
	})
end

return table.freeze(RateLimiter)
