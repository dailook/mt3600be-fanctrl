module("luci.controller.fanctrl", package.seeall)
function index()
	if not nixio.fs.access("/etc/config/fanctrl") then return end
	entry({"admin", "system", "fanctrl"},
		template("fanctrl/main"), _("Fan Control"), 60).dependent = false
end
