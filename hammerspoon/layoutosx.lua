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
    table.insert(items, { title = "Copiar URL para el teléfono (toggle)", fn = function()
      local iface = hs.network.primaryInterfaces()
      local details = iface and hs.network.interfaceDetails(iface)
      local addr = details and details.IPv4 and details.IPv4.Addresses and details.IPv4.Addresses[1] or "IP-DEL-MAC"
      hs.pasteboard.setContents(string.format("http://%s:%d/toggle?token=%s", addr, M.server:getPort(), M.token))
      hs.alert.show("URL copiada")
    end })
  end
  return items
end

-- Servidor HTTP: GET /toggle, /apply/<perfil>, /list, /current. Requiere ?token=<token> o header X-Token.
local function handleRequest(method, path, headers)
  local route, query = path:match("^([^?]*)%??(.*)$")
  local token = query:match("token=([^&]+)") or headers["X-Token"] or headers["x-token"]
  local plain = { ["Content-Type"] = "text/plain; charset=utf-8" }
  if token ~= M.token then return "token inválido\n", 401, plain end
  if method ~= "GET" and method ~= "POST" then return "método no permitido\n", 405, plain end

  if route == "/toggle" then
    M.toggle(); return "ok\n", 202, plain
  end
  local name = route:match("^/apply/([%w_-]+)$")
  if name then
    for _, p in ipairs(M.profiles()) do
      if p == name then M.apply(name); return "ok\n", 202, plain end
    end
    return "no existe el perfil\n", 404, plain
  end
  if route == "/list" then return table.concat(M.profiles(), "\n") .. "\n", 200, plain end
  if route == "/current" then return M.current() .. "\n", 200, plain end
  return "rutas: /toggle /apply/<perfil> /list /current\n", 404, plain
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
