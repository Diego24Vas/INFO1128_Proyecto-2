#!/bin/bash

echo "🔧 Configurando entorno para IMAGE HTTP SERVER v2.0"
echo "📦 Instalando dependencias de Python..."

# Instalar dependencias de Python
pip3 install requests pillow

echo ""
echo "✅ Dependencias instaladas correctamente"
echo ""
echo "📋 Instrucciones de uso:"
echo "1. Abrir Lazarus"
echo "2. Abrir el proyecto ImageServer.lpi en la carpeta clon_2"
echo "3. Compilar y ejecutar (F9)"
echo "4. Presionar 'Iniciar Servidor' en la aplicación"
echo "5. Ejecutar el cliente de prueba:"
echo "   python3 test_client.py [puerto]"
echo ""
echo "🌐 El servidor estará disponible en http://localhost:8080"
echo "📡 Endpoint: POST /upload_image"
echo ""
echo "🔬 Para probar manualmente con curl:"
echo "curl -X POST -H 'Content-Type: image/png' --data-binary @imagen.png http://localhost:8080/upload_image"