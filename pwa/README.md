# Chef Compra en el navegador

[Entrar en Chef Compra](https://reclamatucomunidad.com/chef/)

## Instalar y conservar los datos

En el iPhone abre la dirección en Safari. Pulsa Compartir, Añadir a pantalla de inicio y Añadir. Abre el nuevo icono con conexión antes de importar o vincular nada. Safari y la aplicación instalada pueden tener almacenamientos distintos. El Mac no tiene que estar encendido. Cuando se publique una versión nueva, abre la aplicación con conexión y pulsa Actualizar cuando aparezca el aviso.

Si ya usabas iOS, no desinstales la aplicación antigua antes de migrar.

1. Con la versión nativa que incluye Migrar a la web, abre Mi compra → Familia y desplazamientos → Preparar copia de todas las semanas → Guardar copia en Archivos.
2. En la aplicación web instalada, abre Ajustes → Importar copia de Chef Compra. Importar sustituye los datos de este navegador y desvincula los códigos. Si ya hay datos, exporta una copia antes. Comprueba los precios y las semanas que quieras conservar.
3. En Ajustes → Lista familiar vincula el código de iOS para editar la semana abierta en ambos sitios. También funciona con el código familiar de la versión antigua. Abre cada semana en el dispositivo de origen con conexión antes de intentar recuperarla. Solo se puede recuperar lo que haya llegado al servidor.
4. Si necesitas mantener dos dispositivos sincronizados, crea un código distinto en Mis dispositivos y úsalo únicamente en tus dispositivos de confianza. La aplicación antigua no tiene esta opción. Si solo vas a utilizar la PWA, la importación ya incluye esos datos.

Lista familiar sincroniza la semana abierta, el menú con sus ingredientes y las marcas de compra y despensa. Mis dispositivos sincroniza recetas propias, códigos de barras, precios manuales y por foto, caducidades, código postal, Lidl Plus y coste de desplazamiento. Los precios descargados y su historial se guardan por dispositivo. Las fotografías se procesan en el navegador. Los dos tipos de sincronización son opcionales, cifrados y se comprueban cada cinco segundos con la aplicación activa. Si se edita a la vez, revisa el aviso antes de elegir una versión.

Los códigos permiten leer y editar datos. Desconectar un dispositivo no revoca los códigos. La copia JSON contiene datos sin cifrar. Guárdala en un lugar privado. El almacenamiento del navegador puede borrarse al eliminar la aplicación, borrar los datos del sitio o por falta de espacio. Las copias incluyen el historial y todas las semanas locales. No contienen códigos de acceso.

## Cómo usarla

- Compra permite añadir productos, vincular códigos de barras, marcar artículos comprados o en casa y cambiar de tienda. Los importes son estimaciones. Revisa el formato y la variedad en la ficha. Las cinco cadenas no siempre ofrecen precios comparables. Los precios de Carrefour pueden ser de otra zona.
- Menú permite crear recetas por ración y generar o editar 14 comidas y cenas. El generador considera presupuesto, preferencias y exclusiones de texto. Revisa los alérgenos por separado.
- En Precios, Cámara o Elegir foto permite importar el ticket. Revisa cada línea antes de guardar. La cámara requiere permiso. También hay entrada manual. La ficha muestra el historial y permite añadir una caducidad al calendario mediante un archivo ICS.
- Sin conexión puedes consultar y editar datos locales después de la primera carga. Los precios remotos y la sincronización requieren conexión. Los avisos de bajadas y caducidad se muestran al abrir la PWA. Para recibir un aviso con la aplicación cerrada importa el evento en tu calendario y comprueba su alarma. No hay un servicio de notificaciones push.

## Desarrollo y publicación

Desde pwa con Node 24, ejecuta `npm ci`, `npm run build` y `npm test`. La compilación utiliza el icono, las recetas y los precios iniciales de la carpeta ios. Incluye los motores locales de Tesseract.js con español y ZXing. No se necesitan credenciales para compilar. El servidor expone las API publicadas desde hosting/public. El archivo sw.js solo almacena los recursos de la aplicación.

Para publicar con acceso SSH autorizado, define CHEF_HOST y CHEF_WEBROOT (ruta relativa al inicio de la cuenta) y ejecuta `./deploy.sh`. El script conserva las API y los recursos de versiones previas. Mantén fuera de Git las claves y los ficheros privados del alojamiento.

Pruebas con Chrome instalado y una URL de pruebas que termine en barra:

- `node tests/browser.mjs URL` verifica la navegación móvil, las cantidades, el OCR con un ticket sintético y la reapertura sin red. Con WK=1 utiliza Playwright WebKit.
- `node tests/shared.mjs URL` utiliza dos navegadores y dos códigos aleatorios. Escribe dos registros de prueba en el servicio.
- En macOS, crea un directorio temporal y compila `swiftc ../ios/App/Model.swift tests/interop/main.swift -o /tmp/chef-interop`. Ejecuta `/tmp/chef-interop DIR`, `node tests/interop/check.mjs DIR` y `/tmp/chef-interop DIR read` para comprobar los dos formatos cifrados. Ejecuta `node tests/interop/import.mjs URL DIR/Chef.json` para comprobar la migración.

## Versión 1.2.0 y compras anteriores

En Ajustes → Acerca de Chef Compra puedes consultar la versión, la fecha de publicación, las novedades y la última sincronización correcta de la lista y de tu perfil. El botón de comprobación consulta version.json. En iOS nativo se abre con el botón de información de Mi compra. Instalar una nueva compilación nativa sigue requiriendo firma.

Al marcar un producto en cesta se guarda la estimación de la línea en esa semana, sin viajes. En Historial de compras puedes confirmar el total de la línea y el comercio. Los importes confirmados se comparten con el grupo familiar de esa semana. Los productos de versiones anteriores sin importe quedan identificados. Desmarcar un artículo lo saca del historial semanal. Usa la versión actual en los dispositivos que editan la semana para conservar los nuevos campos.

Análisis de precios muestra la diferencia entre tiendas por unidad. La evolución compara la misma fuente, formato y tienda con su primer registro disponible en los 30 días anteriores al último. Puede haber diferencias entre variedades. El histórico de la compra no depende de la actualización de los precios.
