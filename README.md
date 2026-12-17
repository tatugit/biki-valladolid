# BIKI Valladolid: análisis de la disponibilidad de bicicletas

BIKI es el servicio de bicicleta pública de Valladolid, con **104 estaciones** y bicicletas mecánicas y eléctricas. Este proyecto analiza su disponibilidad para detectar dónde y cuándo faltan bicis y proponer mejoras en la gestión del servicio. Aquí están los datos, el código, la base de datos, el cuadro de mando y la documentación, para que se pueda reproducir cada cifra.

- **Periodo:** del 14 de noviembre al 11 de diciembre de 2026 (28 días).
- **Datos:** 279.329 lecturas tomadas cada 15 minutos de la API abierta GBFS de BIKI (AUVASA), más la meteorología de Open-Meteo y el calendario de festivos y días lectivos.
- **Resultado:** un modelo en PostgreSQL y un cuadro de mando de seis hojas en Power BI que responde a cinco preguntas de negocio.

## Flujo de datos

La API de BIKI no guarda histórico, así que se construyó capturando el estado de las estaciones cada 15 minutos con una tarea programada en una lambda de Amazon.

```mermaid
flowchart LR
    A[API GBFS de BIKI] -->|cada 15 min| B[captura_station_status.py]
    B --> C[data/raw/]
    M[API de Open-Meteo] --> D
    C --> D[Notebooks 01 a 06]
    D --> E[data/processed/]
    E -->|notebook 07| F[(PostgreSQL<br/>Supabase)]
    F --> G[Power BI]
```

## Estructura del repositorio

```text
biki-valladolid/
├── data/
│   ├── raw/          ← station_information.csv y las 28 capturas diarias (no se modifican nunca)
│   └── processed/    ← las 5 tablas del modelo, limpias, en CSV
├── notebooks/        ← captura_station_status.py y los cuadernos 01 a 07, en orden
├── sql/              ← crear_tablas_biki.sql y comprobaciones_biki.sql
├── powerbi/          ← cuadro de mando (.pbix)
├── docs/             ← memoria, glosario, medidas DAX, capturas y PDF de las seis hojas
└── requirements.txt  ← pandas, numpy, requests, psycopg2-binary, jupyter
```

## Requisitos

- **Python 3.9 o superior** (se usó 3.13) y Jupyter.
- **PostgreSQL**: el proyecto usa Supabase.
- **Power BI Desktop** (Windows). Sin él, el PDF de `docs/` muestra las seis hojas.

## Cómo reproducirlo

Los cuadernos buscan los datos en `../data/`, así que hay que abrirlos desde `notebooks/`.

1. **Clonar e instalar:**
   ```bash
   git clone https://github.com/tatugit/biki-valladolid.git
   cd biki-valladolid
   pip install -r requirements.txt
   ```
2. **Capturar (opcional).** Las 28 capturas ya están en `data/raw/`. Para ampliar el histórico, ejecuta `python notebooks/captura_station_status.py` desde la raíz cada 15 minutos (Amazon, `cron` o el Programador de tareas). Añade las filas al CSV del día sin borrar las anteriores.
3. **Revisar y transformar.** Ejecuta los cuadernos en orden:
   - `01_exploracion_etl`: explora la API (opcional, consulta en directo).
   - `01b_control_capturas`: checklist de calidad de las capturas. Solo lee.
   - `02_limpieza_transformacion`: crea `fact_disponibilidad` y `dim_estaciones`.
   - `03_dim_fechas` y `04_dim_horas`: calendario de 2026 y franjas horarias.
   - `05_fact_meteorologia`: descarga la meteorología (necesita internet).
   - `06_modelado_datos`: valida claves, relaciones, nulos e indicadores. Solo lee.
4. **Crear la base de datos.** Ejecuta `sql/crear_tablas_biki.sql` en Supabase o en cualquier PostgreSQL. Crea el esquema `biki_valladolid` y se puede repetir sin borrar datos.
5. **Cargar los datos.** En `07_carga_postgresql`, copia `.env.example` como `.env` en la raíz y rellena tus datos de conexión (`SUPABASE_HOST`, `SUPABASE_USER`, `SUPABASE_PASSWORD`). El archivo `.env` no se sube al repositorio. Si falta alguna variable, el cuaderno la pide por pantalla. Al repetir la carga solo se añaden las filas nuevas.
6. **Abrir el cuadro de mando.** Abre el `.pbix` de `powerbi/` y, en *Transformar datos → Configuración de origen de datos*, apunta a tu base de datos y pulsa **Actualizar**. Para que se vea el mapa de la hoja 5, activa *Archivo → Opciones y configuración → Opciones → Seguridad → Usar elementos visuales de mapa y mapa de relleno* y reinicia Power BI.
7. **Comprobar las cifras.** Ejecuta `sql/comprobaciones_biki.sql`. Cada consulta dice con qué tarjeta o gráfico debe coincidir.

Con los mismos archivos de `data/raw/` se obtienen las mismas 279.329 lecturas y las mismas cifras de la memoria.

## Modelo de datos

Tres dimensiones y dos tablas de hechos en estrella. La meteorología se une a través de la disponibilidad por la hora (`fecha_hora_id`), para evitar relaciones dobles en Power BI.

```mermaid
erDiagram
    dim_estaciones ||--o{ fact_disponibilidad : estacion_id
    dim_fechas ||--o{ fact_disponibilidad : fecha_id
    dim_horas ||--o{ fact_disponibilidad : hora_id
    fact_meteorologia ||--o{ fact_disponibilidad : fecha_hora_id
```

## Resultados clave

- **Faltan eléctricas, no bicis.** Casi nunca hay una estación vacía (0,4 %), pero en una de cada seis lecturas no hay ninguna eléctrica. Son el 38 % de la flota y salen en 3 de cada 4 retiradas.
- **Por la noche faltan en toda la ciudad; siempre, solo en 5 estaciones.** A las 20:00 y 21:00 casi una de cada cinco estaciones se queda sin eléctricas.
- **Con lluvia y en fines de semana y festivos se retira menos**, sobre todo en mecánicas. El efecto del frío no se puede medir con estos datos.

El detalle y el plan de acción están en la [memoria](docs/memoria_BIKI.pdf), capítulo 10.

## Limitaciones

- **Cuatro semanas de otoño**, con grupos pequeños: 2 festivos del mismo puente, un solo laborable no lectivo y lluvia solo en 12 días.
- **Las retiradas son estimadas** a partir de la variación de bicis cada 15 minutos, no son viajes reales.
- **Los umbrales son criterios propios** y las explicaciones sobre barrios y usos son hipótesis sin comprobar.

El detalle está en la [memoria](docs/memoria_BIKI.pdf), apartado 10.9.

## Autoría y licencia

**Autora:** Asun Díaz García · Bootcamp en Analisis de datos Unicorn Academy_Edición 14.0 · diciembre de 2026

**Datos:** API abierta GBFS de BIKI Valladolid (AUVASA), sin información personal de los usuarios, y [Open-Meteo](https://open-meteo.com/) (CC BY 4.0).
