local wezterm = require("wezterm")
local act = wezterm.action

local config = wezterm.config_builder()
local windows = wezterm.target_triple:find("windows", 1, true) ~= nil

config.color_scheme = "rose-pine-moon"
if windows and os.getenv("LOCALAPPDATA") then
  config.font_dirs = { os.getenv("LOCALAPPDATA") .. "/Microsoft/Windows/Fonts" }
end
config.font = wezterm.font_with_fallback({
  { family = "Hack Nerd Font" },
  { family = "Sarasa Gothic SC" },
})
config.font_size = windows and 12.5 or 15.0
config.window_background_opacity = windows and 0.95 or 0.8
if windows then
  config.win32_system_backdrop = "Acrylic"
elseif wezterm.target_triple:find("darwin", 1, true) then
  config.macos_window_background_blur = 50
end
config.hide_tab_bar_if_only_one_tab = true
config.window_decorations = windows and "TITLE | RESIZE" or "RESIZE"
-- Point units keep this calibration stable across standard and Retina scaling.
config.window_padding = {
  left = "10pt",
  right = "10pt",
  top = "14.5pt",
  bottom = "15pt",
}

config.window_close_confirmation = "NeverPrompt"

-- Tab close buttons and shortcuts check running processes separately.
-- This also skips confirmation when closing an individual local pane.
wezterm.on("mux-is-process-stateful", function() return false end)

-- macOS-style line navigation in the shell (Ctrl+a / Ctrl+e).
config.keys = {
  -- Free Alt+Enter for apps like Cursor Custom Mode; fullscreen on F11 instead.
  { key = "Enter", mods = "ALT", action = act.DisableDefaultAssignment },
  { key = "F11", action = act.ToggleFullScreen },
}

if windows then
  -- Keep WezTerm's Ctrl+Shift+N binding. Windows can intercept Super+N.
  local function exists(path)
    if not path or path == "" then return false end
    local file = io.open(path, "rb")
    if not file then return false end
    file:close()
    return true
  end

  local function find_program(name)
    for dir in (os.getenv("PATH") or ""):gmatch("[^;]+") do
      local path = dir:gsub('"', "") .. "/" .. name
      if exists(path) then return path end
    end
  end

  local bash = os.getenv("DOTFILES_GIT_BASH")
  local git = (find_program("git.exe") or ""):gsub("\\", "/")
  local root = git:match("^(.*)/[^/]+/git.exe$")
  for _, dir in ipairs({
    root or "",
    (os.getenv("ProgramFiles") or "") .. "/Git",
    (os.getenv("LOCALAPPDATA") or "") .. "/Programs/Git",
    (os.getenv("ProgramFiles(x86)") or "") .. "/Git",
  }) do
    if exists(bash) then break end
    if dir ~= "" then bash = dir .. "/bin/bash.exe" end
  end
  config.launch_menu = {}
  if exists(bash) then
    config.default_prog = { bash, "--login", "-i" }
    if os.getenv("DOTFILES_ISOLATED") == "1" then
      local rc = os.getenv("HOME"):gsub("\\", "/") .. "/.bashrc"
      config.default_prog = { bash, "--noprofile", "--rcfile", rc, "-i" }
    end
    config.set_environment_variables = { CHERE_INVOKING = "1" }
    table.insert(config.launch_menu, { label = "Git Bash", args = config.default_prog })
  else
    wezterm.log_error("Git Bash missing. Set DOTFILES_GIT_BASH to Git/bin/bash.exe")
  end
  for _, item in ipairs({
    { "PowerShell 7", "pwsh.exe" },
    { "Windows PowerShell", "powershell.exe" },
    { "Command Prompt", "cmd.exe" },
  }) do
    local program = find_program(item[2])
    if program then table.insert(config.launch_menu, { label = item[1], args = { program } }) end
  end
  -- WezTerm discovers installed WSL distributions as domains automatically.
  local workdir = os.getenv("DOTFILES_WORKDIR")
  config.default_cwd = workdir and workdir ~= "" and pcall(wezterm.read_dir, workdir)
    and workdir or wezterm.home_dir
else
  for _, binding in ipairs({
    { key = "LeftArrow", mods = "SUPER", action = act.SendKey({ key = "a", mods = "CTRL" }) },
    { key = "RightArrow", mods = "SUPER", action = act.SendKey({ key = "e", mods = "CTRL" }) },
    { key = "Backspace", mods = "SUPER", action = act.SendKey({ key = "u", mods = "CTRL" }) },
    { key = "phys:Delete", mods = "SUPER", action = act.SendKey({ key = "u", mods = "CTRL" }) },
    {
      key = "k",
      mods = "SUPER",
      action = act.Multiple({
        act.ClearScrollback("ScrollbackAndViewport"),
        act.SendKey({ key = "L", mods = "CTRL" }),
      }),
    },
  }) do
    table.insert(config.keys, binding)
  end
end

-- These logical dimensions match the initial outer window size for the font and
-- window settings above. Supplying the position to spawn_window places the first
-- frame correctly and avoids a visible jump from macOS's default position.
local initial_window_width = 1100
local initial_window_height = 660
local initial_window_cols = 120
local initial_window_rows = 36
config.initial_cols = initial_window_cols
config.initial_rows = initial_window_rows

-- Center the initial window on the display active when WezTerm launches.
wezterm.on("gui-startup", function(cmd)
  local screen = wezterm.gui.screens().active
  local scale = screen.scale or 1
  local spawn = cmd or {}
  -- Only the initial interactive shell should enter Herdr.
  if windows and config.default_prog and not spawn.args and not os.getenv("DOTFILES_ISOLATED") then
    spawn.args = config.default_prog
    spawn.set_environment_variables = spawn.set_environment_variables or {}
    spawn.set_environment_variables.DOTFILES_START_HERDR = "1"
  end

  -- WezTerm sizes new windows in terminal cells; these values are calibrated
  -- with the configured font to produce the logical outer dimensions above.
  spawn.width = initial_window_cols
  spawn.height = initial_window_rows
  spawn.position = {
    x = math.floor((screen.width - initial_window_width * scale) / 2),
    y = math.floor((screen.height - initial_window_height * scale) / 2),
    origin = "ActiveScreen",
  }

  local _, _, window = wezterm.mux.spawn_window(spawn)
  if windows and window:gui_window() then
    local gui = window:gui_window()
    local size = gui:get_dimensions()
    gui:set_position(screen.x + math.max(0, math.floor((screen.width - size.pixel_width) / 2)),
      screen.y + math.max(0, math.floor((screen.height - size.pixel_height) / 2)))
  end
end)

return config
