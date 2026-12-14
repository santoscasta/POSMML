# POS MML en iPhone

Proyecto de iPhone para iOS 16.4 o posterior. Incluye la interfaz React del TPV
en la app, con cámara, impresión AirPrint y exportación de CSV en Swift.
Se necesita conexión para iniciar sesión, consultar la tienda y operar.

## Preparar el proyecto

Con Node 20.19 o posterior y Xcode completo, desde la raíz del repositorio ejecuta

```sh
npm install
npm run build:ios
open apps/ios/POSMML.xcodeproj
```

Elige el esquema **POSMML** y un simulador iPhone. Usa **Run** para abrir la app
o **Test** para probar el arranque en WebKit y las restricciones del cliente HTTP.
Vuelve a ejecutar `npm run build:ios` después de cambiar el frontend. El paquete
se genera en `apps/ios/Web`, ignorado por Git. El proceso deja intacto `dist`.

| Configuración | App | Servidor |
| --- | --- | --- |
| Debug | POS MML Dev · `com.myminileo.pos.dev` | `https://posmml-dev-development.up.railway.app` |
| Release | POS MML · `com.myminileo.pos` | `https://posmml-production.up.railway.app` |

En el simulador utiliza la cuenta del TPV de desarrollo. Para instalar en un
iPhone, selecciona el equipo de Apple en **Signing & Capabilities** y comprueba
que el identificador está disponible. Antes de distribuir, revisa la identidad,
la ficha de privacidad y los permisos del equipo. Las pruebas automáticas
generan un paquete para el simulador. La compilación de dispositivo se verifica
sin firmar. No se publica en TestFlight ni se despliega la web.

## Uso y comprobaciones

- **POS** abre el catálogo. En **Escanear código**, concede permiso a la cámara
  y enfoca la etiqueta. Se añade una variante activa con coincidencia exacta de
  código o SKU. Si el dispositivo no admite el escáner, usa el buscador o un
  lector de teclado. Verifica una etiqueta real, la cancelación y el permiso denegado.
- **Carrito** permite cobrar con la caja abierta. Si se corta la conexión,
  utiliza **Reanudar cobro pendiente** con la misma cuenta y en el mismo entorno.
  Conserva la instalación hasta resolver los cobros pendientes.
- **Imprimir ticket** abre la hoja de AirPrint. Comprueba con la impresora de
  tienda el logo, el ancho de papel y el corte. Las impresoras sin AirPrint
  necesitan una solución compatible. Las exportaciones CSV usan la hoja Compartir.
- **Más** agrupa el resto de secciones según el perfil. Al terminar el turno,
  cierra la sesión. La app mantiene el token en memoria, oculta la pantalla en
  segundo plano y conserva los registros locales de operaciones pendientes.

## Límites entre cliente y servidor

El contenido empaquetado se sirve desde `posmml://app`. Solo su marco principal
puede usar los servicios nativos. Las llamadas van a rutas relativas `/api/`
mediante URLSession sin caché persistente ni redirecciones. Las credenciales de
Shopify permanecen en el servidor. No se requiere modificar CORS ni copiar
archivos de entorno. La configuración de red se encuentra en `POSMML/POSAPI.swift`.

`npm test` incluye pruebas del transporte, la gestión de sesión, la búsqueda por
código y las respuestas de impresión y CSV. El flujo de GitHub Actions
`iPhone` usa Xcode en macOS, sin secretos de tienda ni certificados.
