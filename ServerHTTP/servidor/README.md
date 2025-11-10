# IMAGE HTTP SERVER v2.0

## Descripción
Servidor HTTP mejorado para recibir imágenes mediante peticiones POST. Esta versión incluye mejoras significativas en el manejo de hilos, interfaz de usuario y estabilidad.

## Características principales

### ✨ Nuevas mejoras
- **Manejo seguro de hilos**: El servidor HTTP funciona en un hilo separado para evitar bloqueos de la interfaz
- **Procesamiento asíncrono**: Las imágenes se procesan en hilos workers independientes
- **Interfaz mejorada**: Diseño más profesional con 25 paneles (5x5) para imágenes
- **Control avanzado**: Menús, barra de estado, barra de progreso y controles mejorados
- **Validaciones robustas**: Mejor manejo de errores y validación de datos
- **Configuración flexible**: Puerto configurable desde la interfaz
- **Respuestas JSON**: API REST con respuestas estructuradas

### 🔧 Características técnicas
- **Puerto por defecto**: 8080 (configurable)
- **Máximo de imágenes**: 25 (5x5 grid)
- **Tamaño máximo por imagen**: 10 MB
- **Endpoint**: `POST /upload_image`
- **Formatos soportados**: PNG, JPEG, GIF, BMP
- **Threading**: Servidor HTTP en hilo separado + workers para procesamiento
- **Sincronización**: Critical sections para operaciones thread-safe

## Instalación y uso

### Requisitos previos
- Free Pascal/Lazarus IDE
- Linux (desarrollado para Ubuntu/Debian)

### Pasos para compilar
1. Abrir Lazarus IDE
2. Abrir el archivo `ImageServer.lpi`
3. Compilar el proyecto (F9)
4. Ejecutar la aplicación

### Uso del servidor
1. Iniciar la aplicación
2. Configurar el puerto (opcional, por defecto 8080)
3. Presionar "Iniciar Servidor"
4. El servidor estará listo para recibir imágenes

## Cliente de prueba

Se incluye un cliente de prueba en Python (`test_client.py`) que:
- Genera imágenes de prueba con texto y gráficos
- Envía una imagen por segundo al servidor
- Muestra estadísticas de envío en tiempo real

### Configurar cliente de prueba
```bash
# Instalar dependencias
pip3 install requests pillow

# Ejecutar cliente
python3 test_client.py [puerto]
```

### Script de configuración automática
```bash
./setup.sh
```

## API del servidor

### Endpoints disponibles

#### POST /upload_image
Recibe una imagen y la muestra en la interfaz

**Request:**
- Content-Type: image/png, image/jpeg, etc.
- Body: Datos binarios de la imagen

**Response exitosa (200):**
```json
{
  "success": true,
  "message": "Imagen recibida correctamente",
  "total_images": 15,
  "request_count": 42
}
```

**Response de error (400/413/500):**
```json
{
  "error": "Descripción del error",
  "max_size": 10485760
}
```

#### GET /
Página de información del servidor

**Response (200):**
```html
<html>
  <body>
    <h1>IMAGE HTTP SERVER v2.0</h1>
    <p>Imágenes cargadas: 15/25</p>
    <p>Peticiones procesadas: 42</p>
  </body>
</html>
```

### Probar con curl
```bash
# Enviar imagen
curl -X POST -H "Content-Type: image/png" \
     --data-binary @imagen.png \
     http://localhost:8080/upload_image

# Ver información del servidor
curl http://localhost:8080/
```

## Arquitectura del código

### Clases principales

#### THTTPServerThread
- Ejecuta el servidor HTTP en hilo separado
- Evita bloqueos de la interfaz de usuario
- Manejo seguro de terminación

#### TImageProcessThread
- Procesa imágenes recibidas de forma asíncrona
- Utiliza `Synchronize` para actualizar la interfaz
- Auto-destrucción cuando termina el procesamiento

#### TMainForm
- Interfaz principal de la aplicación
- Gestión de paneles de imágenes (5x5 = 25 paneles)
- Control del ciclo de vida del servidor
- Sincronización thread-safe con `TCriticalSection`

### Mejoras de seguridad
- Validación de tamaño máximo de imagen (10 MB)
- Manejo de excepciones en todos los hilos
- Limpieza automática de hilos terminados
- Confirmación antes de cerrar con servidor activo

### Mejoras de interfaz
- Menú principal con atajos de teclado
- Barra de estado con información en tiempo real
- Barra de progreso visual
- Paneles de imágenes con indicadores visuales (verde=éxito, rojo=error)
- Diálogos de confirmación para operaciones críticas

## Diferencias con la versión anterior

| Aspecto | Versión anterior | Versión 2.0 |
|---------|-----------------|-------------|
| Paneles de imágenes | 15 (3x5) | 25 (5x5) |
| Threading | Básico | Avanzado con workers |
| Interfaz | Simple | Profesional con menús |
| API | Respuestas texto | JSON estructurado |
| Validación | Básica | Robusta con límites |
| Configuración | Fija | Puerto configurable |
| Monitoreo | Limitado | Estadísticas completas |

## Solución de problemas

### El servidor no inicia
- Verificar que el puerto esté disponible
- Comprobar permisos de firewall
- Revisar que no haya otra instancia ejecutándose

### Las imágenes no se cargan
- Verificar formato de imagen soportado
- Comprobar tamaño de la imagen (<10 MB)
- Revisar logs de la aplicación

### Problemas de compilación
- Verificar versión de Free Pascal/Lazarus
- Comprobar que todas las unidades estén disponibles
- Reinstalar dependencias de LCL si es necesario

## Créditos
- Desarrollado con Free Pascal/Lazarus
- Utiliza la unidad `fphttpserver` para el servidor HTTP
- Cliente de prueba desarrollado en Python 3