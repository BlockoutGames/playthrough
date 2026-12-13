--!strict
-- Talks to `playthrough serve` over HTTP on localhost: the spec files, the harness to put in the
-- open place, and each result to print in the terminal.

local HttpService = game:GetService("HttpService")

local Connection = {}

Connection.DEFAULT_ADDRESS = "localhost:34873"

export type Spec = { file: string, path: { string } }
export type Node = { className: string, name: string, source: string?, children: { Node } }
export type Harness = { folder: Node, server: Node, client: Node }
export type Connection = {
	info: () -> { version: string, project: string },
	specs: () -> { Spec },
	harness: () -> Harness,
	report: (result: any) -> (),
}

function Connection.new(address: string): Connection
	local base = if string.match(address, "^https?://") then address else `http://{address}`
	local function request(method: string, path: string, body: any?): any
		local response = HttpService:RequestAsync({
			Url = base .. path,
			Method = method,
			Headers = { ["Content-Type"] = "application/json" },
			Body = if body ~= nil then HttpService:JSONEncode(body) else nil,
		})
		local decoded = if response.Body ~= "" then HttpService:JSONDecode(response.Body) else nil
		if not response.Success then
			local reason = if type(decoded) == "table" and decoded.error then decoded.error else response.StatusMessage
			error(`playthrough serve: {reason}`, 0)
		end
		return decoded
	end
	return {
		info = function()
			return request("GET", "/api/info")
		end,
		specs = function()
			return request("GET", "/api/specs")
		end,
		harness = function()
			return request("GET", "/api/harness")
		end,
		report = function(result: any)
			request("POST", "/api/results", result)
		end,
	}
end

return Connection
