--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local NetbridgeUtils = require(script.Parent.NetbridgeUtils)

local RemoteContainter: Folder
if RunService:IsRunning() and RunService:IsServer() then
	RemoteContainter = Instance.new("Folder")
	RemoteContainter.Name = "_remotes"
	RemoteContainter.Parent = script.Parent
end

type NetbridgeTag = NetbridgeUtils.NetbridgeTag
type ClientAccess = NetbridgeUtils.ClientAccess
type RemotesContainer = NetbridgeUtils.RemotesContainer

local NetbridgeServer = {}
NetbridgeServer.__index = NetbridgeServer

type PlayerGroup = Player | { Player }

export type NetbridgeServer = typeof(setmetatable(
	{} :: {
		netbridgeTag: NetbridgeTag,
		event: RemoteEvent,
		func: RemoteFunction,
		remotes: RemotesContainer,
		instance: Instance?,
		instanceConn: RBXScriptConnection?,
		recipients: { Player }?,
		_accessLookup: { [string]: { module: any, method: (...any?) -> ...any? } },
	},
	NetbridgeServer
))

function NetbridgeServer.new(netbridgeTag: NetbridgeTag, module: {}?, clientAccess: ClientAccess?): NetbridgeServer
	assert(RunService:IsServer(), "NetbridgeServer can only be created on the server")

	local self = setmetatable({
		netbridgeTag = netbridgeTag,
		_accessLookup = {},
	}, NetbridgeServer)

	local remotes = Instance.new("Folder")
	local event = Instance.new("RemoteEvent")
	local func = Instance.new("RemoteFunction")
	event.Parent = remotes
	func.Parent = remotes

	self.remotes = remotes :: RemotesContainer
	self.event = event
	self.func = func

	if typeof(netbridgeTag) == "Instance" then
		local instance = netbridgeTag :: Instance
		assert(
			instance:GetAttribute(NetbridgeUtils.INSTANCE_ATTRIBUTE) == nil,
			"NetbridgeServer instance already has a netbridgeTag attribute"
		)

		local newTag = HttpService:GenerateGUID(false):sub(1, 13)
		self.instance = instance
		self.netbridgeTag = newTag
		instance:SetAttribute(NetbridgeUtils.INSTANCE_ATTRIBUTE, newTag)

		self.instanceConn = instance.Destroying:Once(function()
			self:destroy()
		end)
	end

	remotes.Name = self.netbridgeTag :: string
	assert(RemoteContainter:FindFirstChild(remotes.Name) == nil, "NetbridgeServer with the same name already exists")
	remotes.Parent = RemoteContainter

	if clientAccess then
		assert(module, "Module must be provided if clientAccess is specified")
		self:addClientAccess(module, clientAccess)
	end

	local function callback(player: Player, method: string, ...: any?): ...any?
		local access = self._accessLookup[method]
		if not access then
			warn(method .. " does not exist or is restricted for ", netbridgeTag)
			return
		end

		return access.method(access.module, player, ...)
	end

	event.OnServerEvent:Connect(callback)
	func.OnServerInvoke = callback

	return self
end

function NetbridgeServer.addClientAccess(self: NetbridgeServer, module: any, methods: { any }): ()
	local function addAccess(accessModule: any)
		for _, method in methods do
			for funcName, func in accessModule do
				if func ~= method then
					continue
				end

				assert(self._accessLookup[funcName] == nil, "Client access method already exists: " .. funcName)
				assert(type(func) == "function", "Client access method must be a function: " .. funcName)

				self._accessLookup[funcName] = {
					module = module,
					method = method,
				}
			end
		end
	end

	addAccess(module)

	local metatable = getmetatable(module)
	local metatableModule = if metatable then metatable.__index else metatable
	if metatableModule then
		addAccess(metatableModule)
	end
end

function NetbridgeServer.addRecipient(self: NetbridgeServer, player: Player): ()
	if not self.recipients then
		self.recipients = {}
	end

	assert(self.recipients, "Recipients list is nil")
	table.insert(self.recipients, player)
end

function NetbridgeServer.removeRecipient(self: NetbridgeServer, player: Player): ()
	if not self.recipients then
		return
	end

	local index = table.find(self.recipients, player)
	if index then
		table.remove(self.recipients, index)
	end
end

function NetbridgeServer.clearRecipients(self: NetbridgeServer): ()
	self.recipients = nil
end

function NetbridgeServer.fire(self: NetbridgeServer, players: PlayerGroup, method: string, ...: any?): ()
	if typeof(players) == "Instance" then
		self.event:FireClient(players, method, ...)
		return
	end

	for _, player in players :: { Player } do
		self.event:FireClient(player, method, ...)
	end
end

function NetbridgeServer.fireAll(self: NetbridgeServer, method: string, ...: any?): ()
	self.event:FireAllClients(method, ...)
end

function NetbridgeServer.fireAllExcept(self: NetbridgeServer, players: PlayerGroup, method: string, ...: any?): ()
	if typeof(players) == "Instance" then
		players = { players }
	end

	for _, player in Players:GetPlayers() do
		if not table.find(players :: { Player }, player) then
			self.event:FireClient(player, method, ...)
		end
	end
end

function NetbridgeServer.fireRecipients(self: NetbridgeServer, method: string, ...: any?): ()
	if not self.recipients then
		warn("No recipients set for service ", self.netbridgeTag)
		return
	end

	self:fire(self.recipients, method, ...)
end

function NetbridgeServer.set(self: NetbridgeServer, players: PlayerGroup, index: string, value: any?)
	self:fire(players, NetbridgeUtils.SET_TAG, index, value)
end

function NetbridgeServer.setAll(self: NetbridgeServer, index: string, value: any?)
	self:fireAll(NetbridgeUtils.SET_TAG, index, value)
end

function NetbridgeServer.setAllExcept(self: NetbridgeServer, players: PlayerGroup, index: string, value: any?)
	self:fireAllExcept(players, NetbridgeUtils.SET_TAG, index, value)
end

function NetbridgeServer.setRecipients(self: NetbridgeServer, index: string, value: any?): ()
	self:fireRecipients(NetbridgeUtils.SET_TAG, index, value)
end

function NetbridgeServer.destroy(self: NetbridgeServer): ()
	self.remotes:Destroy()
	self:clearRecipients()
	if self.instanceConn then
		self.instanceConn:Disconnect()
	end
	if self.instance then
		self.instance:SetAttribute(NetbridgeUtils.INSTANCE_ATTRIBUTE, nil)
		self.instance = nil
	end
end

return NetbridgeServer
