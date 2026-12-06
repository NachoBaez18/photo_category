# Photo Category

Aplicación Flutter Android offline, en español, sin cuentas ni servidor.

## Alcance
- Categorías editables con nombre, icono y color.
- Cámara nativa e importación múltiple sin recompresión adicional; originales privados y miniaturas.
- Galería, zoom, filtros por fecha y categoría, selección múltiple, movimiento y eliminación confirmada.
- Compartir selección o categoría por menú nativo, incluyendo WhatsApp; calidad original cuando el receptor lo permita.
- Exportar y restaurar ZIP local con manifiesto versionado, categorías y originales; validar antes de reemplazar datos. Exportación por categoría.
- Tema claro/oscuro, tutorial e indicador de almacenamiento.

## Arquitectura prevista
Flutter, Material 3, Riverpod, GoRouter, Drift/SQLite, image_picker, path_provider, share_plus. GitHub Actions para análisis, pruebas y APK.

## Seguridad
No borrar originales de la galería. No subir fotos a GitHub. Validar rutas y tamaños de ZIP y restaurar en staging. Guardar respaldo fuera del directorio privado y copiar a otro dispositivo para proteger frente a pérdida del teléfono.

## Estado
Especificación inicial; implementación pendiente.
