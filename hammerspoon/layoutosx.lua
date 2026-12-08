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
    M.refreshMenubar()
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
  M.refreshMenubar()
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

-- Ícono de la barra de menú: un dibujo en miniatura de la disposición del perfil activo.
-- Es una imagen "template", así que macOS la pinta blanca o negra según el modo claro/oscuro.
local ICON_W, ICON_H, ICON_PAD = 24, 18, 2

local function defaultScreens()
  -- Sin perfil activo: monitor grande con la MacBook debajo.
  return { { x = 0, y = 0, width = 16, height = 9 }, { x = 4.5, y = 9.6, width = 7, height = 4.5 } }
end

function M.icon(name)
  local screens = (name and name ~= "") and M.profileScreens(name) or {}
  local visible = {}
  for _, s in ipairs(screens) do
    if s.enabled ~= false and s.width > 0 and s.height > 0 then table.insert(visible, s) end
  end
  if #visible == 0 then visible = defaultScreens() end

  local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
  for _, s in ipairs(visible) do
    minX = math.min(minX, s.x); minY = math.min(minY, s.y)
    maxX = math.max(maxX, s.x + s.width); maxY = math.max(maxY, s.y + s.height)
  end
  local scale = math.min((ICON_W - ICON_PAD * 2) / (maxX - minX), (ICON_H - ICON_PAD * 2) / (maxY - minY))
  local offX = (ICON_W - (maxX - minX) * scale) / 2
  local offY = (ICON_H - (maxY - minY) * scale) / 2
  local gap = 0.6 -- separa un poco las pantallas que se tocan

  local canvas = hs.canvas.new({ x = 0, y = 0, w = ICON_W, h = ICON_H })
  for i, s in ipairs(visible) do
    canvas[i] = {
      type = "rectangle",
      action = (s.x == 0 and s.y == 0) and "strokeAndFill" or "stroke",
      strokeColor = { white = 0, alpha = 1 },
      fillColor = { white = 0, alpha = 0.35 },
      strokeWidth = 1.3,
      roundedRectRadii = { xRadius = 1.5, yRadius = 1.5 },
      frame = {
        x = offX + (s.x - minX) * scale + gap, y = offY + (s.y - minY) * scale + gap,
        w = math.max(s.width * scale - gap * 2, 2), h = math.max(s.height * scale - gap * 2, 2),
      },
    }
  end
  local img = canvas:imageFromCanvas()
  canvas:delete()
  return img
end

function M.refreshMenubar()
  if not M.menubar then return end
  local cur = M.current()
  M.menubar:setIcon(M.icon(cur), true)
  M.menubar:setTitle((M.showName and cur ~= "") and cur or nil)
  M.menubar:setTooltip(cur ~= "" and ("LayoutOsx: " .. cur) or "LayoutOsx")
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
--   POST /api/origin/<p>/<id>/<x>/<y>  ajuste fino de una pantalla
--   POST /api/toggle             alterna y responde con el perfil nuevo
local function exists(name)
  for _, p in ipairs(M.profiles()) do if p == name then return true end end
  return false
end

-- Mismo aviso en pantalla que con el atajo de teclado. Si el pedido viene de la app del iPhone
-- (su User-Agent es CFNetwork), lo dice.
local function notify(ok, message, headers)
  local ua = headers["User-Agent"] or headers["user-agent"] or ""
  local from = ua:find("CFNetwork") and "  ·  desde el iPhone" or ""
  if ok then
    hs.alert.show("🖥  " .. message .. from)
  else
    hs.alert.show("layoutosx: " .. message, 4)
  end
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

  -- POST /api/origin/<perfil>/<id>/<x>/<y>: mueve una pantalla dentro del perfil y lo aplica.
  local oname, oid, ox, oy = route:match("^/api/origin/([%w_-]+)/([%w+-]+)/(%-?%d+)/(%-?%d+)$")
  if oname then
    if method ~= "POST" then return hs.json.encode({ ok = false, message = "usa POST" }), 405, json end
    local ok, out = runSync("set-origin", oname, oid, ox, oy)
    if ok then
      local applied, out2 = runSync("apply", oname)
      ok, out = applied, applied and ("Ajuste guardado y aplicado en '" .. oname .. "'.") or out2
    end
    return hs.json.encode({ ok = ok, message = out }), ok and 200 or 400, json
  end

  -- POST /api/toggle: como /toggle, pero espera el resultado (lo usa el widget del iPhone).
  if route == "/api/toggle" then
    if method ~= "POST" then return hs.json.encode({ ok = false, message = "usa POST" }), 405, json end
    local ok, out = runSync("toggle")
    notify(ok, out, headers)
    return hs.json.encode({ ok = ok, message = out, current = M.current() }), ok and 200 or 400, json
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
    if action == "apply" then notify(ok, out, headers) end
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

-- Registra cada petición en la Consola de Hammerspoon (sin el token), para diagnosticar el teléfono.
local function loggedRequest(method, path, headers)
  local started = hs.timer.secondsSinceEpoch()
  local body, status, hdrs = handleRequest(method, path, headers)
  local route = path:match("^([^?]*)") or path
  local detail = ""
  if status >= 400 then detail = " " .. tostring(body):gsub("%s+$", ""):sub(1, 120) end
  print(string.format("[layoutosx] %s %s -> %d (%.0f ms)%s", method, route, status,
    (hs.timer.secondsSinceEpoch() - started) * 1000, detail))
  return body, status, hdrs
end

-- Recarga Hammerspoon solo cuando install.sh actualiza el módulo o el panel.
local function watchOwnFiles()
  M.fileWatcher = hs.pathwatcher.new(MODULE_DIR, function(files)
    for _, f in ipairs(files) do
      if f:match("layoutosx%.lua$") or f:match("init%.lua$") then
        hs.timer.doAfter(0.5, hs.reload)
        return
      end
    end
  end):start()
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
      M.server:setCallback(loggedRequest)
      M.server:start()
    end
  end

  if opts.menubar ~= false then
    -- opts.menubar puede ser { showName = true } para mostrar también el nombre del perfil.
    M.showName = type(opts.menubar) == "table" and opts.menubar.showName == true
    M.menubar = hs.menubar.new()
    M.menubar:setMenu(buildMenu)
    M.refreshMenubar()
    -- Si cambias las pantallas a mano o conectas otra, el ícono se vuelve a dibujar.
    M.screenWatcher = hs.screen.watcher.new(function() hs.timer.doAfter(1, M.refreshMenubar) end):start()
  end
  if opts.autoReload ~= false then watchOwnFiles() end
  return M
end

return M
