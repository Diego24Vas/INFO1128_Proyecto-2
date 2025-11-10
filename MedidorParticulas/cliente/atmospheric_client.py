import requests
import json
import time
import random
from datetime import datetime
import os
import sqlite3

MONITOR_URL = "http://localhost:8080/data"
JSON_BACKUP = "ecodata_backup.json"
DATABASE_FILE = "atmosphere.db"

# Almacén global para backup de datos
ecological_data_store = []

def generate_system_date():
    """Genera fecha de sistema simulada"""
    return random.randint(1, 10)

def get_current_time():
    """Obtiene hora actual del sistema"""
    return datetime.now().strftime("%H:%M:%S")

def create_sensor_reading(sensor_number):
    """Crea lecturas simuladas para un sensor específico"""
    sensor_data = {
        "id": sensor_number,                                    # ID del sensor (1-10)
        "sFe": generate_system_date(),                          # Fecha del sistema (simulada)
        "sHo": get_current_time(),                             # Hora del sistema
        "p25": round(random.gauss(mu=12, sigma=4), 2),         # Partículas PM 2.5 ug/m3
        "p10": round(random.gauss(mu=22, sigma=5), 2),         # Partículas PM 10 ug/m3  
        "T": round(random.gauss(mu=18, sigma=4), 2),           # Temperatura ambiente (°C)
        "hR": round(random.gauss(mu=65, sigma=12), 2),         # Humedad relativa (%)
        "pA": round(random.gauss(mu=1013, sigma=8), 2)         # Presión atmosférica (hPa)
    }
    return sensor_data

def store_backup_json():
    """Almacena backup de datos en archivo JSON"""
    try:
        with open(JSON_BACKUP, 'w', encoding='utf-8') as backup_file:
            json.dump(ecological_data_store, backup_file, indent=2, ensure_ascii=False)
        print(f"💾 Backup creado: {JSON_BACKUP} ({len(ecological_data_store)} entradas)")
    except Exception as error:
        print(f"✗ Fallo backup JSON: {error}")

def setup_database():
    """Inicializa la base de datos y tabla si no existe"""
    try:
        db_connection = sqlite3.connect(DATABASE_FILE)
        db_cursor = db_connection.cursor()
        
        db_cursor.execute('''
            CREATE TABLE IF NOT EXISTS atmospheric_sensors (
                record_id INTEGER PRIMARY KEY AUTOINCREMENT,
                sensor_number INTEGER NOT NULL,
                system_date TEXT,
                system_time TEXT,
                pm25_level REAL,
                pm10_level REAL,
                air_temperature REAL,
                relative_humidity REAL,
                atmospheric_pressure REAL,
                measurement_timestamp INTEGER
            )
        ''')
        
        db_connection.commit()
        db_connection.close()
        print(f"✓ Base de datos {DATABASE_FILE} preparada")
    except Exception as error:
        print(f"✗ Error configuración BD: {error}")

def insert_batch_database(sensor_batch, timestamp_value):
    """Inserta lote de mediciones en la base de datos"""
    try:
        db_connection = sqlite3.connect(DATABASE_FILE)
        db_cursor = db_connection.cursor()
        
        for reading in sensor_batch:
            db_cursor.execute('''
                INSERT INTO atmospheric_sensors 
                (sensor_number, system_date, system_time, pm25_level, pm10_level, 
                 air_temperature, relative_humidity, atmospheric_pressure, measurement_timestamp)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ''', (
                reading['id'],
                str(reading['sFe']),
                reading['sHo'],
                reading['p25'],
                reading['p10'],
                reading['T'],
                reading['hR'],
                reading['pA'],
                timestamp_value
            ))
        
        db_connection.commit()
        db_connection.close()
    except Exception as error:
        print(f"✗ Error inserción BD: {error}")

def transmit_sensor_batch():
    """Genera y transmite un paquete con datos de los 10 sensores"""
    try:
        # Crear mediciones para todos los sensores
        sensor_batch = []
        batch_timestamp = int(time.time())
        
        for sensor_id in range(1, 11):
            sensor_reading = create_sensor_reading(sensor_id)
            sensor_batch.append(sensor_reading)
            ecological_data_store.append(sensor_reading)
        
        # Estructurar paquete de datos
        data_package = {
            "timestamp": batch_timestamp,
            "datos": sensor_batch
        }
        
        # Guardar en base de datos
        insert_batch_database(sensor_batch, batch_timestamp)
        
        # Transmitir paquete completo
        http_response = requests.post(
            MONITOR_URL,
            json=data_package,
            headers={"Content-Type": "application/json"},
            timeout=3
        )
        
        if http_response.status_code == 200:
            # Calcular promedios del lote
            avg_pm25 = sum(reading['p25'] for reading in sensor_batch) / 10
            avg_temp = sum(reading['T'] for reading in sensor_batch) / 10
            print(f"✓ Paquete transmitido: 10 sensores | PM2.5: {avg_pm25:.2f} | T: {avg_temp:.2f}°C | BD: ✓")
            return True
        else:
            print(f"✗ Error HTTP {http_response.status_code}: {http_response.text}")
            return False
            
    except requests.exceptions.ConnectionError:
        print(f"✗ Conexión fallida a {MONITOR_URL}")
        return False
    except Exception as error:
        print(f"✗ Fallo: {error}")
        return False

def run_monitoring_client():
    print("=" * 75)
    print("CLIENTE ECOMONITOR - SISTEMA DE VIGILANCIA ATMOSFÉRICA")
    print("Transmitiendo paquetes de 10 sensores cada 1 segundo")
    print(f"Almacenando en: {DATABASE_FILE} (SQLite) y {JSON_BACKUP} (JSON)")
    print("Usar Ctrl+C para finalizar")
    print("=" * 75)
    
    # Preparar base de datos
    setup_database()
    
    # Esperar inicio del servidor
    time.sleep(3)
    
    transmission_cycle = 0
    
    try:
        while True:
            # Transmitir lote de sensores
            if transmit_sensor_batch():
                transmission_cycle += 1
                
                # Crear backup cada 8 ciclos (cada 8 segundos)
                if transmission_cycle % 8 == 0:
                    store_backup_json()
                    print(f"\n--- {transmission_cycle} paquetes transmitidos ({transmission_cycle * 10} lecturas totales) ---\n")
            
            time.sleep(1)  # Pausa entre transmisiones
            
    except KeyboardInterrupt:
        print("\n\n✓ Cliente finalizado por usuario")
        # Backup final antes de salir
        store_backup_json()
        print(f"✓ Total de lecturas almacenadas: {len(ecological_data_store)}")
        print(f"✓ Base de datos: {DATABASE_FILE}")

if __name__ == "__main__":
    run_monitoring_client()