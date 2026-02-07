export type ClientAccess = { (...any?) -> ...any? }

export type NetbridgeTag = string | Instance

export type RemotesContainer = Folder & {
	RemoteEvent: RemoteEvent,
	RemoteFunction: RemoteFunction,
}

return {
	SET_TAG = "__set",
	INSTANCE_ATTRIBUTE = "__netbridgeTag",
	INSTANCE_TAG = "__instance",
}
