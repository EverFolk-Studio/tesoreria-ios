# Política de Privacidad — Tesorería

**Última actualización:** 22 de diciembre de 2026  
**Responsable:** EverFolk Studio (`contact@everfolkstudio.es`)

## 1. Arquitectura 100 % Local
**Tesorería** es una aplicación iOS de finanzas personales que opera íntegramente en el dispositivo del usuario. No utiliza servidores propios, analíticas, cookies ni SDKs de rastreo de terceros (`NSPrivacyTracking: false`).

## 2. Datos Bancarios y Open Banking (PSD2)
- La conexión con entidades bancarias se realiza directamente desde el dispositivo hacia la API regulada de **Enable Banking** en modo **solo lectura (AISP)**.
- La aplicación **no** solicita, procesa ni almacena credenciales bancarias (usuario, contraseña o PIN de firma). La autenticación se efectúa en los portales oficiales de cada banco mediante `ASWebAuthenticationSession`.
- El `Application ID`, la clave privada `.pem` y los tokens temporales de acceso se almacenan exclusivamente cifrados en el **Keychain de iOS** del usuario.
- Los saldos, cuentas, movimientos, presupuestos, suscripciones y préstamos se guardan localmente en **SwiftData** dentro del dispositivo.

## 3. Inteligencia Artificial en Dispositivo
Cuando el usuario activa la categorización inteligente, el procesamiento se realiza de forma local en el dispositivo mediante **Apple Intelligence (`FoundationModels`)** o reglas heurísticas locales, sin enviar movimientos a servidores externos.

## 4. Control y Eliminación de Datos
El usuario puede revocar el acceso bancario en cualquier momento desde la app de su banco o desde **Ajustes** en Tesorería, así como exportar o eliminar todos los datos locales de la aplicación.

## 5. Contacto
Para cualquier consulta sobre privacidad: `contact@everfolkstudio.es`.
