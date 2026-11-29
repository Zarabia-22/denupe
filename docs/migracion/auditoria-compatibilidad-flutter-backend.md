# Auditoría de compatibilidad: Flutter → Backend DenuPe en Render

> **Actualización de estado — 2026-11-29:** esta auditoría contiene una fotografía histórica de la migración. Las secciones posteriores que describen consultas directas a InsForge o dependencias pendientes corresponden al estado anterior y no deben interpretarse como arquitectura vigente.
>
> **Estado actual verificado en el repositorio:**
> - La app Flutter utiliza el cliente REST propio y pubspec.yaml no declara el SDK de InsForge.
> - El código fuente de Flutter no contiene inicialización de InsForge. La búsqueda encontró una regla preventiva en AGENTS.md, documentación heredada y una función TypeScript antigua.
> - La única dependencia ejecutable de InsForge encontrada en este repositorio es functions/send-notification-sms.ts, que importa npm:@insforge/sdk y usa INSFORGE_BASE_URL/API_KEY para invocar RPCs de SMS.
> - El flujo SMS nuevo está documentado en Zarabia-22/denupe-backend: endpoint interno POST /api/v1/internal/notifications/sms/dispatch, programado por GitHub Actions cada 30 minutos. El workflow omite el envío si falta DENUPE_SMS_DISPATCH_SECRET.
> - No se obtuvo acceso al panel de InsForge. Por tanto, sigue sin verificar si la función antigua está desplegada o programada externamente. El archivo no se elimina hasta confirmar y desactivar cualquier invocador antiguo.
> - No se encontraron coincidencias de InsForge en las búsquedas realizadas sobre denupe-backend ni denupe-ia-backend. Estas búsquedas dependen de la indexación de GitHub y no inspeccionan configuraciones externas.
>
> **Alcance:** revisión estática de los repositorios GitHub accesibles. No se consultaron secretos, configuración de InsForge, despliegues externos, bases de datos ni logs de producción.

**Rama de trabajo:** chore/remove-insforge-residuals  
**Base:** develop

## Objetivo y reglas

La aplicación Flutter debe consumir el backend principal https://denupe-backend.onrender.com para autenticación, perfiles, catálogos, denuncias, historial, evidencias y notificaciones. Cloudflare R2 se consume exclusivamente mediante URLs prefirmadas emitidas por el backend.

- Todas las operaciones de autenticación y datos de Flutter pasan por lib/services/denupe_api.dart.
- No introducir SDK, URL, claves ni credenciales de InsForge en el cliente.
- No publicar secretos ni incluir tokens/URLs prefirmadas en logs.
- No cambiar la interfaz ni la lógica de negocio fuera del alcance de cada etapa.
- No retirar recursos externos de InsForge hasta comprobar que no tienen consumidores.

## Hallazgos vigentes de la revisión de referencias InsForge

| Ubicación | Hallazgo | Acción |
|---|---|---|
| AGENTS.md | Regla preventiva: no introducir SDK, URL, claves ni credenciales InsForge en Flutter. | Conservar; sigue siendo una regla de seguridad válida. |
| functions/README.md | Documentación del flujo SMS nuevo y de la función heredada. | Actualizada en esta rama con estado y pasos de retiro. |
| functions/send-notification-sms.ts | Función heredada que importa npm:@insforge/sdk, lee INSFORGE_BASE_URL y API_KEY, y ejecuta RPCs de InsForge. | Retiro pendiente de comprobar/deshabilitar primero cualquier despliegue, cron, trigger o invocador externo. |
| Este documento | Contenía instrucciones y estados históricos de la migración. | Esta nota separa explícitamente el estado vigente del registro histórico. |

### Búsquedas realizadas

Se buscaron en Zarabia-22/denupe los términos InsForge, insforge, insforge.com, INSFORGE_, INSFORGE_BASE_URL, @insforge/sdk y createAdminClient.

Resultados:
- No se encontraron referencias a dominios insforge.com en el código indexado.
- No se encontraron otras variables INSFORGE_* fuera de la función SMS heredada.
- No se encontraron otras importaciones del SDK ni llamadas a createAdminClient.
- La única otra referencia relevante es la instrucción de seguridad en AGENTS.md.
- Búsquedas equivalentes de InsForge en denupe-backend y denupe-ia-backend no devolvieron coincidencias.

Las búsquedas de código de GitHub dependen de su índice y de la rama predeterminada; no prueban la ausencia de referencias en secretos, variables de entorno, servicios externos, ramas no indexadas o despliegues.

## Flujo SMS vigente en el repositorio backend

El repositorio Zarabia-22/denupe-backend contiene .github/workflows/dispatch-sms.yml con:
- ejecución programada cada 30 minutos;
- ejecución manual mediante workflow_dispatch;
- llamada al endpoint interno del backend principal;
- omisión del paso de despacho cuando no existe DENUPE_SMS_DISPATCH_SECRET.

La presencia del workflow confirma que existe una programación declarada en el repositorio. No confirma que el secreto esté configurado, que el endpoint esté operativo ni que se hayan completado entregas SMS. Estas condiciones requieren revisar los runs de Actions y el estado del servicio backend.

## Registro histórico de la migración

La información de las secciones siguientes se conserva como registro del análisis original y de las decisiones de compatibilidad. Las referencias a consultas directas a InsForge describen el diseño anterior, no el flujo actual de Flutter.

## Hallazgos del cliente durante la migración

| Área | Implementación durante la migración | Sustitución prevista/realizada |
|---|---|---|
| Arranque | main.dart cargaba configuración y restauraba sesión. | Cliente HTTP propio y restauración del JWT desde almacenamiento seguro. |
| Configuración | Existían valores y claves de InsForge en la configuración anterior. | DENUPE_API_URL apunta al backend propio. |
| Sesión | Autenticación anterior acoplada a InsForge. | JWT Bearer, refresh token rotativo y secure storage mediante DenupeApi. |
| Registro/verificación | Registro y OTP mediante InsForge. | Endpoints propios de registro y verificación por OTP. |
| Recuperación | Flujo de recuperación mediante InsForge. | Endpoints propios de solicitud, validación y cambio de contraseña. |
| Perfil | Lectura y actualización directa de perfiles. | GET/PATCH /api/v1/auth/me. |
| Categorías/autoridades | Consultas directas a tablas. | Catálogos REST del backend. |
| Denuncias | CRUD mediante consultas directas. | Endpoints REST /api/v1/denuncias. |
| Historial | Consulta directa a historial_estados. | Endpoint REST de historial. |
| Evidencias | Objetos en almacenamiento anterior y filas de adjuntos. | URLs prefirmadas de Cloudflare R2 y confirmación mediante backend. |
| Notificaciones | Lectura y actualización directa. | Endpoints REST propios. |
| Tiempo real | Socket conectado a InsForge. | Polling autenticado cada 20 segundos. |
| IA | Servicios Flutter consumían servicios separados. | Proxies autenticados del backend principal hacia el backend IA. |

## Orden de migración acordado (registro histórico)

| Etapa | Trabajo | Condición histórica para avanzar |
|---|---|---|
| 0 | Congelar contratos y cerrar brechas del backend. | Contratos de auth, perfil, denuncia, adjuntos, notificaciones y staff aprobados. |
| 1 | Crear cliente HTTP, manejo uniforme de errores, JWT y almacenamiento seguro. | Login, restauración de sesión, expiración y logout probados. |
| 2 | Migrar registro, verificación y recuperación. | Backend dispone de OTP/correo y pruebas de seguridad. |
| 3 | Migrar perfil y catálogos. | Modelos y formularios conservan los datos actuales. |
| 4 | Migrar denuncias, historial y panel de funcionarios. | Crear/listar/detallar/editar/actualizar estado y permisos probados. |
| 5 | Migrar evidencias a R2. | PUT firmado, confirmación HEAD, descarga y manejo de expiración probados en dispositivo. |
| 6 | Migrar notificaciones y decidir reemplazo realtime. | Lectura, marcado y actualización probados; sin dependencia de socket InsForge. |
| 7 | Migrar IA a través del proxy del backend principal. | Todos los endpoints necesarios expuestos y validados. |
| 8 | Retirar dependencias InsForge del cliente. | Búsqueda estática sin referencias funcionales y regresión integral aprobada. |

## Archivos Flutter prioritarios (referencia histórica)

- lib/main.dart, lib/config.dart, lib/app.dart
- lib/services/app_scope.dart, lib/services/denupe_api.dart, lib/services/complaint_realtime.dart
- lib/models.dart
- Pantallas de autenticación, denuncias, perfil, notificaciones y panel municipal.

## Validación y límites

Esta actualización es una auditoría estática del código accesible. No se inició sesión con una cuenta real, no se realizaron escrituras contra datos productivos y no se consultó el panel de InsForge.

Para cerrar la retirada de la función SMS antigua aún se requiere:
1. Confirmar en InsForge si send-notification-sms está desplegada.
2. Revisar y desactivar cron jobs, triggers, webhooks y otros invocadores antiguos.
3. Confirmar en GitHub Actions los runs del workflow nuevo y verificar la configuración del secreto sin revelar su valor.
4. Validar un envío controlado con el backend principal y descartar duplicados.
5. Eliminar la función heredada y sus referencias solo después de completar los pasos anteriores.

## Resultado histórico de CI

La auditoría anterior registró un Flutter CI aprobado en el run 45943132594. Ese resultado es histórico y no sustituye la ejecución de CI de esta rama.
