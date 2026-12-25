module("luci.controller.fanctrl_rpc", package.seeall)
local http  = require "luci.http"
local util  = require "luci.util"
local sys   = require "luci.sys"
local json  = require "luci.jsonc"
local RPC = "/usr/libexec/rpcd/fanctrl"
function index()
	entry({"admin", "system", "fanctrl", "rpc"}, call("action_rpc"), nil).leaf = true
end
local function run_rpc(method, params)
	local tmp = "/tmp/fanctrl-rpc-in"
	local f = io.open(tmp, "w")
	if not f then return "" end
	f:write(json.stringify(params or {}))
	f:close()
	local cmd = string.format('%s call %s < %s 2>/dev/null', RPC, util.shellquote(method), tmp)
	local out = sys.exec(cmd) or ""
	os.remove(tmp)
	return util.trim(out)
end
function action_rpc()
	http.prepare_content("application/json")
	if http.getenv("REQUEST_METHOD") ~= "POST" then
		http.write('{"jsonrpc":"2.0","id":null,"error":{"code":-32600,"message":"POST required"}}')
		return
	end
	local req = json.parse(http.content() or "")
	if type(req) ~= "table" then
		http.write('{"jsonrpc":"2.0","id":null,"error":{"code":-32700,"message":"parse error"}}')
		return
	end
	local p = req.params or {}
	local raw = run_rpc(p[3] or "", p[4] or {})
	if raw == "" then raw = '{"error":"empty response"}' end
	http.write('{"jsonrpc":"2.0","id":' .. tostring(req.id or 1) .. ',"result":' .. raw .. '}')
end
