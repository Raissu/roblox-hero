--!strict

type Resource = RBXScriptConnection | Instance

export type Cleanup = {
	Add: (self: Cleanup, resource: Resource) -> (),
	Destroy: (self: Cleanup) -> (),
}

local Cleanup = {}

function Cleanup.new(): Cleanup
	local connections: { RBXScriptConnection } = {}
	local instances: { Instance } = {}
	local destroyed = false

	local function add(_self: Cleanup, resource: Resource)
		assert(not destroyed, "Cleanup: cannot add resources after Destroy")
		if typeof(resource) == "RBXScriptConnection" then
			table.insert(connections, resource)
		else
			table.insert(instances, resource)
		end
	end

	local function destroy(_self: Cleanup)
		if destroyed then
			return
		end
		destroyed = true

		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)

		for index = #instances, 1, -1 do
			instances[index]:Destroy()
		end
		table.clear(instances)
	end

	return { Add = add, Destroy = destroy }
end

return Cleanup
