# layoutosx

Cambia la disposición de tus pantallas en macOS con un atajo, desde la barra de menú o desde el teléfono.
Pensado para dos posiciones de la MacBook respecto al monitor externo:

- **stand**: MacBook en el stand, al lado del monitor.
- **mesa**: MacBook sobre la mesa, debajo del monitor (todo en vertical).

Puedes guardar todos los perfiles que quieras: los nombres son libres.

## Cómo funciona

```
 atajo de teclado ─┐
  menú     ────────┼─► Hammerspoon ─► layoutosx (CLI) ─► displayplacer ─► macOS
 iPhone / Android ─┘    (HTTP :8765)
```

- `bin/layoutosx`: CLI que guarda y aplica perfiles. Cada perfil es un archivo en
  `~/.config/layoutosx/profiles/<nombre>.profile` con una pantalla por línea (formato de displayplacer).
- `hammerspoon/layoutosx.lua`: atajos, menú y un pequeño servidor HTTP protegido con token.
- `hammerspoon/layoutosx-ui.html`: el panel web para ver y editar perfiles.
- [displayplacer](https://github.com/jakehilborn/displayplacer) hace el cambio real.

## Instalación

```bash
git clone git@github.com:cristianlabadie/layoutosx.git
cd layoutosx
./install.sh
```

El instalador instala displayplacer y Hammerspoon con Homebrew si faltan, copia el CLI a `~/.local/bin`,
el módulo a `~/.hammerspoon/` y genera un token en `~/.config/layoutosx/token`.

## Guardar tus perfiles (una sola vez)

1. En **Ajustes del Sistema > Pantallas > Organizar**, deja la MacBook al lado del monitor.
2. `layoutosx save stand`
3. Arrastra la MacBook debajo del monitor.
4. `layoutosx save mesa`

También puedes usar **Guardar disposición actual…** desde el ícono de LayoutOsx en la barra de menú.
Desde ahí el cambio siempre queda exactamente igual.

## Uso

| Acción | Cómo |
|---|---|
| Alternar entre perfiles | `⌃⌥⌘L` o `layoutosx toggle` |
| Perfil stand / mesa | `⌃⌥⌘1` / `⌃⌥⌘2` o `layoutosx apply mesa` |
| Ver, agregar, renombrar o borrar perfiles | ícono de LayoutOsx en la barra de menú > **Abrir panel de perfiles…** |
| Ver perfiles en la terminal | `layoutosx list` |

Los atajos se cambian en `~/.hammerspoon/init.lua`. El orden de `toggle` es alfabético,
o el que pongas en `~/.config/layoutosx/order` (un nombre por línea).

## Ícono de la barra de menú

El ícono es un dibujo en miniatura del perfil activo: ves de un vistazo si estás en "stand" (lado a lado)
o "mesa" (una pantalla debajo de la otra). Se adapta al modo claro y oscuro, y la pantalla principal va rellena.
Si además quieres ver el nombre del perfil al lado, en `~/.hammerspoon/init.lua` agrega:

```lua
menubar = { showName = true },
```

## Panel de perfiles

El ícono de LayoutOsx en la barra de menú > **Abrir panel de perfiles…** abre una página en tu navegador con un dibujo de cada perfil
(qué pantalla va dónde). Desde ahí puedes:

- **Guardar actual**: guarda cómo están las pantallas ahora con un nombre nuevo.
- **Aplicar**, **Actualizar** (reemplaza el perfil con la disposición actual), **Renombrar** y **Borrar**.
- **Ajustar posición**: centra la pantalla secundaria respecto a la principal (o la alinea a un borde)
  y la mueve con flechas de a 1, 10 o 50 puntos. El panel te dice cuántos puntos está corrida del centro
  y muestra una guía punteada. **Guardar y aplicar** escribe la posición exacta en el perfil.
  Desde la terminal: `layoutosx set-origin <perfil> <id> <x> <y>`.

El mismo panel funciona desde el teléfono: ícono de LayoutOsx en la barra de menú > **Copiar URL del panel para el teléfono**.

Los perfiles nuevos entran en el ciclo de `⌃⌥⌘L`. Si quieres un atajo propio para uno,
agrégalo en `hotkeys` dentro de `~/.hammerspoon/init.lua`.

## Desde el teléfono

El Mac y el teléfono deben estar en la misma red Wi‑Fi. La primera vez macOS te preguntará si
Hammerspoon puede aceptar conexiones entrantes: acepta.

Usa el ícono de LayoutOsx en la barra de menú > **Copiar URL de alternar para el teléfono** para obtener algo como:

```
http://192.168.1.20:8765/toggle?token=TU_TOKEN
http://192.168.1.20:8765/apply/mesa?token=TU_TOKEN
```

- **iPhone**: app Atajos > nuevo atajo > acción **Obtener contenido de URL** con esa URL.
  Puedes ponerlo en la pantalla de inicio, en el Centro de Control, en el botón de Acción o pedírselo a Siri.
- **Android**: app [HTTP Shortcuts](https://http-shortcuts.rmy.ch/) (gratuita y de código abierto),
  crea un atajo GET con la URL y agrégalo como widget. Un Android en desuso sirve como "control remoto" fijo en el escritorio.

Consejo: reserva una IP fija para el Mac en tu router, así la URL no cambia.
En iPhone también funciona el nombre Bonjour del Mac (`http://Nombre-del-Mac.local:8765/...`).

Rutas del servidor: `/` (panel), `/toggle`, `/apply/<perfil>`, `/list`, `/current`, y para el panel
`GET /api/profiles` y `POST /api/{apply,save,delete}/<perfil>`, `/api/rename/<a>/<b>` o `/api/origin/<perfil>/<id>/<x>/<y>`.
Todas piden `?token=` o el header `X-Token`.

## Problemas conocidos

- Si macOS cambia los IDs de las pantallas (pasa a veces al despertar), vuelve a guardar el perfil.
  Si se repite seguido, revisa la sección "IDs" del README de displayplacer.
- El servidor HTTP no usa HTTPS: úsalo solo en tu red de casa. Para apagarlo, pon `enabled = false` en `init.lua`.
