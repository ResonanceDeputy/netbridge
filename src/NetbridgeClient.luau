--!strict

local RunService = game:GetService("RunService")

local Packages = script.Parent.Parent
local Signal = require(Packages.Signal)
local NetbridgeUtils = require(script.Parent.NetbridgeUtils)

type NetbridgeTag = NetbridgeUtils.NetbridgeTag
type RemotesContainer = NetbridgeUtils.RemotesContainer

local NetbridgeClient = {}
NetbridgeClient.__index = NetbridgeClient

export type NetbridgeClient = typeof(setmetatable(
	{} :: {
		netbridgeTag: NetbridgeTag,
		remotes: RemotesContainer,
		instanceConn: RBXScriptConnection?,
		changedSignals: { [string]: Signal.Signal<any> },
	},
	NetbridgeClient
))

function NetbridgeClient.new(netbridgeTag: NetbridgeTag, module: {}): NetbridgeClient
	assert(RunService:IsClient(), "NetbridgeClient can only be created on the client")

	local self = {
		netbridgeTag = netbridgeTag,
		changedSignals = {},
	}

	setmetatable(self, NetbridgeClient)

	if not RunService:IsRunning() then
		return self :: any
	end

	if typeof(netbridgeTag) == "Instance" then
		local attributeTag = netbridgeTag:GetAttribute(NetbridgeUtils.INSTANCE_ATTRIBUTE) :: string?
		if not attributeTag then
			netbridgeTag:GetAttributeChangedSignal(NetbridgeUtils.INSTANCE_ATTRIBUTE):Wait()
			attributeTag = netbridgeTag:GetAttribute(NetbridgeUtils.INSTANCE_ATTRIBUTE) :: string?
		end

		assert(attributeTag, "NetbridgeClient instance does not have a netbridgeTag attribute")
		self.netbridgeTag = attributeTag
	end

	local remotes = script.Parent:WaitForChild("_remotes"):WaitForChild(self.netbridgeTag) :: RemotesContainer
	self.remotes = remotes

	remotes.Destroying:Once(function()
		self:destroy()
	end)

	remotes.RemoteEvent.OnClientEvent:Connect(function(method: string, key: string, ...: any?)
		if method == NetbridgeUtils.SET_TAG then
			module[key] = ...
			if self.changedSignals[key] then
				self.changedSignals[key]:Fire(module[key])
			end
			return
		end

		assert(module[method], "Method " .. method .. " does not exist on netbridgeTag " .. remotes.Name)
		module[method](module, key, ...)
	end)

	return self
end

function NetbridgeClient.getServerChangedSignal<T>(self: NetbridgeClient, key: string): Signal.Signal<T>
	if not self.changedSignals[key] then
		self.changedSignals[key] = Signal.new()
	end

	return self.changedSignals[key]
end

function NetbridgeClient.fire(self: NetbridgeClient, method: string, ...: any?): ()
	if RunService:IsRunning() then
		self.remotes.RemoteEvent:FireServer(method, ...)
	end
end

function NetbridgeClient.fetch(self: NetbridgeClient, method: string, ...: any): ...any
	if not RunService:IsRunning() then
		return nil
	end

	return self.remotes.RemoteFunction:InvokeServer(method, ...)
end

function NetbridgeClient.destroy(self: NetbridgeClient): ()
	if self.remotes then
		self.remotes:Destroy()
	end
	for _, signal in self.changedSignals do
		signal:Destroy()
	end
	if self.instanceConn then
		self.instanceConn:Disconnect()
	end
end

return NetbridgeClient
