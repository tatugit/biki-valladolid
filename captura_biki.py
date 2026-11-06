
import requests
import pandas as pd
import json
from datetime import datetime
from zoneinfo import ZoneInfo
from pathlib import Path

# URL de la API BIKI
URL = (
    "https://valladolid.publicbikesystem.net/"
    "customer/gbfs/v2/es/station_status"
)

# Carpeta donde se guardarán las capturas
CARPETA = Path("data/raw")
CARPETA.mkdir(parents=True, exist_ok=True)

# Fecha y hora de la captura en Valladolid
captured_at = datetime.now(
    ZoneInfo("Europe/Madrid")
)

# Consulta a la API
response = requests.get(URL, timeout=30)
response.raise_for_status()

data = response.json()

# Extraer los registros de las estaciones
df = pd.json_normalize(
    data["data"]["stations"]
)

# Añadir nuestra marca temporal
df["captured_at"] = captured_at.isoformat()

# Conservar el contenido de las listas como JSON
for columna in [
    "vehicle_types_available",
    "vehicle_docks_available"
]:
    if columna in df.columns:
        df[columna] = df[columna].apply(
            lambda x: json.dumps(x, ensure_ascii=False)
            if isinstance(x, (list, dict))
            else x
        )

# Archivo correspondiente al día de captura
fecha = captured_at.strftime("%Y-%m-%d")

archivo = CARPETA / f"station_status_{fecha}.csv"

# Añadir los registros sin sobrescribir el histórico
df.to_csv(
    archivo,
    mode="a",
    header=not archivo.exists(),
    index=False,
    encoding="utf-8"
)

print(f"Captura realizada: {captured_at.isoformat()}")
print(f"Estaciones registradas: {len(df)}")
print(f"Total bicicletas disponibles: {df['num_bikes_available'].sum()}")
print(f"Archivo actualizado: {archivo}")
