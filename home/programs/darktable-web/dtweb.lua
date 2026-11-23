--[[
  darktable-web: lighttable module to bring projects from the homelab server (apollo) and send edits back.
  All the work is done by the `dtw` command line client (path substituted by home-manager); this file only
  wires two buttons to it. Loaded from ~/.config/darktable/luarc with:  require "dtweb"

  Tested against the darktable 5.6 Lua API (dt.register_lib / dt.new_widget / dt.database.import).
]]
local dt = require "darktable"
local DTW = "@DTW@"

local function sh(s)
  return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function run(cmd)
  local p = io.popen(cmd .. " 2>&1")
  if not p then return false, "no se pudo ejecutar dtw" end
  local out = p:read("*a") or ""
  local ok = p:close()
  return ok and true or false, out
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
  tooltip = "proyectos del servidor (pulsa «Actualizar»)",
  selected = 1,
  "(pulsa Actualizar)",
}

local function refresh()
  dt.print("darktable-web: consultando el servidor…")
  local ok, out = run(DTW .. " list --tsv")
  if not ok then
    dt.print("darktable-web: " .. last_line(out))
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
  dt.print("darktable-web: " .. #projects .. " proyecto(s)")
end

local function pull()
  local p = projects[combo.selected or 1]
  if not p then
    dt.print("darktable-web: pulsa Actualizar y elige un proyecto")
    return
  end
  dt.print("darktable-web: trayendo " .. p.label .. "…")
  local ok, out = run(DTW .. " pull " .. sh(p.pid) .. " --json")
  if not ok then
    dt.print("darktable-web: " .. last_line(out))
    dt.print_error("dtw pull: " .. out)
    return
  end
  local folder = last_line(out)
  local img = dt.database.import(folder)
  dt.print("darktable-web: importado " .. folder .. (img and "" or " (ya estaba en la biblioteca)"))
end

-- project folder of the current selection (or of the first image of the collection) -> `dtw push <folder>`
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

local function push()
  local folder = current_folder()
  if not folder then
    dt.print("darktable-web: selecciona una imagen del proyecto")
    return
  end
  -- make sure the sidecars on disk are current before we read them
  for _, img in ipairs(dt.gui.action_images or {}) do
    pcall(function() img:write_sidecar_files() end)
  end
  dt.print("darktable-web: enviando…")
  local ok, out = run(DTW .. " push " .. sh(folder) .. (export_local and " --export" or ""))
  dt.print("darktable-web: " .. last_line(out))
  if not ok then dt.print_error("dtw push: " .. out) end
end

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
  dt.new_widget("button") { label = "Traer proyecto…", clicked_callback = pull },
  chk,
  dt.new_widget("button") { label = "Enviar al servidor", clicked_callback = push },
}

dt.register_lib("darktable_web", "darktable-web", true, false,
  { [dt.gui.views.lighttable] = { "DT_UI_CONTAINER_PANEL_RIGHT_CENTER", 100 } },
  widget)

dt.print_log("darktable-web loaded (Lua API " .. tostring(dt.configuration.api_version_string) .. ")")
