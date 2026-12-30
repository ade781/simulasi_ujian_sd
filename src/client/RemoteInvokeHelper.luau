--!strict

local DEFAULT_TIMEOUT_SEC = 10
local POLL_INTERVAL_SEC = 0.05

local RemoteInvokeHelper = {}

function RemoteInvokeHelper.invokeWithTimeout(
	rf: RemoteFunction,
	timeoutSec: number?,
	...: any
): (boolean, any)
	local args = table.pack(...)
	local timeout = timeoutSec or DEFAULT_TIMEOUT_SEC
	local deadline = os.clock() + timeout
	local completed = false
	local timedOut = false
	local callOk = false
	local callResult: any = nil

	task.spawn(function()
		local ok, res = pcall(function()
			return rf:InvokeServer(table.unpack(args, 1, args.n))
		end)
		if timedOut then
			return
		end
		callOk = ok
		callResult = res
		completed = true
	end)

	while not completed and os.clock() < deadline do
		task.wait(POLL_INTERVAL_SEC)
	end

	if not completed then
		timedOut = true
		return false, "timeout"
	end

	return callOk, callResult
end

return RemoteInvokeHelper
