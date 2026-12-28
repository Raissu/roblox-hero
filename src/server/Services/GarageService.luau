--!strict

local HttpService = game:GetService("HttpService")
local TextService = game:GetService("TextService")
local Types = require(game:GetService("ReplicatedStorage").Shared.Types.LobbyTypes)
local Stage = require(script.Parent.StageService)

local GarageService = {}
local alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
local random = Random.new()

local function invite(): string
	local code = ""
	for _ = 1, 6 do
		local i = random:NextInteger(1, #alphabet)
		code ..= alphabet:sub(i, i)
	end
	return code
end

function GarageService.count(room: Stage.Room): number
	local total = 0
	for _ in room.members do
		total += 1
	end
	return total
end

function GarageService.filter(player: Player, raw: string): string?
	local name = raw:match("^%s*(.-)%s*$") or ""
	if name == "" then
		return "Garagem de " .. player.DisplayName
	end
	local length = utf8.len(name)
	if not length or length > 32 or name:find("%c") then
		return nil
	end
	local ok, filtered = pcall(function()
		return TextService:FilterStringAsync(name, player.UserId):GetNonChatStringForBroadcastAsync()
	end)
	if ok and filtered ~= "" then
		return filtered
	end
	return nil
end

function GarageService.new()
	local rooms: { [string]: Stage.Room } = {}
	local invites: { [string]: Stage.Room } = {}

	local function create(host: Player, name: string, limit: number, private: boolean, practice: boolean): Stage.Room
		local id = HttpService:GenerateGUID(false)
		local room = Stage.new(if practice then "Soundcheck" else "Garage", id, name, limit)
		room.host = host
		if private and not practice then
			local code = invite()
			while invites[code] do
				code = invite()
			end
			invites[code] = room
			room.code = code
		end
		rooms[id] = room
		return room
	end

	local function remove(room: Stage.Room, player: Player)
		if room.scoring then
			room.scoring.Retire(player)
		end
		Stage.releaseEngineer(room, player)
		room.members[player] = nil
		room.levels[player] = nil
		room.votes[player] = nil
		if room.host == player then
			room.host = next(room.members)
		end
		if room.mode == "Event" then
			Stage.formationChanged(room)
		elseif not Stage.hasBand(room) then
			Stage.reset(room)
		end
		if not next(room.members) then
			if room.code then
				invites[room.code] = nil
			end
			rooms[room.id] = nil
		end
	end

	local function list(): { Types.Listing }
		local result: { Types.Listing } = {}
		for _, room in rooms do
			if room.mode == "Garage" and not room.code then
				table.insert(result, {
					id = room.id, name = room.name, limit = room.limit,
					count = GarageService.count(room), phase = room.phase,
				})
			end
		end
		table.sort(result, function(a: Types.Listing, b: Types.Listing) return a.id < b.id end)
		return result
	end

	return table.freeze({
		Rooms = rooms, Create = create, Remove = remove, List = list,
		Find = function(key: string): Stage.Room?
			local room = rooms[key]
			if room and room.mode == "Garage" and not room.code then
				return room
			end
			return invites[string.upper(key)]
		end,
		Destroy = function()
			for _, room in rooms do
				Stage.reset(room)
			end
			table.clear(rooms)
			table.clear(invites)
		end,
	})
end

return table.freeze(GarageService)
