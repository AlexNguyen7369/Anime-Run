--!nonstrict
-- Server start-up as data (lifecycle audit 2026-11-29 LC-06): Main.server lists its steps and Boot runs them in order, each
-- isolated, so one failed step never stops the saves (PlayerData) or the receipt handler (ShopService) from starting.
-- steps: { { Name = string, Required = boolean, Fn = function }, ... }. A failed step warns (a Required one loudly) and the
-- next step runs. Returns { Failed = { names in order }, RequiredFailed = { names } }.
local Boot = {}

function Boot.Run(steps)
	local report = { Failed = {}, RequiredFailed = {} }
	for _, step in steps do
		local ok, err = xpcall(step.Fn, debug.traceback)
		if not ok then
			table.insert(report.Failed, step.Name)
			if step.Required then
				table.insert(report.RequiredFailed, step.Name)
				warn(string.format("[Boot] REQUIRED step %s failed: %s", tostring(step.Name), tostring(err)))
			else
				warn(string.format("[Boot] step %s failed: %s", tostring(step.Name), tostring(err)))
			end
		end
	end
	return report
end

return Boot
