# notif-api

API local en el Mac que copia avisos del Centro de notificaciones a **un JSONL por app**, solo de las apps que habilites.

Escucha `127.0.0.1:8787`. No sube nada a internet.

## Requisitos

- macOS 15 o superior
- Python 3.12+
- **Acceso completo al disco** para el Python de `.venv` (y Registro si la app levantó la API)

1. Ajustes del Sistema → Privacidad y seguridad → Acceso completo al disco
2. Activa `notif-api/.venv/bin/python` (y **Registro** si hace falta)
3. Rearrancá el agent: `./install.sh`

## Arranque

Desde la raíz del repo clonado:

```bash
cd notif-api
./install.sh
```

Eso crea el `.venv`, instala dependencias y carga el LaunchAgent `local.notifapi` (arranca al login). Log: `~/Library/Logs/notif-api.log`.

A mano, sin agent:

```bash
cd notif-api
source .venv/bin/activate
python3 -m app
```

Por defecto archiva:

- **WhatsApp** del Mac (y WhatsApp Web). El del iPhone **no se espeja** si WhatsApp está instalado en el Mac; es una limitación de Apple.
- **Instagram y TikTok del iPhone**, vía iPhone Mirroring / “Permitir notificaciones del iPhone”. No se guardan Instagram/TikTok web.

## Elegir apps

```bash
# ver qué hay en el Centro de notificaciones y cuáles están activas
curl -s http://127.0.0.1:8787/apps

# WhatsApp (Mac) + Instagram/TikTok (iPhone)
curl -s -X PUT http://127.0.0.1:8787/settings \
  -H 'Content-Type: application/json' \
  -d '{"bundleIds":["net.whatsapp.WhatsApp","com.burbn.instagram","com.zhiliaoapp.musically"],"patterns":["whatsapp"]}'
```

`patterns` hace match por substring en el bundle id. Si `patterns` y `bundleIds` quedan vacíos, no se guarda nada.

La app de Mac puede usar `GET/PUT /settings` para los checkboxes.

## Archivos

```
data/settings.json
data/apps/net.whatsapp.WhatsApp.jsonl
data/apps/_web_center__web.web.whatsapp.com.jsonl
```

## Endpoints

| Método | Ruta | Qué hace |
|---|---|---|
| GET | `/health` | Estado de db2 y allowlist |
| GET | `/settings` | Apps y patrones permitidos |
| PUT | `/settings` | Cambia la allowlist (filtra al guardar) |
| GET | `/notifications?app=&limit=&since=` | Lista JSON; `app` = bundleId |
| GET | `/export.jsonl?app=` | JSONL de una app o de todas |
| GET | `/apps` | Bundle IDs del sistema + `enabled` |

```bash
curl -s http://127.0.0.1:8787/notifications?app=net.whatsapp.whatsapp
```

## Instagram y TikTok del iPhone

Hace falta que el Mac reciba esos avisos en el Centro de notificaciones:

1. Abre **iPhone Mirroring** al menos una vez y aceptá las notificaciones del iPhone
2. Ajustes del Sistema → Notificaciones → **Permitir notificaciones del iPhone**
3. En el iPhone: Ajustes → Notificaciones → Instagram / TikTok → **Mostrar en Mac**
4. Esas apps **no** tienen que estar instaladas en el Mac (Instagram y TikTok no lo están; WhatsApp sí)

Cuando llegue un DM o un aviso al iPhone (app en segundo plano, no silenciada), debería aparecer en el Mac y copiarse a:

```
data/apps/com.burbn.instagram.jsonl
data/apps/com.zhiliaoapp.musically.jsonl
```

## Limitaciones

- Chats silenciados o la app en primer plano a menudo no generan aviso
- No hay historial anterior al Centro de notificaciones
- Si una app está instalada en el Mac, Apple no espeja la del iPhone (pasa con WhatsApp)
