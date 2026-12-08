-- layoutosx.lua: atajos, menú y servidor HTTP para cambiar perfiles de pantallas.
-- Uso en ~/.hammerspoon/init.lua:
--   require("layoutosx").start({
--     hotkeys = { toggle = {{"ctrl","alt","cmd"}, "L"}, stand = {{"ctrl","alt","cmd"}, "1"}, mesa = {{"ctrl","alt","cmd"}, "2"} },
--     http = { enabled = true, port = 8765 },
--   })

local M = {}

local HOME = os.getenv("HOME")
local CONFIG_DIR = HOME .. "/.config/layoutosx"
local PROFILES_DIR = CONFIG_DIR .. "/profiles"
local TOKEN_FILE = CONFIG_DIR .. "/token"
local MODULE_DIR = debug.getinfo(1, "S").source:match("^@(.*/)") or (HOME .. "/.hammerspoon/")
local UI_FILE = MODULE_DIR .. "layoutosx-ui.html"

M.cli = HOME .. "/.local/bin/layoutosx"
M.menubar = nil
M.server = nil
M.hotkeys = {}

local function readFile(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local s = f:read("*a")
  f:close()
  return s
end

local function trim(s) return (s or ""):gsub("^%s+", ""):gsub("%s+$", "") end

function M.profiles()
  local list = {}
  if hs.fs.attributes(PROFILES_DIR) then
    for file in hs.fs.dir(PROFILES_DIR) do
      local name = file:match("^([%w_-]+)%.profile$")
      if name then table.insert(list, name) end
    end
  end
  table.sort(list)
  return list
end

function M.current() return trim(readFile(CONFIG_DIR .. "/current")) end

local function run(args)
  hs.task.new(M.cli, function(code, out, err)
    if code == 0 then
      hs.alert.show("🖥  " .. trim(out))
    else
      hs.alert.show("layoutosx: " .. trim(err ~= "" and err or out), 4)
    end
    if M.menubar then M.menubar:setTitle(M.title()) end
  end, args):start()
end

function M.apply(name) run({ "apply", name }) end
function M.toggle() run({ "toggle" }) end

function M.save(name)
  run({ "save", name })
end

-- Lee un perfil y devuelve sus pantallas con posición y tamaño (en puntos).
function M.profileScreens(name)
  local screens = {}
  local f = io.open(PROFILES_DIR .. "/" .. name .. ".profile", "r")
  if not f then return screens end
  local names = {}
  for _, sc in ipairs(hs.screen.allScreens()) do names[sc:getUUID()] = sc:name() end
  for line in f:lines() do
    local id = line:match("id:(%S+)")
    if id then
      local w, h = line:match("res:(%d+)x(%d+)")
      local x, y = line:match("origin:%((%-?%d+),(%-?%d+)%)")
      local s = {
        id = id,
        name = names[id] or names[(id:match("^[^+]+"))] or "Pantalla",
        width = tonumber(w) or 0, height = tonumber(h) or 0,
        x = tonumber(x) or 0, y = tonumber(y) or 0,
        degree = tonumber(line:match("degree:(%d+)")) or 0,
        hz = tonumber(line:match("hz:(%d+)")),
        enabled = not line:match("enabled:false"),
      }
      if s.degree == 90 or s.degree == 270 then s.width, s.height = s.height, s.width end
      table.insert(screens, s)
    end
  end
  f:close()
  return screens
end

-- Ejecuta el CLI y espera el resultado (los argumentos ya vienen validados).
local function runSync(...)
  local cmd = "'" .. M.cli .. "'"
  for _, a in ipairs({ ... }) do cmd = cmd .. " " .. a end
  local out, ok = hs.execute(cmd .. " 2>&1")
  if M.menubar then M.menubar:setTitle(M.title()) end
  return ok == true, trim(out)
end

function M.panelURL(host)
  return string.format("http://%s:%d/?token=%s", host, M.server:getPort(), M.token)
end

local function lanAddress()
  local iface = hs.network.primaryInterfaces()
  local details = iface and hs.network.interfaceDetails(iface)
  return details and details.IPv4 and details.IPv4.Addresses and details.IPv4.Addresses[1] or "IP-DEL-MAC"
end

function M.title()
  local cur = M.current()
  return cur ~= "" and ("▭ " .. cur) or "▭"
end

local function buildMenu()
  local items = {}
  local cur = M.current()
  for _, name in ipairs(M.profiles()) do
    table.insert(items, { title = name, checked = (name == cur), fn = function() M.apply(name) end })
  end
  if #items == 0 then table.insert(items, { title = "Sin perfiles: usa “Guardar disposición actual…”", disabled = true }) end
  table.insert(items, { title = "-" })
  table.insert(items, { title = "Alternar", fn = M.toggle })
  table.insert(items, { title = "Guardar disposición actual…", fn = function()
    local button, name = hs.dialog.textPrompt("Guardar perfil", "Nombre (letras, números, - o _):", cur, "Guardar", "Cancelar")
    name = trim(name)
    if button == "Guardar" and name:match("^[%w_-]+$") then M.save(name) end
  end })
  if M.server then
    table.insert(items, { title = "-" })
    table.insert(items, { title = "Abrir panel de perfiles…", fn = function()
      hs.urlevent.openURL(M.panelURL("localhost"))
    end })
    table.insert(items, { title = "Copiar URL del panel para el teléfono", fn = function()
      hs.pasteboard.setContents(M.panelURL(lanAddress()))
      hs.alert.show("URL del panel copiada")
    end })
    table.insert(items, { title = "Copiar URL de alternar para el teléfono", fn = function()
      hs.pasteboard.setContents(string.format("http://%s:%d/toggle?token=%s", lanAddress(), M.server:getPort(), M.token))
      hs.alert.show("URL copiada")
    end })
  end
  return items
end

-- Servidor HTTP. Todas las rutas piden ?token=<token> o el header X-Token.
--   GET  /                       panel web
--   GET  /toggle, /apply/<p>     disparadores simples para el teléfono
--   GET  /list, /current
--   GET  /api/profiles           JSON con perfiles y pantallas
--   POST /api/apply/<p>, /api/save/<p>, /api/delete/<p>, /api/rename/<a>/<b>
local function exists(name)
  for _, p in ipairs(M.profiles()) do if p == name then return true end end
  return false
end

local function handleRequest(method, path, headers)
  local route, query = path:match("^([^?]*)%??(.*)$")
  local token = query:match("token=([^&]+)") or headers["X-Token"] or headers["x-token"]
  local plain = { ["Content-Type"] = "text/plain; charset=utf-8" }
  local json = { ["Content-Type"] = "application/json; charset=utf-8", ["Cache-Control"] = "no-store" }
  if token ~= M.token then return "token inválido\n", 401, plain end
  if method ~= "GET" and method ~= "POST" then return "método no permitido\n", 405, plain end

  if route == "/" or route == "/ui" then
    local html = readFile(UI_FILE)
    if not html then return "falta " .. UI_FILE .. "\n", 500, plain end
    return html, 200, { ["Content-Type"] = "text/html; charset=utf-8", ["Cache-Control"] = "no-store" }
  end

  if route == "/api/profiles" then
    local list = {}
    for _, name in ipairs(M.profiles()) do
      table.insert(list, { name = name, screens = M.profileScreens(name) })
    end
    return hs.json.encode({ current = M.current(), profiles = list }), 200, json
  end

  if route:match("^/api/") then
    if method ~= "POST" then return hs.json.encode({ ok = false, message = "usa POST" }), 405, json end
    local action, a, b = route:match("^/api/(%a+)/([%w_-]+)/?([%w_-]*)$")
    local known = { apply = true, save = true, delete = true, rename = true }
    if not known[action or ""] then
      return hs.json.encode({ ok = false, message = "ruta desconocida" }), 404, json
    end
    if action == "rename" and b == "" then
      return hs.json.encode({ ok = false, message = "falta el nombre nuevo" }), 400, json
    end
    local ok, out = runSync(action, a, b ~= "" and b or nil)
    return hs.json.encode({ ok = ok, message = out }), ok and 200 or 400, json
  end

  if route == "/toggle" then
    M.toggle(); return "ok\n", 202, plain
  end
  local name = route:match("^/apply/([%w_-]+)$")
  if name then
    if exists(name) then M.apply(name); return "ok\n", 202, plain end
    return "no existe el perfil\n", 404, plain
  end
  if route == "/list" then return table.concat(M.profiles(), "\n") .. "\n", 200, plain end
  if route == "/current" then return M.current() .. "\n", 200, plain end
  return "rutas: / /toggle /apply/<perfil> /list /current /api/...\n", 404, plain
end

function M.start(opts)
  opts = opts or {}
  if opts.cli then M.cli = opts.cli end

  for action, combo in pairs(opts.hotkeys or {}) do
    local fn = (action == "toggle") and M.toggle or function() M.apply(action) end
    table.insert(M.hotkeys, hs.hotkey.bind(combo[1], combo[2], fn))
  end

  local http = opts.http or {}
  if http.enabled then
    M.token = trim(readFile(TOKEN_FILE))
    if M.token == "" then
      hs.alert.show("layoutosx: falta " .. TOKEN_FILE .. " (corre install.sh); servidor HTTP apagado", 5)
    else
      M.server = hs.httpserver.new(false, true)
      M.server:setPort(http.port or 8765)
      M.server:setName("layoutosx")
      M.server:setCallback(handleRequest)
      M.server:start()
    end
  end

  if opts.menubar ~= false then
    M.menubar = hs.menubar.new()
    M.menubar:setTitle(M.title())
    M.menubar:setMenu(buildMenu)
  end
  return M
end

return M
