# DenuPe

<p align="center">
  <img src="assets/denupe_logo.png" alt="Logotipo de DenuPe" width="150" />
</p>
<p align="center">
  <strong>Aplicación móvil para el registro y seguimiento de denuncias ciudadanas en el Perú.</strong><br />
  Registra incidencias, adjunta evidencias, comparte su ubicación y consulta su atención.
</p>
<p align="center">
  <a href="https://github.com/Zarabia-22/denupe/releases"><img src="https://img.shields.io/badge/versi%C3%B3n-1.8.5%2B26-2457A7" alt="Versión 1.8.5+26" /></a>
  <img src="https://img.shields.io/badge/Flutter-Dart%20%5E3.13.4-02569B?logo=flutter&logoColor=white" alt="Flutter y Dart" />
  <img src="https://img.shields.io/badge/plataforma-Android-0F766E" alt="Android" />
</p>

DenuPe es el cliente Flutter de una plataforma de denuncias ciudadanas. Permite a la ciudadanía reportar problemas de su comunidad y consultar su seguimiento. Incluye un flujo diferenciado para personal trabajador, herramientas de apoyo con inteligencia artificial y capacidades para registrar denuncias sin conexión y sincronizarlas posteriormente.

> La versión mostrada corresponde a pubspec.yaml en main. Para verificar qué compilación está publicada, consulta GitHub Releases.

## Repositorios del sistema

| Componente | Repositorio | Responsabilidad |
|---|---|---|
| Aplicación Flutter | [denupe](https://github.com/Zarabia-22/denupe) | Interfaz móvil para ciudadanía y personal trabajador. |
| Backend principal | [denupe-backend](https://github.com/Zarabia-22/denupe-backend) | API, autenticación, permisos, datos, notificaciones y almacenamiento. |
| Backend de IA | [denupe-ia-backend](https://github.com/Zarabia-22/denupe-ia-backend) | Clasificación de denuncias y apoyo a la resolución territorial. |

## Funcionalidades

### Ciudadanía
- Registro, verificación de correo e inicio de sesión.
- Consulta y actualización del perfil.
- Creación de denuncias con título, descripción, categoría y ubicación.
- Adjuntar fotografías y videos como evidencia.
- Consulta de denuncias propias, detalle, historial de estados y notificaciones.
- Sugerencia de categoría mediante IA a partir del texto.
- Recomendación asistida de entidad receptora a partir de categoría y ubicación. La decisión final permanece en manos de la persona usuaria.
- Registro local de denuncias sin conexión y sincronización posterior al recuperar conectividad.

### Personal trabajador
- Acceso mediante una cuenta con rol autorizado.
- Panel de trabajo separado del espacio de ciudadanía.
- Consulta de denuncias visibles según los permisos del backend.
- Revisión de descripción, ubicación y evidencias.
- Actualización del estado de atención y registro de comentarios.
- Notificaciones relacionadas con nuevas denuncias.

Los permisos efectivos se validan en el backend; ocultar una opción en la interfaz no sustituye la autorización del servidor.

### Ubicación y asignación territorial
- Captura de coordenadas GPS con permiso del dispositivo.
- Uso del catálogo territorial para identificar distrito y opciones de atención.
- La recomendación de IA puede abstenerse cuando no existe evidencia suficiente.
- Una relación territorial o sectorial no constituye por sí sola una confirmación legal de competencia institucional.

## Arquitectura

La aplicación Flutter consume exclusivamente el backend principal. No se conecta directamente a PostgreSQL, Cloudflare R2 ni al microservicio de IA.

    Aplicación Flutter (Android)
              |
              | HTTPS / REST / JSON + JWT
              v
    Backend principal - FastAPI (Render)
       |        |              |
       |        |              +----> Backend IA - FastAPI (Render)
       |        |
       |        +-------------------> Cloudflare R2 (evidencias privadas)
       |
       +----------------------------> PostgreSQL (Render)

    Backend principal
       +----> Gmail API (verificación y recuperación)
       +----> Twilio (despacho SMS, si está configurado)

## Tecnologías

| Tecnología | Uso |
|---|---|
| Flutter / Dart | Aplicación móvil. |
| HTTP | Consumo de la API REST. |
| flutter_secure_storage | Almacenamiento seguro de credenciales de sesión. |
| flutter_dotenv | Configuración local de la aplicación. |
| connectivity_plus | Detección de conectividad para el flujo offline. |
| geolocator | Obtención de ubicación GPS. |
| image_picker | Selección de fotografías y videos. |
| cached_network_image | Presentación de imágenes remotas. |
| FastAPI / PostgreSQL | Servicios y persistencia del backend. |
| Cloudflare R2 | Almacenamiento privado de evidencias. |

## Requisitos

- Git.
- Flutter SDK compatible con Dart ^3.13.4.
- Android Studio y Android SDK, o un dispositivo Android.
- Acceso a internet para consumir los servicios desplegados.

Comprueba las herramientas:

    flutter doctor
    flutter --version
    dart --version
    git --version

## Configuración local

### 1. Clonar

    git clone https://github.com/Zarabia-22/denupe.git
    cd denupe

### 2. Crear el archivo de entorno

Si la plantilla .env.example está presente:

Windows PowerShell:

    Copy-Item .env.example .env

Linux / macOS:

    cp .env.example .env

Configura la URL base del backend principal:

    DENUPE_API_URL=https://denupe-backend.onrender.com

La clave debe coincidir con la que lee la configuración de la aplicación. Para desarrollo local, utiliza una dirección accesible desde el emulador o dispositivo. No incluyas claves privadas, credenciales de base de datos, secretos JWT, credenciales de Gmail ni claves de R2 en el proyecto Flutter.

### 3. Instalar y ejecutar

    flutter pub get
    flutter devices
    flutter run

Para un dispositivo específico:

    flutter run -d <device_id>

## Validación y compilación

    flutter analyze
    flutter test
    flutter build apk --release

El APK se genera en:

    build/app/outputs/flutter-apk/app-release.apk

Las versiones distribuidas deben descargarse desde [GitHub Releases](https://github.com/Zarabia-22/denupe/releases). Generar un APK local no crea automáticamente una publicación.

## Flujo general de uso

1. Crear una cuenta o iniciar sesión.
2. Completar los datos de perfil solicitados.
3. Crear una denuncia, seleccionar categoría y describir el problema.
4. Registrar la ubicación y adjuntar evidencia si corresponde.
5. Revisar las opciones de entidad y las sugerencias disponibles.
6. Confirmar el envío o guardar la denuncia localmente si no hay conexión.
7. Consultar detalle, historial y notificaciones desde la aplicación.

## Desarrollo y ramas

El flujo de trabajo utiliza dos ramas permanentes:

- main: versión estable.
- develop: integración de cambios antes de su publicación.

Crea ramas de trabajo desde develop, con nombres descriptivos como feat/nombre-funcionalidad, fix/nombre-correccion o docs/actualizar-documentacion. Integra los cambios mediante Pull Request y valida análisis estático y pruebas antes de fusionar.

## Seguridad y privacidad

- No subas archivos .env, tokens, claves ni credenciales.
- No incluyas datos personales de denunciantes en logs, capturas o issues.
- Las evidencias se transfieren mediante URLs temporales autorizadas por el backend.
- La aplicación no debe contener secretos de servicios externos.
- La IA no reemplaza la decisión de la persona usuaria ni la validación de competencia institucional.

## Reportes y contribuciones

- [Reportar un error](https://github.com/Zarabia-22/denupe/issues)
- [Pull Requests](https://github.com/Zarabia-22/denupe/pulls)
- [Versiones publicadas](https://github.com/Zarabia-22/denupe/releases)

Al reportar un problema, incluye versión de la aplicación, dispositivo, pasos para reproducirlo y resultado esperado/observado. Elimina datos personales y credenciales de cualquier evidencia adjunta.

## Licencia

Consulta el archivo LICENSE de la raíz. Si no existe, el repositorio no declara una licencia de código abierto y no debe asumirse que el código puede reutilizarse o redistribuirse libremente.

---
<p align="center"><strong>DenuPe</strong> · Aplicación Flutter de denuncias ciudadanas</p>
