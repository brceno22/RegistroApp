# Registro (notif-mac)

App de barra de menú + ventana para ver el archivo local de notificaciones. **No** lee el Centro de notificaciones: habla con `notif-api` en `http://127.0.0.1:8787`.

## Arranque

1. API (obligatoria, queda de LaunchAgent al login):

```bash
cd notif-api
./install.sh
```

Comprobá: `curl -s http://127.0.0.1:8787/health`

Ajustes del Sistema → Privacidad y seguridad → Acceso completo al disco → activá el Python de `notif-api/.venv` (y Registro si la app levantó la API).

2. En Xcode abrí `notif-mac.xcodeproj`, elegí Team, **Product → Run** o Archive → `/Applications/Registro.app`. Si la API está apagada, Registro intenta `launchctl kickstart` y, si falla, Python (usa la ruta guardada por `install.sh`).

La UI está en español. Ajustes (Registro → Ajustes) tiene los interruptores de WhatsApp, Instagram y TikTok; al cambiarlos se hace PUT a `/settings`.

Instagram y TikTok solo se archivan si el iPhone espeja esos avisos al Mac. WhatsApp se archiva desde la app de Mac.
