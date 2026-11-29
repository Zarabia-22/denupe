# Funciones heredadas y envío de notificaciones SMS

## Estado actual

El envío SMS de DenuPe se gestiona desde el backend principal, no desde una función de InsForge:

- Repositorio backend: Zarabia-22/denupe-backend.
- Endpoint interno: POST /api/v1/internal/notifications/sms/dispatch.
- Programación: .github/workflows/dispatch-sms.yml, cada 30 minutos y ejecución manual.
- Proveedor: Twilio.
- Persistencia: PostgreSQL administrado en Render.

El workflow omite el envío cuando no está configurado el secreto DENUPE_SMS_DISPATCH_SECRET. La existencia del workflow no demuestra que el secreto esté configurado ni que se hayan enviado SMS correctamente.

## Función antigua de InsForge

send-notification-sms.ts es una implementación heredada. Utiliza npm:@insforge/sdk, INSFORGE_BASE_URL, API_KEY y RPCs de InsForge para reclamar y actualizar notificaciones SMS.

La búsqueda del código de DenuPe no encontró llamadas desde Flutter ni desde el backend principal a esta función. Sin embargo, no se ha podido consultar el panel de InsForge para verificar si la función sigue desplegada, si tiene una programación activa o si existe un invocador externo.

Por seguridad, el archivo se mantiene temporalmente en el repositorio y no debe usarse para nuevas notificaciones. Antes de eliminarlo:

1. Revisar en InsForge las funciones desplegadas y confirmar el estado de send-notification-sms.
2. Revisar cron jobs, triggers, webhooks y cualquier invocador externo que pueda ejecutarla.
3. Deshabilitar la programación/invocación antigua, si existe.
4. Verificar el dispatcher del backend principal con un envío SMS controlado y confirmar que no se producen duplicados.
5. Solo entonces eliminar functions/send-notification-sms.ts y volver a buscar referencias a InsForge.

No eliminar ni modificar recursos, secretos o bases de datos de InsForge sin comprobar que ya no tienen consumidores.
