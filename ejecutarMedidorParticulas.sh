#!/bin/bash

# Script para ejecutar cliente y servidor EcoMonitor simultáneamente
# Uso: ./ejecutar.sh

echo "🚀 Iniciando EcoMonitor..."
echo "================================"

# Obtener directorio del script
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"

# Verificar que Python está disponible
if ! command -v python3 &> /dev/null; then
    echo "❌ Error: python3 no está disponible"
    exit 1
fi

# Función para limpiar procesos al salir
cleanup() {
    echo ""
    echo "🛑 Deteniendo procesos..."
    kill $SERVIDOR_PID $CLIENTE_PID 2>/dev/null
    exit 0
}

# Capturar Ctrl+C para limpiar procesos
trap cleanup SIGINT

# Iniciar servidor (aplicación gráfica)
echo "📊 Iniciando servidor gráfico..."
cd "$DIR/MedidorParticulas/servidor"
# Verificar que el ejecutable existe y es ejecutable
if [ ! -x "./ecomonitor" ]; then
    echo "❌ Error: ./ecomonitor no encontrado o no es ejecutable"
    exit 1
fi
./ecomonitor &
SERVIDOR_PID=$!

# Esperar un momento para que el servidor se inicie
sleep 5

# Iniciar cliente Python
echo "🌡️  Iniciando cliente de sensores..."
cd "$DIR/MedidorParticulas/cliente"
# Verificar que las dependencias están instaladas
if [ -f "requirements.txt" ]; then
    echo "📦 Verificando dependencias Python..."
    pip3 install -r requirements.txt &> /dev/null
fi
python3 atmospheric_client.py &
CLIENTE_PID=$!

echo ""
echo "✅ Sistema iniciado correctamente"
echo "   - Servidor: PID $SERVIDOR_PID"
echo "   - Cliente:  PID $CLIENTE_PID"
echo ""
echo "💡 Presiona Ctrl+C para detener ambos procesos"
echo "================================"

# Mantener el script corriendo hasta que el usuario lo detenga
wait