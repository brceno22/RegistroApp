# RegistroApp

Archiva notificaciones locales del Mac (WhatsApp, Instagram/TikTok vía iPhone, etc.) y las muestra en una app de barra de menú.

| Carpeta | Qué es |
|---|---|
| `notif-api` | API Python en `127.0.0.1:8787` que lee el Centro de notificaciones y guarda JSONL por app |
| `notif-mac` | App macOS **Registro** (SwiftUI) que habla con la API |

Nada se sube a internet: todo queda en tu Mac.

## Requisitos

- macOS 15 o superior
- Python 3.12+
- Xcode (para compilar la app)
- **Acceso completo al disco** para el Python de `notif-api/.venv` (y para Registro si la app arranca la API)

## Instalación

### 1. Clonar

```bash
git clone https://github.com/brceno22/RegistroApp.git
cd RegistroApp
```

### 2. API (`notif-api`)

```bash
cd notif-api
./install.sh
```

Eso crea el `.venv`, instala dependencias y registra el LaunchAgent `local.notifapi` (arranca al login).

Comprobá:

```bash
curl -s http://127.0.0.1:8787/health
```

Log: `~/Library/Logs/notif-api.log`

#### Acceso completo al disco

1. Ajustes del Sistema → Privacidad y seguridad → Acceso completo al disco  
2. Activá `notif-api/.venv/bin/python` (ruta absoluta que imprime `./install.sh`)  
3. Si usás Registro para levantar la API, activá también **Registro.app**  
4. Volvé a correr `./install.sh` si hace falta

### 3. App Registro (`notif-mac`)

1. Abrí `notif-mac/notif-mac.xcodeproj` en Xcode  
2. Elegí tu **Team** de firma  
3. Product → Run (debug) o Archive → instalar en `/Applications/Registro.app`

La UI está en español. En **Registro → Ajustes** podés activar WhatsApp, Instagram y TikTok.

## Uso rápido

```bash
# Apps vistas en el Centro de notificaciones
curl -s http://127.0.0.1:8787/apps

# Allowlist por defecto (WhatsApp Mac + Instagram/TikTok iPhone)
curl -s -X PUT http://127.0.0.1:8787/settings \
  -H 'Content-Type: application/json' \
  -d '{"bundleIds":["net.whatsapp.WhatsApp","com.burbn.instagram","com.zhiliaoapp.musically"],"patterns":["whatsapp"]}'

# Listar avisos
curl -s 'http://127.0.0.1:8787/notifications?limit=20'
```

Archivos locales:

```
notif-api/data/settings.json
notif-api/data/apps/<bundleId>.jsonl
```

## Instagram / TikTok (iPhone → Mac)

1. Abrí **iPhone Mirroring** al menos una vez y aceptá las notificaciones del iPhone  
2. Ajustes del Sistema → Notificaciones → **Permitir notificaciones del iPhone**  
3. En el iPhone: Ajustes → Notificaciones → Instagram / TikTok → **Mostrar en Mac**

WhatsApp del iPhone **no** se espeja si WhatsApp está instalado en el Mac (limitación de Apple).

## Documentación por componente

- [notif-api/README.md](notif-api/README.md) — endpoints, filtros, limitaciones  
- [notif-mac/README.md](notif-mac/README.md) — app de barra de menú

## Desinstalar la API

```bash
launchctl bootout "gui/$(id -u)/local.notifapi" 2>/dev/null || true
rm -f ~/Library/LaunchAgents/local.notifapi.plist
rm -f ~/Library/Application\ Support/Registro/api-root
```
