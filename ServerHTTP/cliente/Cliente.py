import requests
import time
import random
import sys
from pathlib import Path
from io import BytesIO

try:
    from PIL import Image
    PIL_AVAILABLE = True
except Exception:
    PIL_AVAILABLE = False


def convert_to_jpeg_bytes(image_bytes, quality=85):
    """Convierte bytes de imagen a JPEG y devuelve bytes JPEG en memoria."""
    try:
        img = Image.open(BytesIO(image_bytes))
        rgb = img.convert('RGB')
        out = BytesIO()
        rgb.save(out, format='JPEG', quality=quality)
        return out.getvalue()
    except Exception as e:
        return None

def get_images_from_folder():
    """Obtiene lista de imágenes de la carpeta img/"""
    img_folder = Path("img")
    
    if not img_folder.exists():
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
        return None

def send_image_to_server(server_url, image_data, image_name):
    """Envía imagen al servidor y solo imprime si tiene éxito."""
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
        
        # Intento principal
        response = requests.post(
            f"{server_url}/upload_image",
            data=image_data,
            headers={'Content-Type': content_type},
            timeout=5
        )

        if response.status_code == 200:
            print(f"Enviado: {image_name}") # ÚNICO MENSAJE
            return True
        else:
            # Fallback si falla (ej. Access violation)
            if response.status_code >= 500 and 'Access' in response.text:
                if not PIL_AVAILABLE:
                    return False

                jpeg_bytes = convert_to_jpeg_bytes(image_data)
                if jpeg_bytes:
                    try:
                        resp2 = requests.post(
                            f"{server_url}/upload_image",
                            data=jpeg_bytes,
                            headers={'Content-Type': 'image/jpeg'},
                            timeout=5
                        )
                        if resp2.status_code == 200:
                            print(f"Enviado (convertido): {image_name}") # ÚNICO MENSAJE (FALLBACK)
                            return True
                        else:
                            return False
                    except requests.exceptions.RequestException:
                        return False
            return False
            
    except requests.exceptions.RequestException:
        return False

def main():
    server_url = "http://localhost:9090"
    
    if len(sys.argv) > 1:
        try:
            port = int(sys.argv[1])
            server_url = f"http://localhost:{port}"
        except ValueError:
            pass # Usar puerto por defecto
    
    images = get_images_from_folder()
    
    if not images:
        # No hay imágenes, no se puede hacer nada (sin mensaje)
        return
    
    # Verificar que el servidor esté disponible (silenciosamente)
    try:
        requests.get(server_url, timeout=5)
    except:
        # No se puede conectar (sin mensaje)
        pass
    
    try:
        while True:
            # Seleccionar imagen aleatoria de la carpeta
            selected_image = random.choice(images)
            
            # Cargar imagen desde archivo
            image_data = load_image_file(selected_image)
            
            if image_data:
                # Enviar al servidor (la función imprime si tiene éxito)
                send_image_to_server(server_url, image_data, selected_image.name)
            
            time.sleep(1)
            
    except KeyboardInterrupt:
        # Detenido por el usuario (sin mensaje)
        pass

if __name__ == "__main__":
    main()