-- Extra autostart processes.
-- o.launch_on_start("my-service")

-- Load hyprpm plugins (hyprexpo workspace overview) at login.
o.exec_on_start("hyprpm reload -n")

-- Elune logo: /usr/local/bin ahead of Omarchy's bin dir (envs.lua puts that first), so the omarchy-show-logo shadow
-- there wins in Omarchy's floating windows (see ~/.config/omarchy/hooks/post-update.d/elune-logo.hook).
local path = { "/usr/local/bin" }
for entry in (os.getenv("PATH") or "/usr/bin"):gmatch("[^:]+") do
  if entry ~= "/usr/local/bin" then table.insert(path, entry) end
end
hl.env("PATH", table.concat(path, ":"))
