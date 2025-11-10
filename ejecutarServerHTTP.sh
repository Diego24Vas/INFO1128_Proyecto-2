set -e

echo "Iniciando ServerHTTP..."
echo "================================"

# Obtener directorio del script
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"

# Verificar que Python está disponible
if ! command -v python3 &> /dev/null; then
    echo "Error: python3 no está disponible"
    exit 1
fi

# Usar el .venv creado en la raíz del proyecto (InterfacesOficial/.venv)
VENV_ROOT="$DIR/.venv"
if [ ! -d "$VENV_ROOT" ]; then
    echo "No se encontró .venv en la raíz ($VENV_ROOT). Creando virtualenv en la raíz"
    python3 -m venv "$VENV_ROOT" || { echo "❌ Falló la creación del virtualenv en la raíz"; exit 1; }
fi

# Activar el virtualenv de la raíz
if [ -f "$VENV_ROOT/bin/activate" ]; then
    # shellcheck source=/dev/null
    source "$VENV_ROOT/bin/activate"
    echo ".venv activado: $VENV_ROOT"
else
    echo "No se puede activar .venv en la raíz (no existe bin/activate). Se usará python3 del sistema"
fi

# Instalar dependencias si hay requirements
if [ -f "$DIR/ServerHTTP/requirements.txt" ]; then
    echo "Instalando dependencias (ServerHTTP/requirements.txt)..."
    pip install -r "$DIR/ServerHTTP/requirements.txt"
elif [ -f "$DIR/requirements.txt" ]; then
    echo "Instalando dependencias (requirements.txt en raíz)..."
    pip install -r "$DIR/requirements.txt"
else
    echo "No se encontró requirements.txt, omitiendo instalación de dependencias"
fi

# Función para limpiar procesos al salir
cleanup() {
    echo ""
    echo "Deteniendo procesos..."
    kill $SERV_PID $CLI_PID 2>/dev/null || true
    exit 0
}

# Capturar Ctrl+C para limpiar procesos
trap cleanup SIGINT

# Iniciar servidor
echo "📡 Iniciando servidor..."
cd "$DIR/ServerHTTP/servidor"

# Si existe un ejecutable llamado ImageServer, se ejecuta. Si no, se intenta fallback con python -m http.server
if [ -x "./ImageServer" ]; then
    echo "▶Lanzando ejecutable ./ImageServer"
    ./ImageServer &
    SERV_PID=$!
elif [ -f "ImageServer" ]; then
    # archivo presente pero no ejecutable: intentar con python
    echo "▶Found ImageServer file but not executable; intentando con python"
    python3 ImageServer &
    SERV_PID=$!
else
    echo "No se encontró ./ImageServer; ejecutando servidor HTTP simple en el directorio de servidor (puerto 8000) como fallback"
    # Nota: este fallback sirve sólo para pruebas simples de archivos estáticos
    python3 -m http.server 8000 &
    SERV_PID=$!
fi

sleep 1

# Iniciar cliente Python
echo "Iniciando cliente..."
cd "$DIR/ServerHTTP/cliente"

if [ -f "test_client.py" ]; then
    python3 Client.py &
    CLI_PID=$!
else
    # buscar cualquier .py en cliente como fallback
    FIRST_PY=$(ls *.py 2>/dev/null | head -n1 || true)
    if [ -n "$FIRST_PY" ]; then
        echo "Ejecutando $FIRST_PY como cliente fallback"
        python3 "$FIRST_PY" &
        CLI_PID=$!
    else
        echo "No se encontró script de cliente en ServerHTTP/cliente"
        CLI_PID=0
    fi
fi

echo ""
echo "Sistema iniciado correctamente"
echo "   - Servidor: PID $SERV_PID"
echo "   - Cliente:  PID $CLI_PID"
echo ""
echo "Presiona Ctrl+C para detener ambos procesos"
echo "================================"

# Mantener el script corriendo hasta que el usuario lo detenga
wait
