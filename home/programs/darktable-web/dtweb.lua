--[[
  darktable-web: lighttable module to bring projects from the homelab server (apollo) and send edits back.
  All the work is done by the `dtw` command line client (path substituted by home-manager); this file only
  wires buttons to it. Loaded from ~/.config/darktable/luarc with:  pcall(require, "dtweb")

  darktable 5.6 Lua API (https://docs.darktable.org/lua/stable/):
    - dt.register_lib(plugin_name, name, expandable, resettable, containers, widget, view_enter, view_leave)
    - dt.control.execute(cmd) runs `sh -c cmd` WITHOUT blocking darktable (io.popen would hold the Lua lock and
      freeze every other script/event while a RAW downloads), so output goes to a temp file that we read afterwards
    - dt.database.import(dir) is non-blocking for a directory and returns the film
  Nothing runs at load time except building the widgets: no network, no dtw call; if dtw is missing or the
  server is down only the button that was pressed reports it.
]]
local ok_dt, dt = pcall(require, "darktable")
if not ok_dt then return end

local DTW = "@DTW@"

local function sh(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function msg(s)
  pcall(dt.print, "darktable-web: " .. tostring(s))
end

local function log(s)
  pcall(dt.print_log, "darktable-web: " .. tostring(s))
end

-- run `dtw <args>` without blocking darktable; -> ok, output
local busy = false
local function run(args)
  local f = io.open(DTW, "r")
  if not f then return false, "no se encuentra dtw (" .. DTW .. ")" end
  f:close()
  local tmp = os.tmpname()
  local rc = dt.control.execute(DTW .. " " .. args .. " >" .. sh(tmp) .. " 2>&1 </dev/null")
  local out = ""
  local h = io.open(tmp, "r")
  if h then
    out = h:read("*a") or ""
    h:close()
  end
  os.remove(tmp)
  return rc == 0, out
end

-- one dtw call at a time (double clicks), errors never escape into darktable
local function guarded(fn)
  return function(...)
    if busy then
      msg("espera, hay una operación en curso")
      return
    end
    busy = true
    local ok, err = pcall(fn, ...)
    busy = false
    if not ok then
      msg("error: " .. tostring(err))
      log(tostring(err))
    end
  end
end

local function last_line(s)
  local l
  for line in tostring(s):gmatch("[^\n]+") do l = line end
  return l or ""
end

-- `dtw list --tsv`: one project per line, "pid<TAB>name<TAB>locked-by-device"
local function parse_projects(s)
  local list = {}
  for line in s:gmatch("[^\n]+") do
    local pid, name, lock = line:match("^([0-9a-f]+)\t([^\t]*)\t?(.*)$")
    if pid and #pid == 12 then
      local locked = (lock and lock ~= "") and (" (en edición en " .. lock .. ")") or ""
      list[#list + 1] = { pid = pid, label = name .. "  [" .. pid .. "]" .. locked }
    end
  end
  return list
end

local projects = {}

local combo = dt.new_widget("combobox") {
  label = "proyecto",
  tooltip = "proyectos del servidor (pulsa «Actualizar lista»)",
  "(pulsa Actualizar lista)",
}

local refresh = guarded(function()
  msg("consultando el servidor…")
  local ok, out = run("list --tsv")
  if not ok then
    msg(last_line(out))
    return
  end
  projects = parse_projects(out)
  for i = #combo, 1, -1 do combo[i] = nil end
  if #projects == 0 then
    combo[1] = "(sin proyectos)"
  else
    for i, p in ipairs(projects) do combo[i] = p.label end
  end
  combo.selected = 1
  msg(#projects .. " proyecto(s)")
end)

local pull = guarded(function()
  local p = projects[combo.selected or 1]
  if not p then
    msg("pulsa «Actualizar lista» y elige un proyecto")
    return
  end
  msg("trayendo " .. p.label .. "…")
  local ok, out = run("pull " .. sh(p.pid) .. " --json")
  if not ok then
    msg(last_line(out))
    log("dtw pull: " .. out)
    return
  end
  local folder = last_line(out)
  if folder == "" or not folder:match("^/") then
    msg("respuesta inesperada de dtw: " .. folder)
    return
  end
  dt.database.import(folder)
  msg("importando " .. folder)
end)

-- project folder of the images acted on (hovered/selected), or of the first image of the collection
local function current_folder()
  local imgs = dt.gui.action_images
  if (not imgs) or #imgs == 0 then imgs = dt.gui.selection() end
  local img = imgs and imgs[1]
  if not img then
    local col = dt.collection
    img = col and col[1]
  end
  return img and img.path or nil
end

local export_local = false

local push = guarded(function()
  local folder = current_folder()
  if not folder then
    msg("selecciona una imagen del proyecto")
    return
  end
  -- darktable writes the sidecars itself (write_sidecar_files = after edit, set by `dtw configure`)
  msg("enviando…")
  local ok, out = run("push " .. sh(folder) .. (export_local and " --export" or ""))
  msg(last_line(out))
  if not ok then log("dtw push: " .. out) end
end)

local chk = dt.new_widget("check_button") {
  label = "usar mi export (render local)",
  tooltip = "renderiza aquí con darktable-cli y sube ese JPEG en vez de que el servidor vuelva a revelar",
  value = false,
  clicked_callback = function(w) export_local = w.value end,
}

local widget = dt.new_widget("box") {
  orientation = "vertical",
  combo,
  dt.new_widget("button") { label = "Actualizar lista", clicked_callback = refresh },
  dt.new_widget("button") { label = "Traer proyecto", clicked_callback = pull },
  chk,
  dt.new_widget("button") { label = "Enviar al servidor", clicked_callback = push },
}

local ok, err = pcall(dt.register_lib, "darktable_web", "darktable-web", true, false,
  { [dt.gui.views.lighttable] = { "DT_UI_CONTAINER_PANEL_RIGHT_CENTER", 100 } },
  widget, nil, nil)
if ok then
  log("loaded (Lua API " .. tostring(dt.configuration.api_version_string) .. ")")
else
  log("register_lib failed: " .. tostring(err))
end
