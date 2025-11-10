#!/usr/bin/env python3
"""
Cliente de prueba para IMAGE HTTP SERVER v2.0
Envía imágenes cada segundo al servidor HTTP
"""

import requests
import time
import os
import random
import sys
from pathlib import Path

def get_images_from_folder():
    """Obtiene lista de imágenes de la carpeta img/"""
    img_folder = Path("img")
    
    if not img_folder.exists():
        print(f"⚠️  Carpeta 'img' no encontrada")
        return []
    
    # Extensiones de imagen soportadas
    image_extensions = {'.jpg', '.jpeg', '.png', '.bmp', '.gif', '.tiff', '.ico', '.xpm'}
    
    images = []
    for ext in image_extensions:
        images.extend(img_folder.glob(f"*{ext}"))
        images.extend(img_folder.glob(f"*{ext.upper()}"))
    
    return sorted(images)

def load_image_file(image_path):
    """Carga una imagen desde archivo"""
    try:
        with open(image_path, 'rb') as f:
            return f.read()
    except Exception as e:
        print(f"✗ Error al cargar imagen {image_path}: {e}")
        return None

def send_image_to_server(server_url, image_data, image_name):
    """Envía imagen al servidor"""
    try:
        # Detectar tipo de contenido basado en la extensión
        ext = Path(image_name).suffix.lower()
        content_type = {
            '.jpg': 'image/jpeg',
            '.jpeg': 'image/jpeg',
            '.png': 'image/png',
            '.bmp': 'image/bmp',
            '.gif': 'image/gif',
            '.tiff': 'image/tiff',
            '.ico': 'image/x-icon',
            '.xpm': 'image/x-xpixmap'
        }.get(ext, 'image/jpeg')
        
        response = requests.post(
            f"{server_url}/upload_image",
            data=image_data,
            headers={'Content-Type': content_type},
            timeout=5
        )
        
        if response.status_code == 200:
            print(f"✓ {image_name} enviada correctamente: {response.text}")
            return True
        else:
            print(f"✗ Error {response.status_code} al enviar {image_name}: {response.text}")
            return False
            
    except requests.exceptions.RequestException as e:
        print(f"✗ Error de conexión al enviar {image_name}: {e}")
        return False

def main():
    server_url = "http://localhost:9090"  # Puerto actualizado
    
    if len(sys.argv) > 1:
        try:
            port = int(sys.argv[1])
            server_url = f"http://localhost:{port}"
        except ValueError:
            print("Puerto inválido, usando puerto por defecto 9090")
    
    print(f"🚀 Cliente de prueba para IMAGE HTTP SERVER v2.0")
    print(f"📡 Servidor: {server_url}")
    print(f"📁 Buscando imágenes en carpeta 'img/'...")
    
    # Obtener lista de imágenes
    images = get_images_from_folder()
    
    if not images:
        print(f"❌ No se encontraron imágenes en la carpeta 'img/'")
        print(f"   Crea la carpeta 'img' y coloca archivos de imagen (jpg, png, bmp, etc.)")
        return
    
    print(f"📸 Encontradas {len(images)} imágenes: {[img.name for img in images]}")
    print(f"⏱️  Enviando imágenes cada segundo...")
    print(f"🛑 Presiona Ctrl+C para detener\n")
    
    # Verificar que el servidor esté disponible
    try:
        response = requests.get(server_url, timeout=5)
        print(f"✓ Servidor disponible: {response.status_code}\n")
    except:
        print(f"⚠️  No se puede conectar al servidor en {server_url}")
        print("   Asegúrate de que el servidor esté ejecutándose\n")
    
    success_count = 0
    error_count = 0
    
    try:
        while True:
            # Seleccionar imagen aleatoria de la carpeta
            selected_image = random.choice(images)
            print(f"📤 Enviando {selected_image.name}...")
            
            # Cargar imagen desde archivo
            image_data = load_image_file(selected_image)
            
            if image_data:
                # Enviar al servidor
                if send_image_to_server(server_url, image_data, selected_image.name):
                    success_count += 1
                else:
                    error_count += 1
            else:
                error_count += 1
            
            print(f"📊 Estadísticas: {success_count} exitosas, {error_count} errores\n")
            
            time.sleep(1)  # Esperar 1 segundo
            
    except KeyboardInterrupt:
        print(f"\n🛑 Detenido por el usuario")
        print(f"📊 Resumen final:")
        print(f"   - Imágenes enviadas exitosamente: {success_count}")
        print(f"   - Errores: {error_count}")
        print(f"   - Total de intentos: {success_count + error_count}")

if __name__ == "__main__":
    main()