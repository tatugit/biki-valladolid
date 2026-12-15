-- =====================================================================================
-- PROYECTO BIKI VALLADOLID: DISPONIBILIDAD DEL SISTEMA PÚBLICO DE BICICLETAS
-- Script de creación del esquema y de las tablas de la base de datos
-- =====================================================================================
--
-- QUÉ HACE ESTE SCRIPT
--   Crea, en una base de datos PostgreSQL (el proyecto usa Supabase), el esquema
--   "biki_valladolid" con las cinco tablas del modelo de datos, sus claves primarias,
--   sus claves foráneas, las restricciones CHECK de los indicadores y un índice. Es la única
--   definición de las tablas: el notebook de carga no las crea. No contiene datos ni contraseñas.
--
-- CÓMO EJECUTARLO
--   1. Crear un proyecto en Supabase (o disponer de cualquier PostgreSQL).
--   2. Abrir el SQL Editor, pegar este script completo y pulsar "Run".
--   3. Después, cargar los datos con el notebook 07_carga_postgresql.ipynb, que lee los
--      CSV ya limpios y los inserta en estas tablas. Las tablas de dimensiones se cargan
--      primero y las de hechos después, porque las de hechos dependen de ellas.
--   El script se puede ejecutar varias veces sin riesgo: si algo ya existe, lo omite
--   y no borra ni modifica datos.
--
-- MODELO DE DATOS (esquema en estrella)
--
--      dim_estaciones          dim_fechas            dim_horas
--      (una fila por           (una fila por         (una fila por
--       estación)               día)                  hora del día)
--            \                      |                    /
--             \                     |                   /
--              +------------ fact_disponibilidad -------+
--                       (una fila por estación y captura)
--                                   :
--                                   :  se relaciona por fecha_hora_id
--                                   :  (solo en el modelo de Power BI)
--                            fact_meteorologia
--                            (una fila por hora)
--
--   - Las tablas "dim_" (dimensiones) describen las estaciones, los días y las horas.
--   - Las tablas "fact_" (hechos) guardan las mediciones: la disponibilidad de bicis
--     de cada estación cada 15 minutos y la meteorología de cada hora.
--   - fact_disponibilidad apunta a las tres dimensiones mediante claves foráneas.
--     fact_meteorologia NO tiene clave foránea: se une a fact_disponibilidad por
--     fecha_hora_id en el modelo de Power BI, no en la base de datos.
--
-- CONVENCIONES
--   - Nombres de tablas y columnas en español, en minúsculas y con guiones bajos.
--   - Las marcas "es_..." y similares son indicadores: 1 = sí, 0 = no. Una restricción
--     CHECK impide guardar cualquier otro valor; minuto_captura solo admite 0, 15, 30 o 45.
--   - FIT = bicis mecánicas. EFIT = bicis eléctricas.
--   - Las columnas derivadas (indicadores, tramos, variaciones entre capturas) se
--     calculan en Python durante la limpieza; Power BI solo define medidas sobre ellas.
-- =====================================================================================

CREATE SCHEMA IF NOT EXISTS biki_valladolid;


-- -------------------------------------------------------------------------------------
-- TABLA 1: dim_estaciones
-- Una fila por estación del sistema BIKI. Clave primaria: estacion_id.
-- -------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS biki_valladolid.dim_estaciones (
    estacion_id            integer           NOT NULL,  -- identificador de la estación en la fuente de datos
    nombre_estacion        text              NOT NULL,  -- nombre de la estación, ya normalizado
    latitud                double precision  NOT NULL,  -- coordenada geográfica (grados decimales)
    longitud               double precision  NOT NULL,  -- coordenada geográfica (grados decimales)
    direccion              text              NOT NULL,  -- dirección postal de la estación
    codigo_postal          text,                        -- código postal; puede faltar en la fuente
    capacidad              integer           NOT NULL,  -- número de anclajes de la estación
    grupo_id               integer           NOT NULL,  -- identificador del grupo de la estación en la fuente de datos
    zona_geografica        text              NOT NULL,  -- agrupación de estaciones por barrio, para el análisis por zonas
    tramo_capacidad        text,                        -- grupo de estaciones por tamaño (calculado en Python)
    tramo_capacidad_orden  smallint,                    -- orden de los tramos de menor a mayor tamaño
    PRIMARY KEY (estacion_id)
);

COMMENT ON TABLE biki_valladolid.dim_estaciones IS
    'Dimensión de estaciones: una fila por estación, con ubicación, capacidad, zona y tramo de capacidad.';


-- -------------------------------------------------------------------------------------
-- TABLA 2: dim_fechas
-- Calendario: una fila por día. Clave primaria: fecha_id (formato AAAAMMDD).
-- Incluye festivos y el calendario lectivo de la Universidad de Valladolid (UVA),
-- porque los estudiantes universitarios son usuarios habituales del servicio.
-- -------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS biki_valladolid.dim_fechas (
    fecha_id           integer   NOT NULL,  -- identificador del día en formato AAAAMMDD
    fecha              date      NOT NULL,  -- fecha del día
    dia_mes            smallint  NOT NULL,  -- día del mes
    numero_dia_semana  smallint  NOT NULL,  -- número del día de la semana (sirve para ordenar)
    dia_semana         text      NOT NULL,  -- nombre del día de la semana
    mes                smallint  NOT NULL,  -- número del mes
    nombre_mes         text      NOT NULL,  -- nombre del mes
    trimestre          smallint  NOT NULL,  -- trimestre del año
    anio               smallint  NOT NULL,  -- año
    es_fin_semana      smallint  NOT NULL CHECK (es_fin_semana IN (0, 1)),  -- 1 = sábado o domingo; 0 = no
    es_festivo         smallint  NOT NULL CHECK (es_festivo IN (0, 1)),  -- 1 = festivo; 0 = no
    nombre_festivo     text      NOT NULL,  -- nombre del festivo, si lo es
    tipo_festivo       text      NOT NULL,  -- ámbito del festivo, si lo es
    es_lectivo         smallint  NOT NULL CHECK (es_lectivo IN (0, 1)),  -- 1 = día laborable con clase según el calendario de la UVA; 0 = resto
    tipo_dia           text      NOT NULL,  -- clasificación en cinco categorías (laborable lectivo, laborable no
                                            -- lectivo, fin de semana, festivo y festivo en fin de semana)
    PRIMARY KEY (fecha_id)
);

COMMENT ON TABLE biki_valladolid.dim_fechas IS
    'Dimensión de fechas: calendario con festivos y calendario lectivo de la UVA.';


-- -------------------------------------------------------------------------------------
-- TABLA 3: dim_horas
-- Las 24 horas del día y la franja horaria a la que pertenece cada una.
-- Clave primaria: hora_id (de 0 a 23).
-- -------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS biki_valladolid.dim_horas (
    hora_id         smallint  NOT NULL,  -- hora del día, de 0 a 23 (hora local)
    hora            text      NOT NULL,  -- la misma hora en formato HH:00
    franja_horaria  text      NOT NULL,  -- tramo del día: madrugada, mañana temprana, mañana, mediodía, tarde o noche
    orden_franja    smallint  NOT NULL,  -- orden de las franjas a lo largo del día (sirve para ordenar)
    PRIMARY KEY (hora_id)
);

COMMENT ON TABLE biki_valladolid.dim_horas IS
    'Dimensión de horas: las 24 horas del día agrupadas en seis franjas horarias.';


-- -------------------------------------------------------------------------------------
-- TABLA 4: fact_disponibilidad
-- Tabla principal. Una fila por estación y captura: el estado de cada estación cada
-- 15 minutos. Clave primaria: estacion_id + fecha_id + hora_id + minuto_captura.
-- -------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS biki_valladolid.fact_disponibilidad (
    -- Claves y momento de la captura
    estacion_id                        integer   NOT NULL,  -- estación (clave foránea a dim_estaciones)
    fecha_id                           integer   NOT NULL,  -- día (clave foránea a dim_fechas)
    hora_id                            smallint  NOT NULL,  -- hora del día (clave foránea a dim_horas)
    fecha_hora_id                      bigint    NOT NULL,  -- fecha y hora en formato AAAAMMDDHH; une con fact_meteorologia
    minuto_captura                     smallint  NOT NULL CHECK (minuto_captura IN (0, 15, 30, 45)),  -- minuto de la hora en que se hizo la captura
    fecha_hora_captura                 timestamp NOT NULL,  -- fecha y hora local reales de la captura (sin zona horaria)

    -- Estado de la estación en esa captura
    bicis_disponibles                  smallint  NOT NULL,  -- bicis disponibles en total
    bicis_averiadas                    smallint  NOT NULL,  -- bicis marcadas como averiadas
    bicis_fit                          smallint  NOT NULL,  -- bicis mecánicas disponibles
    bicis_efit                         smallint  NOT NULL,  -- bicis eléctricas disponibles
    anclajes_disponibles               smallint  NOT NULL,  -- anclajes libres, donde se puede devolver una bici
    anclajes_averiados                 smallint  NOT NULL,  -- anclajes averiados

    -- Indicadores calculados en Python
    es_vacia                           smallint  NOT NULL CHECK (es_vacia IN (0, 1)),  -- 1 = no hay ninguna bici de ningún tipo; 0 = no
    es_llena                           smallint  NOT NULL CHECK (es_llena IN (0, 1)),  -- 1 = no queda ningún anclaje libre; 0 = no
    cambio_bicis                       smallint,            -- variación de bicis respecto a la captura anterior de la
                                                            -- misma estación; vacío en la primera captura y en los
                                                            -- intervalos irregulares
    cambio_bicis_fit                   smallint,            -- la misma variación, solo bicis mecánicas
    cambio_bicis_efit                  smallint,            -- la misma variación, solo bicis eléctricas
    intervalo_irregular                smallint  NOT NULL CHECK (intervalo_irregular IN (0, 1)),  -- 1 = el tiempo desde la captura anterior es anormalmente largo
    incoherencia_capacidad             smallint  NOT NULL CHECK (incoherencia_capacidad IN (0, 1)),  -- 1 = las cifras de bicis y anclajes no cuadran con la capacidad declarada
    incoherencia_tipos                 smallint  NOT NULL CHECK (incoherencia_tipos IN (0, 1)),  -- 1 = la suma de bicis por tipo no cuadra con las bicis disponibles
    sin_electricas_con_convencionales  smallint  NOT NULL CHECK (sin_electricas_con_convencionales IN (0, 1)),  -- 1 = sin bicis eléctricas pero con alguna mecánica

    PRIMARY KEY (estacion_id, fecha_id, hora_id, minuto_captura),
    FOREIGN KEY (estacion_id) REFERENCES biki_valladolid.dim_estaciones (estacion_id),
    FOREIGN KEY (fecha_id)    REFERENCES biki_valladolid.dim_fechas (fecha_id),
    FOREIGN KEY (hora_id)     REFERENCES biki_valladolid.dim_horas (hora_id)
);

COMMENT ON TABLE biki_valladolid.fact_disponibilidad IS
    'Hechos de disponibilidad: una fila por estación y captura (cada 15 minutos), con bicis por tipo, anclajes e indicadores de calidad.';

-- Índice para acelerar la unión con fact_meteorologia por fecha y hora
CREATE INDEX IF NOT EXISTS idx_fact_disponibilidad_fecha_hora
    ON biki_valladolid.fact_disponibilidad (fecha_hora_id);


-- -------------------------------------------------------------------------------------
-- TABLA 5: fact_meteorologia
-- Meteorología horaria: una fila por hora. Clave primaria: fecha_hora_id.
-- No tiene clave foránea: se relaciona con fact_disponibilidad por fecha_hora_id
-- en el modelo de Power BI.
-- -------------------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS biki_valladolid.fact_meteorologia (
    fecha_hora_id                bigint            NOT NULL,  -- fecha y hora en formato AAAAMMDDHH
    fecha_hora                   timestamp         NOT NULL,  -- fecha y hora local (sin zona horaria)
    temperatura_c                double precision,            -- temperatura en grados Celsius
    lluvia_mm                    double precision,            -- precipitación de lluvia en milímetros
    nieve_cm                     double precision,            -- precipitación de nieve en centímetros
    viento_kmh                   double precision,            -- velocidad del viento en km/h
    intensidad_lluvia            text,                        -- categoría de intensidad de la lluvia
    orden_intensidad_lluvia      smallint,                    -- orden de las categorías de lluvia (sirve para ordenar)
    intensidad_nieve             text,                        -- categoría de intensidad de la nieve
    categoria_temperatura        text,                        -- categoría de temperatura (por ejemplo, frío si es inferior a 10 °C)
    orden_categoria_temperatura  smallint,                    -- orden de las categorías de temperatura (sirve para ordenar)
    fuerza_viento                text,                        -- categoría de fuerza del viento
    PRIMARY KEY (fecha_hora_id)
);

COMMENT ON TABLE biki_valladolid.fact_meteorologia IS
    'Hechos de meteorología: una fila por hora, con temperatura, lluvia, nieve, viento y sus categorías.';
