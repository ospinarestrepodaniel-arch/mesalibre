# Actualizar una instalación existente

MESALIBRE · ACTUALIZACIÓN DE DISEÑO 0.2
Para tu aplicación existente. No crees otro proyecto.

ANTES DE EMPEZAR
Conserva una copia de los archivos actuales y una copia de seguridad de tu base de datos. Mantén tus variables de Vercel tal como están. No compartas claves ni contraseñas. Este ZIP no lleva claves.

PASO 1 · ACTUALIZAR GITHUB
Descomprime MesaLibre_Diseno_0.2.zip en tu computador.
Abre el repositorio de GitHub que ya está conectado a tu MesaLibre.
Pulsa Add file > Upload files.
Sube las carpetas y archivos que están DENTRO del ZIP, en la raíz donde ya están package.json, app y components. No subas el ZIP ni una carpeta exterior que contenga todo.
Confirma la subida con Commit changes.
No borres el repositorio ni crees otra aplicación.

PASO 2 · ESPERAR VERCEL
Abre tu proyecto existente en Vercel. Espera a que el nuevo despliegue diga Ready.
Si falla, no cambies Supabase todavía: envía solamente el primer mensaje de error de Build Logs, sin claves. El proyecto requiere Node 22.x.
La interfaz nueva puede mostrar que falta instalar el diseño hasta completar el paso 3.

PASO 3 · INSTALAR SOLO LA ACTUALIZACIÓN
En tu proyecto EXISTENTE de Supabase abre SQL Editor > New query.
En tu computador abre database/03_Diseno_y_fuentes.sql.
Copia TODO su contenido, pégalo en la consulta nueva y pulsa Run una sola vez.
NO ejecutes otra vez 01_Esquema_inicial.sql ni 02_Seguridad_y_panel.sql.
NO uses el antiguo archivo SQL completo. NO borres tablas ni usuarios.
El archivo 03 crea las tablas de diseño, el historial, los permisos y el espacio mesalibre-fonts. No necesita que crees manualmente ese espacio.
Si aparece un error, detente y comparte el mensaje sin claves. No intentes arreglarlo borrando tablas o quitando seguridad. El archivo usa una transacción: una instalación fallida debe revisarse antes de reintentar.
Si dice que la actualización ya existe, no vuelvas a ejecutarlo.

PASO 4 · PROBAR SIN CAMBIAR LA CARTA
Entra a MesaLibre con tu cuenta propietaria o administradora del restaurante.
En el panel selecciona tu carta y abre Diseño de mi carta.
Elige una plantilla, modifica un color y pulsa Guardar borrador.
Abre tu carta pública en otra pestaña: no debe cambiar todavía.
Solo los propietarios y administradores pueden modificar el diseño. El rol editor de productos no recibe este permiso.

PASO 5 · PUBLICAR EL DISEÑO
Cuando estés conforme con la vista previa, pulsa Publicar diseño.
Abre o actualiza tu carta pública para comprobarla en el celular.
No cambies el nombre de la dirección de tu restaurante ni el de la carta. Al actualizar el proyecto existente y conservar esas direcciones, conservas el enlace y el QR.
Si la carta estaba oculta, publicar el diseño no la hace visible automáticamente.

LO QUE PUEDES PERSONALIZAR
- Cinco plantillas: Bosque, Editorial, Noche, Esencial y Atardecer.
- Cualquier color hexadecimal, degradados, cuatro texturas y tu propia imagen de fondo.
- Catálogo de 1.961 familias de letras; fuente independiente para títulos y textos.
- Subida de tus fuentes WOFF2, WOFF, TTF y OTF, con permiso de uso web.
- Tamaño, grosor, espacio entre letras y mayúsculas/minúsculas.
- Portada con imagen o anuncio de bienvenida que se puede cerrar.
- Fechas opcionales para portada y banners; se introducen con la hora de tu dispositivo y se guardan en UTC.
- Hasta doce banners con foto, texto y botón hacia un producto.
- Tarjetas, lista o vista editorial; opacidad, esquinas y espaciado.
- Columnas en computador; distribución adaptada para celular.
- Ocultar las fotos de los productos sin borrar los archivos.
- Sellos de nuevo, recomendado y etiquetas propias por producto.
- Aparición suave, desplazamiento y movimiento sutil de portada.
- Vista previa para celular y computador.
- Borrador independiente y últimas veinte versiones publicadas. Restaurar prepara un borrador; requiere publicar para cambiar la carta.

LÍMITES REALES
Las combinaciones de diseño no están restringidas a las cinco plantillas, pero no hay almacenamiento ilimitado.
Esta versión mantiene el límite existente de 40 imágenes por restaurante (incluye archivos huérfanos) y 100 MB de imágenes registradas, con máximo 5 MB por subida. Añade hasta 4 archivos de fuentes propias por restaurante, de máximo 2 MB cada uno. Los límites del plan de Supabase también aplican. No se aumentaron silenciosamente las cuotas anteriores.
La biblioteca de letras usa Google Fonts y necesita internet. Algunos grosores pueden ser aproximados por el navegador si la familia no los incluye.
Para reemplazar archivos cuando se agote la cuota, elimina primero los que no estén en uso. Las fuentes referenciadas por un diseño, borrador o historial no se pueden borrar.
El contraste mostrado es una ayuda: debes revisar las fotos, transparencias y degradados visualmente.
Los visitantes que prefieren reducir movimiento no recibirán las animaciones.
La programación de promociones se evalúa al cargar la carta: no envía correos ni notificaciones.
Solo el diseño tiene borrador independiente; los cambios de productos, categorías y precios siguen siendo inmediatos en cartas publicadas.
Los archivos de imagen y fuentes se sirven desde espacios públicos para que pueda abrirlos el cliente: no subas información confidencial.

DEMOSTRACIÓN
Después de desplegar puedes abrir /demo/diseno en tu aplicación para explorar sin iniciar sesión. Los cambios y archivos de esta demostración son locales, no se guardan y no afectan a tu carta real.

QUÉ SE VERIFICÓ
La aplicación compila. Pasaron las pruebas de precios/pedidos y 42 comprobaciones locales de instalación y seguridad, incluyendo borradores privados, separación entre restaurantes y permisos de diseño. Se probaron en navegador las plantillas, fondo propio, selección y subida local de fuente, portada, anuncio, banners, fotos ocultas, espaciado, animaciones y vista móvil.
No se ejecutó esta migración en tu Supabase real ni se desplegó esta actualización en tu Vercel. Las subidas, publicación e historial contra tu servicio real se comprueban tras instalarla. La demostración no sustituye esas pruebas.
