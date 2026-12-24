# Chef Compra para iPhone

[Instalación de la PWA, exportación y vinculación de dispositivos](../pwa/README.md)

Abre ChefCompra.xcodeproj en Xcode, selecciona el destino ChefCompra y un iPhone con iOS 17 o posterior. Para instalar en tu móvil selecciona tu equipo en Signing & Capabilities y ajusta el identificador si está ocupado. Ejecuta con ⌘R. El proyecto está generado y no requiere librerías externas de Swift. Si cambias project.yml puedes regenerarlo con XcodeGen.

## Prueba rápida

1. En Mi compra añade 1 kg de arroz. Pulsa el selector verde y cambia de mejor combinación a Carrefour. Al tocar el producto puedes consultar cada precio, su fecha y su descripción.
2. En Menú guarda arroz con pollo para dos personas el lunes. La cantidad total de arroz pasa a 1,16 kg. Cambia las raciones o elimina el plato y comprueba que se conserva el kilo manual. Cada semana tiene su propia lista. Toca la fecha para volver a la semana actual.
3. Desliza una fila para marcar que ya tienes ese ingrediente en casa. El círculo marca una compra realizada y conserva su importe en el presupuesto.
4. En Precios abre un ticket o una etiqueta con la cámara o Fotos. Pulsa las líneas detectadas y comprueba nombre, tienda, fecha, unidad, cantidad e importe. Para 500 g escribe 0,5 kg. Vincula abreviaturas al producto del catálogo. Guarda cada línea individualmente. Vision procesa las fotos en el dispositivo. Para borrar un registro, desliza su fila en Historial.


## Catálogo y familia

El iPhone descarga el catálogo de https://reclamatucomunidad.com/chef/prices.php y, si falla, consulta el mismo JSON de la rama catalog. No hay que arrancar un servidor en el Mac. GitHub Actions actualiza los alimentos de Prices.json y una selección adicional de básicos a las 05:17 UTC. El servidor mantiene una caché de una hora. Al añadir un producto o actualizar su ficha, la app consulta automáticamente Mercadona, Carrefour, Dia, Lidl y Aldi a través de /chef/search.php. En Precios → Zona de búsqueda se cambia el código postal (inicialmente 28001). La app envía nombre, unidad, zona y preferencia de Lidl Plus al servicio. Carrefour utiliza su catálogo general sin confirmar disponibilidad local. Los precios exclusivos de Lidl Plus solo entran en la comparación si se activa la opción en Precios y se han registrado en las últimas 24 horas. Verifica los requisitos de la promoción en tienda. La ficha distingue precios en directo, consultas bloqueadas y referencias del catálogo diario (zona de referencia 28001). El servidor puede completar una tienda sin resultados con una referencia de las últimas 48 horas, siempre con su fecha original. Se conserva el historial. El servidor reutiliza resultados durante 30 minutos y búsquedas vacías durante 90 segundos. Las referencias varían por zona, variedad y disponibilidad.

El último precio por comercio se conserva cuando una consulta falla o no devuelve novedades. Si el comercio elegido nunca ha tenido precio, se muestra la última referencia de otra tienda como estimación. No se incluye esa sustitución en el sobrecoste comparable. Los avisos de bajada aparecen al recibir un precio inferior. En la ficha se puede programar una notificación local de caducidad.

En Mi compra → Familia y desplazamientos, elige cuánto cuesta cada parada adicional. La app evalúa las combinaciones de las cinco cadenas y redondea a envases completos cuando conoce el tamaño. En un ticket, marca la opción de envase solo si la cantidad corresponde a un único paquete. Para un código nuevo asocia el nombre y la unidad una vez. La asociación permanece en ese iPhone.

Crea un grupo, comparte el código de forma privada e introdúcelo en el otro iPhone. Quien tenga el código puede editar el menú y la compra de cada semana. Ambos dispositivos consultan cada cinco segundos la semana que tengan abierta en primer plano. Los cambios simultáneos requieren elegir una de las versiones en Familia. Se comparte la semana cifrada con AES-GCM. Las fotos y los precios personales no se comparten. Salir del grupo no revoca códigos antiguos.

En Menú se pueden crear recetas por ración y generar una semana según presupuesto, personas, alimentos preferidos y exclusiones. La planificación utiliza reglas locales, prioriza variedad y revisa el coste final. Puede no encontrar todos los menús posibles. Las exclusiones buscan texto y no verifican alérgenos.

## Alojamiento

Para la búsqueda instala Python 3.11 o posterior con un entorno virtual env en la carpeta del servicio, instala supermercapy==0.1.0 y copia el paquete src/supermercados_mcp junto a search.php. El alojamiento debe permitir proc_open y /usr/bin/timeout.

Los archivos PHP de hosting se alojan fuera de la raíz pública. Solo se exponen los puntos de entrada de hosting/public bajo /chef/. Adapta su ruta relativa a la instalación. Crea un directorio privado chef-private junto al del servicio. En producción, database.php en ese directorio devuelve una conexión PDO de MySQL y schema.sql crea la tabla de semanas. Configura límites de peticiones en el alojamiento y copias de seguridad. Nunca subas credenciales al repositorio.

## Pruebas

Desde ios ejecuta `swiftc App/Model.swift Tests/main.swift -o /tmp/chef-check && /tmp/chef-check`. Desde la raíz, con las dependencias de desarrollo instaladas, ejecuta `python -m pytest tests/test_ios.py`.

## Inicio y versión

En Mi compra se accede al historial de la semana, al análisis por producto y a la captura de tickets. El botón de información de la barra superior abre Acerca de Chef Compra. Los cambios de precios no alteran las estimaciones guardadas al marcar productos en cesta. Puedes confirmar lo pagado en el historial. La lista familiar incluye los importes de compra de la semana compartida. Actualiza todos los dispositivos que editen el grupo para que conserven estos campos.
