--!nonstrict
-- Which remotes a UiSpec click (or key) is judged on (L35). Opening a registered panel makes Client/PanelSwitch send
-- Remotes.PanelOpened(<name>) (docs/ANALYTICS_SPEC.md "PanelOpened remote", design doc 7 "Analytics"; display only).
-- That call is part of the open, not a remote the click fired: Split puts exactly one PanelOpened(<name>) aside for
-- each panel the click opened (names from UiSpec.PanelSwitch.Names) and keeps every other call for Expect.Remote,
-- including a report for a panel that did not open, a second report and one with extra arguments.
-- Pure: tools/lune/click_remotes_test runs it offline.
local ClickRemotes = {}

ClickRemotes.REMOTE = "PanelOpened" -- AnalyticsEvents.PANEL_REMOTE

-- fired: { { name, args } } in order; opened: { [panelName] = true }. Returns kept, aside (opened is not changed).
function ClickRemotes.Split(fired, opened)
	local left = table.clone(opened)
	local kept, aside = {}, {}
	for _, f in fired do
		local panel = f.args and f.args[1]
		if f.name == ClickRemotes.REMOTE and #f.args == 1 and type(panel) == "string" and left[panel] then
			left[panel] = nil
			table.insert(aside, f)
		else
			table.insert(kept, f)
		end
	end
	return kept, aside
end

return ClickRemotes
