local server = require(script.NetbridgeServer)
local client = require(script.NetbridgeClient)

export type Server = server.NetbridgeServer
export type Client = client.NetbridgeClient

return {
	server = server,
	client = client,
}
