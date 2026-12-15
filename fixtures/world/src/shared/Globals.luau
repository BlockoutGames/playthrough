--!strict
-- The globals code in a world sees, for tests/cli/unit/world to call as that code would.
return {
	typeof = typeof,
	task = task,
	os = os,
	DateTime = DateTime,
	require = require,
	settings = settings,
	plugin = plugin,
	DockWidgetPluginGuiInfo = DockWidgetPluginGuiInfo,
}
