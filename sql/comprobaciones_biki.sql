-- =====================================================================================
-- PROYECTO BIKI VALLADOLID
-- Comprobaciones en SQL realizadas durante la revisión del dashboard, por hoja
-- =====================================================================================
--
-- QUÉ ES ESTE ARCHIVO
--   Reúne las consultas SQL con las que se comprobó, directamente en la base de datos
--   (Supabase PostgreSQL), que los números del dashboard de Power BI y las definiciones
--   del glosario son correctos. Cada consulta indica a qué hoja del dashboard se refiere,
--   qué comprueba y cómo interpretar el resultado.
--
-- CÓMO USARLO
--   Abrir el SQL Editor de Supabase y ejecutar las consultas de una en una (se pueden
--   seleccionar y ejecutar por separado). Todas son de solo lectura: no modifican datos.
--   Las consultas usan el esquema "biki_valladolid", creado con crear_tablas_biki.sql.
--
-- SOBRE LOS RESULTADOS
--   Los valores concretos dependen de los datos cargados y cambian al ampliar la base de
--   datos, por eso aquí se explica qué debe cumplirse y no un resultado fijo. En cada
--   consulta se indica con qué elemento del dashboard o del glosario debe coincidir.
--
-- ÍNDICE
--   Modelo de datos (todas las hojas) ........ M1 a M3
--   Hoja 1: Visión general ................... 1.1 a 1.9
--   Hoja 2: Vacías y llenas .................. 2.1 a 2.4
--   Hoja 3: Mareas por zona .................. 3.1 a 3.5
--   Hoja 4: Capacidad y uso .................. 4.1 a 4.6
--   Hoja 5: Averías y desajustes ............. 5.1 a 5.6
--   Hoja 6: Meteo y calendario ............... 6.1 a 6.8
-- =====================================================================================


-- #####################################################################################
-- MODELO DE DATOS (afecta a todas las hojas)
-- #####################################################################################

-- -------------------------------------------------------------------------------------
-- M1. Estructura de las tablas
-- Qué comprueba: que las tablas tienen las columnas, tipos y nulos previstos.
-- Cómo interpretarlo: debe coincidir con lo definido en crear_tablas_biki.sql.
-- -------------------------------------------------------------------------------------
-- Lista todas las columnas de las tablas del esquema biki_valladolid con su tipo, si admiten nulos y su valor por defecto
SELECT table_name, ordinal_position, column_name, data_type, character_maximum_length,
       numeric_precision, numeric_scale, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'biki_valladolid'
ORDER BY table_name, ordinal_position
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- M2. Claves primarias y foráneas
-- Qué comprueba: que cada tabla tiene su clave primaria y que fact_disponibilidad apunta
-- a las tres dimensiones (estaciones, fechas y horas).
-- Cómo interpretarlo: debe haber una clave primaria por tabla y tres claves foráneas.
-- -------------------------------------------------------------------------------------
-- Lista las claves primarias, foráneas y restricciones de unicidad de las tablas del esquema biki_valladolid
SELECT tc.table_name, tc.constraint_type, tc.constraint_name, kcu.column_name,
       ccu.table_name AS tabla_referenciada, ccu.column_name AS columna_referenciada
FROM information_schema.table_constraints tc
JOIN information_schema.key_column_usage kcu
  ON tc.constraint_name = kcu.constraint_name AND tc.table_schema = kcu.table_schema
LEFT JOIN information_schema.constraint_column_usage ccu
  ON tc.constraint_name = ccu.constraint_name AND tc.table_schema = ccu.table_schema
  AND tc.constraint_type = 'FOREIGN KEY'
WHERE tc.table_schema = 'biki_valladolid'
ORDER BY tc.table_name, tc.constraint_type, tc.constraint_name, kcu.ordinal_position
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- M3. Índices
-- Qué comprueba: que existen los índices de las claves primarias y el de fecha_hora_id,
-- que acelera la unión entre disponibilidad y meteorología.
-- -------------------------------------------------------------------------------------
-- Lista los índices de las tablas del esquema biki_valladolid con su definición
SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'biki_valladolid'
ORDER BY tablename, indexname
LIMIT 1000;


-- #####################################################################################
-- HOJA 1: VISIÓN GENERAL
-- #####################################################################################

-- -------------------------------------------------------------------------------------
-- 1.1. Indicadores principales
-- Hoja 1, tarjetas superiores.
-- Qué comprueba: que las seis tarjetas (estaciones, bicis mecánicas y eléctricas medias,
-- porcentaje de lecturas sin cada tipo y total de lecturas) dan el mismo valor que la base.
-- Cómo interpretarlo: cada columna debe coincidir con su tarjeta, con los filtros del
-- dashboard en su valor por defecto ("Todas" y el periodo completo).
-- -------------------------------------------------------------------------------------
-- Calcula estaciones, bicis medias por tipo, porcentaje de lecturas sin cada tipo y total de lecturas
SELECT COUNT(DISTINCT estacion_id)                                              AS estaciones,
       ROUND(AVG(bicis_fit), 1)                                                 AS bicis_fit_medias,
       ROUND(AVG(bicis_efit), 1)                                                AS bicis_efit_medias,
       ROUND(100.0 * COUNT(*) FILTER (WHERE bicis_fit = 0) / COUNT(*), 1)       AS pct_lecturas_sin_fit,
       ROUND(100.0 * COUNT(*) FILTER (WHERE bicis_efit = 0) / COUNT(*), 1)      AS pct_lecturas_sin_efit,
       COUNT(*)                                                                 AS lecturas
FROM biki_valladolid.fact_disponibilidad;

-- -------------------------------------------------------------------------------------
-- 1.2. Ausencia de nulos en las columnas que usan los indicadores
-- Hoja 1 (y resto de hojas que usan estas columnas).
-- Qué comprueba: que no hay valores vacíos en las columnas de bicis y anclajes, porque
-- un nulo falsearía las medias y los porcentajes.
-- Cómo interpretarlo: las cinco columnas deben dar 0.
-- -------------------------------------------------------------------------------------
-- Cuenta los valores nulos en las columnas de bicis, anclajes y marcas de vacía y llena
SELECT COUNT(*) - COUNT(bicis_fit)            AS nulos_bicis_fit,
       COUNT(*) - COUNT(bicis_efit)           AS nulos_bicis_efit,
       COUNT(*) - COUNT(anclajes_disponibles) AS nulos_anclajes_disponibles,
       COUNT(*) - COUNT(es_vacia)             AS nulos_es_vacia,
       COUNT(*) - COUNT(es_llena)             AS nulos_es_llena
FROM biki_valladolid.fact_disponibilidad;

-- -------------------------------------------------------------------------------------
-- 1.3. Retiradas estimadas por tipo de bici
-- Hoja 1, gráfico "Cuánto se mueve BIKI".
-- Qué comprueba: que las retiradas estimadas (suma de las bajadas del número de bicis
-- entre capturas consecutivas) coinciden con las medidas Retiradas FIT, Retiradas EFIT y
-- Retiradas estimadas.
-- -------------------------------------------------------------------------------------
-- Suma las bajadas de bicis entre capturas consecutivas, por tipo y en total
SELECT -SUM(cambio_bicis_fit)  FILTER (WHERE cambio_bicis_fit  < 0) AS retiradas_fit,
       -SUM(cambio_bicis_efit) FILTER (WHERE cambio_bicis_efit < 0) AS retiradas_efit,
       -SUM(cambio_bicis_fit)  FILTER (WHERE cambio_bicis_fit  < 0)
       -SUM(cambio_bicis_efit) FILTER (WHERE cambio_bicis_efit < 0) AS retiradas_estimadas
FROM biki_valladolid.fact_disponibilidad;

-- -------------------------------------------------------------------------------------
-- 1.4. Balance entre bajadas y subidas
-- Hoja 1, justificación de usar las retiradas estimadas.
-- Qué comprueba: que las bajadas y las subidas de bicis de cada tipo son casi iguales,
-- como cabe esperar si las bicis que salen de las estaciones acaban volviendo.
-- Cómo interpretarlo: bajadas_fit debe ser casi igual a subidas_fit, y lo mismo con las
-- eléctricas. Una gran diferencia indicaría un problema en el cálculo del cambio de bicis.
-- -------------------------------------------------------------------------------------
-- Compara la suma de las bajadas con la suma de las subidas de bicis, por tipo
SELECT -SUM(cambio_bicis_fit)  FILTER (WHERE cambio_bicis_fit  < 0) AS bajadas_fit,
        SUM(cambio_bicis_fit)  FILTER (WHERE cambio_bicis_fit  > 0) AS subidas_fit,
       -SUM(cambio_bicis_efit) FILTER (WHERE cambio_bicis_efit < 0) AS bajadas_efit,
        SUM(cambio_bicis_efit) FILTER (WHERE cambio_bicis_efit > 0) AS subidas_efit
FROM biki_valladolid.fact_disponibilidad;

-- -------------------------------------------------------------------------------------
-- 1.5. Reparto de bicis disponibles frente a retiradas
-- Hoja 1, gráfico "Bicis disponibles frente a retiradas".
-- Qué comprueba: el peso de cada tipo de bici en las bicis disponibles y en las retiradas
-- estimadas, que son las dos barras del gráfico.
-- Cómo interpretarlo: los cuatro porcentajes deben coincidir con las dos barras (cada barra
-- suma 100 %). Si el peso de las eléctricas es mayor en las retiradas que en las bicis
-- disponibles, se usan más de lo que pesan en la flota.
-- -------------------------------------------------------------------------------------
-- Calcula el porcentaje de mecánicas y eléctricas sobre las bicis medias y sobre las retiradas estimadas
WITH base AS (
    SELECT AVG(bicis_fit)  AS fit_medias,
           AVG(bicis_efit) AS efit_medias,
           -SUM(cambio_bicis_fit)  FILTER (WHERE cambio_bicis_fit  < 0) AS retiradas_fit,
           -SUM(cambio_bicis_efit) FILTER (WHERE cambio_bicis_efit < 0) AS retiradas_efit
    FROM biki_valladolid.fact_disponibilidad
)
SELECT ROUND(100.0 * fit_medias  / (fit_medias + efit_medias), 1)           AS pct_fit_bicis_disponibles,
       ROUND(100.0 * efit_medias / (fit_medias + efit_medias), 1)           AS pct_efit_bicis_disponibles,
       ROUND(100.0 * retiradas_fit  / (retiradas_fit + retiradas_efit), 1)  AS pct_fit_retiradas,
       ROUND(100.0 * retiradas_efit / (retiradas_fit + retiradas_efit), 1)  AS pct_efit_retiradas
FROM base;

-- -------------------------------------------------------------------------------------
-- 1.6. Retiradas estimadas por día
-- Hoja 1, columnas apiladas del gráfico "Cuánto se mueve BIKI".
-- Qué comprueba: el total de retiradas de cada día, que es el número que aparece encima
-- de cada columna.
-- Cómo interpretarlo: cada fila debe coincidir con su columna, y la suma de todos los días
-- con el total de la consulta 1.3.
-- -------------------------------------------------------------------------------------
-- Suma las retiradas estimadas de cada día, por tipo y en total
SELECT f.fecha,
       -SUM(d.cambio_bicis_fit)  FILTER (WHERE d.cambio_bicis_fit  < 0) AS retiradas_fit,
       -SUM(d.cambio_bicis_efit) FILTER (WHERE d.cambio_bicis_efit < 0) AS retiradas_efit,
       -SUM(d.cambio_bicis_fit)  FILTER (WHERE d.cambio_bicis_fit  < 0)
       -SUM(d.cambio_bicis_efit) FILTER (WHERE d.cambio_bicis_efit < 0) AS retiradas_estimadas
FROM biki_valladolid.fact_disponibilidad d
JOIN biki_valladolid.dim_fechas f ON f.fecha_id = d.fecha_id
GROUP BY f.fecha
ORDER BY f.fecha
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 1.7. Franjas horarias
-- Hoja 1 (filtro y gráfico por franja; también hojas 2, 3 y 6) y glosario, término
-- "Franja horaria".
-- Qué comprueba: qué horas cubre cada una de las seis franjas.
-- Cómo interpretarlo: debe coincidir con las horas indicadas en el glosario.
-- -------------------------------------------------------------------------------------
-- Muestra todas las filas de dim_horas para ver qué horas cubre cada franja horaria
SELECT *
FROM biki_valladolid.dim_horas
ORDER BY 1
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 1.8. Tipos de día
-- Hoja 1 (filtro "Tipo de día", presente en todas las hojas) y glosario, términos
-- "Tipo de día", "Lectivo" y "Día no lectivo".
-- Qué comprueba: las categorías de tipo de día que existen en el calendario.
-- Cómo interpretarlo: deben ser las cinco del glosario (laborable lectivo, laborable no
-- lectivo, fin de semana, festivo y festivo en fin de semana).
-- -------------------------------------------------------------------------------------
-- Lista los valores de tipo_dia en dim_fechas y cuántos días tiene cada uno
SELECT tipo_dia, COUNT(*) AS dias
FROM biki_valladolid.dim_fechas
GROUP BY tipo_dia
ORDER BY tipo_dia
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 1.9. Qué tipos de día cuentan como lectivos
-- Hoja 1 (glosario, "Lectivo" y "Día no lectivo") y hoja 6 (factor "Día no lectivo").
-- Qué comprueba: con qué tipos de día la columna es_lectivo vale 0 o 1.
-- Cómo interpretarlo: es_lectivo debe valer 1 solo en "Laborable lectivo". Por tanto,
-- "día no lectivo" incluye fines de semana, festivos y vacaciones de la universidad.
-- -------------------------------------------------------------------------------------
-- Cuenta los días de cada tipo_dia según su valor de es_lectivo (0 = no lectivo, 1 = lectivo)
SELECT tipo_dia, es_lectivo, COUNT(*) AS dias
FROM biki_valladolid.dim_fechas
GROUP BY tipo_dia, es_lectivo
ORDER BY tipo_dia, es_lectivo
LIMIT 1000;


-- #####################################################################################
-- HOJA 2: VACÍAS Y LLENAS
-- #####################################################################################

-- -------------------------------------------------------------------------------------
-- 2.1. La marca es_vacia coincide con su definición
-- Hoja 2, tarjeta "Sin ninguna bici" y glosario ("Lectura sin ninguna bici").
-- Qué comprueba: que es_vacia vale 1 exactamente cuando no hay ninguna bici de ningún tipo.
-- Cómo interpretarlo: solo deben salir dos filas, (0, false) y (1, true). Si apareciera
-- una fila mezclada, la marca no coincidiría con la definición.
-- -------------------------------------------------------------------------------------
-- Comprueba que es_vacia coincide con la definición: ninguna bici mecánica ni eléctrica
SELECT es_vacia, (bicis_fit + bicis_efit = 0) AS sin_ninguna_bici, COUNT(*) AS lecturas
FROM biki_valladolid.fact_disponibilidad
GROUP BY es_vacia, (bicis_fit + bicis_efit = 0)
ORDER BY 1, 2
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 2.2. La marca es_llena coincide con su definición
-- Hoja 2, tarjeta "Sin anclajes" y glosario ("Lectura sin anclajes").
-- Qué comprueba: que es_llena vale 1 exactamente cuando no queda ningún anclaje libre.
-- Cómo interpretarlo: solo deben salir dos filas, (0, false) y (1, true).
-- -------------------------------------------------------------------------------------
-- Comprueba que es_llena coincide con la definición: ningún anclaje disponible
SELECT es_llena, (anclajes_disponibles = 0) AS sin_anclajes_libres, COUNT(*) AS lecturas
FROM biki_valladolid.fact_disponibilidad
GROUP BY es_llena, (anclajes_disponibles = 0)
ORDER BY 1, 2
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 2.3. Umbrales de estación crónica
-- Hoja 2, tarjetas "Estaciones crónicamente sin mecánicas / sin eléctricas" y glosario
-- ("Estación en situación crónica"); decisión metodológica de los umbrales.
-- Qué comprueba: cuántas estaciones superan cada porcentaje de lecturas sin bicis de cada
-- tipo, para ver si existe un corte natural y cómo cambia el número de estaciones crónicas
-- según el umbral.
-- Cómo interpretarlo: la fila 0,15 de mecánicas y la fila 0,25 de eléctricas deben dar el
-- número de las dos tarjetas. El número de estaciones baja de forma gradual, sin un salto
-- claro; por eso los umbrales son un criterio propio del proyecto y no un límite que
-- imponga la distribución de los datos.
-- -------------------------------------------------------------------------------------
-- Cuenta cuántas estaciones tienen al menos cada porcentaje de lecturas sin mecánicas y sin eléctricas
WITH por_estacion AS (
  SELECT estacion_id,
         AVG((bicis_fit = 0)::int) AS pct_sin_fit,
         AVG((bicis_efit = 0)::int) AS pct_sin_efit
  FROM biki_valladolid.fact_disponibilidad
  GROUP BY estacion_id
)
SELECT umbral,
       COUNT(*) FILTER (WHERE pct_sin_fit >= umbral) AS estaciones_sin_fit,
       COUNT(*) FILTER (WHERE pct_sin_efit >= umbral) AS estaciones_sin_efit
FROM por_estacion
CROSS JOIN (VALUES (0.05), (0.10), (0.15), (0.20), (0.25), (0.30), (0.40)) AS u(umbral)
GROUP BY umbral
ORDER BY umbral
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 2.4. Calidad de los nombres de estación
-- Hoja 2, gráfico "Estaciones más vacías, por tipo" (los nombres se ven en esa lista, y
-- también en las tablas y tooltips de otras hojas).
-- Qué comprueba: nombres en mayúsculas, en minúsculas, con espacios sobrantes o con
-- caracteres que no son letras, números, puntos ni espacios.
-- Cómo interpretarlo: tras la limpieza en Python no debe quedar ningún nombre en mayúsculas
-- ni con espacios sobrantes. Pueden quedar marcados por caracteres raros los nombres que
-- llevan coma y número (distinguen estaciones de una misma calle) o un guion, que se
-- dejaron a propósito.
-- -------------------------------------------------------------------------------------
-- Lista los nombres de estación y marca los que están en mayúsculas, en minúsculas, con espacios sobrantes o con caracteres que no son letras, números, puntos ni espacios
SELECT nombre_estacion,
       (nombre_estacion = UPPER(nombre_estacion)) AS en_mayusculas,
       (nombre_estacion = LOWER(nombre_estacion)) AS en_minusculas,
       (nombre_estacion <> TRIM(REGEXP_REPLACE(nombre_estacion, '\s+', ' ', 'g'))) AS espacios_sobrantes,
       (nombre_estacion ~ '[^[:alpha:][:digit:]. ]') AS caracteres_raros
FROM biki_valladolid.dim_estaciones
ORDER BY nombre_estacion
LIMIT 1000;


-- #####################################################################################
-- HOJA 3: MAREAS POR ZONA
-- #####################################################################################

-- -------------------------------------------------------------------------------------
-- 3.1. Indicadores máximos por zona
-- Hoja 3, las cuatro tarjetas superiores (más lecturas sin mecánicas, más lecturas sin
-- eléctricas, más bicis mecánicas por estación y más bicis eléctricas por estación).
-- Qué comprueba: el valor de cada indicador en cada zona y cuál es la zona con el máximo.
-- Cómo interpretarlo: la fila marcada como máximo en cada columna debe coincidir con la
-- zona y el valor de su tarjeta, con los filtros del dashboard en su valor por defecto.
-- -------------------------------------------------------------------------------------
-- Calcula por zona el porcentaje de lecturas sin cada tipo y las bicis medias por estación, y marca la zona con el máximo de cada indicador
WITH por_zona AS (
    SELECT e.zona_geografica,
           100.0 * COUNT(*) FILTER (WHERE d.bicis_fit  = 0) / COUNT(*) AS pct_sin_fit,
           100.0 * COUNT(*) FILTER (WHERE d.bicis_efit = 0) / COUNT(*) AS pct_sin_efit,
           AVG(d.bicis_fit)  AS bicis_fit_medias,
           AVG(d.bicis_efit) AS bicis_efit_medias
    FROM biki_valladolid.fact_disponibilidad d
    JOIN biki_valladolid.dim_estaciones e ON e.estacion_id = d.estacion_id
    GROUP BY e.zona_geografica
)
SELECT zona_geografica,
       ROUND(pct_sin_fit, 2)        AS pct_sin_fit,
       ROUND(pct_sin_efit, 2)       AS pct_sin_efit,
       ROUND(bicis_fit_medias, 1)   AS bicis_fit_medias,
       ROUND(bicis_efit_medias, 1)  AS bicis_efit_medias,
       (pct_sin_fit      = MAX(pct_sin_fit)      OVER ()) AS maximo_sin_fit,
       (pct_sin_efit     = MAX(pct_sin_efit)     OVER ()) AS maximo_sin_efit,
       (bicis_fit_medias  = MAX(bicis_fit_medias)  OVER ()) AS maximo_bicis_fit,
       (bicis_efit_medias = MAX(bicis_efit_medias) OVER ()) AS maximo_bicis_efit
FROM por_zona
ORDER BY zona_geografica
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 3.2. La marea del día por zona
-- Hoja 3, gráfico "La marea del día, por tipo y zona" (un panel por zona).
-- Qué comprueba: para cada zona y hora del día, las bicis medias por estación de cada tipo
-- (las dos líneas) y las retiradas estimadas medias por día (las barras grises).
-- Cómo interpretarlo: los valores de una zona deben coincidir con los de su panel. Las
-- retiradas medias por día se calculan dividiendo las retiradas de esa hora entre los días
-- con datos, no entre el número de lecturas.
-- -------------------------------------------------------------------------------------
-- Calcula por zona y hora del día las bicis medias por tipo y las retiradas estimadas medias por día
SELECT e.zona_geografica,
       d.hora_id,
       ROUND(AVG(d.bicis_fit), 2)  AS bicis_fit_medias,
       ROUND(AVG(d.bicis_efit), 2) AS bicis_efit_medias,
       ROUND(( COALESCE(-SUM(d.cambio_bicis_fit)  FILTER (WHERE d.cambio_bicis_fit  < 0), 0)
             + COALESCE(-SUM(d.cambio_bicis_efit) FILTER (WHERE d.cambio_bicis_efit < 0), 0) )::numeric
             / COUNT(DISTINCT d.fecha_id), 1) AS retiradas_estimadas_medias_por_dia
FROM biki_valladolid.fact_disponibilidad d
JOIN biki_valladolid.dim_estaciones e ON e.estacion_id = d.estacion_id
GROUP BY e.zona_geografica, d.hora_id
ORDER BY e.zona_geografica, d.hora_id
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 3.3. Saldo medio diario por zona y franja horaria
-- Hoja 3, matriz "Dónde reequilibrar".
-- Qué comprueba: el saldo neto de bicis (suma de las variaciones entre capturas
-- consecutivas) dividido entre los días con datos y redondeado a bicis enteras, para cada
-- zona y franja, sin distinguir tipo.
-- Cómo interpretarlo: cada celda de la matriz debe coincidir con su fila. Un valor
-- positivo indica que la zona gana bicis en esa franja y uno negativo, que las pierde.
-- -------------------------------------------------------------------------------------
-- Calcula el saldo neto medio diario de bicis por zona y franja horaria, redondeado a bicis enteras
SELECT e.zona_geografica,
       h.franja_horaria,
       ROUND(SUM(d.cambio_bicis)::numeric / COUNT(DISTINCT d.fecha_id), 0) AS saldo_medio_diario
FROM biki_valladolid.fact_disponibilidad d
JOIN biki_valladolid.dim_estaciones e ON e.estacion_id = d.estacion_id
JOIN biki_valladolid.dim_horas h ON h.hora_id = d.hora_id
GROUP BY e.zona_geografica, h.franja_horaria, h.orden_franja
ORDER BY e.zona_geografica, h.orden_franja
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 3.4. Las zonas se compensan entre sí
-- Hoja 3, matriz "Dónde reequilibrar".
-- Qué comprueba: que el saldo de toda la red es casi cero, porque las bicis que una zona
-- pierde las gana otra. Es la comprobación equivalente a la 1.4, aplicada al saldo total.
-- Cómo interpretarlo: el saldo de la red debe ser una fracción muy pequeña de las bajadas.
-- Si fuera grande, las celdas de la matriz no serían fiables.
-- -------------------------------------------------------------------------------------
-- Compara el saldo neto de toda la red con las bajadas y las subidas de bicis
SELECT SUM(cambio_bicis)                                        AS saldo_neto_red,
       -SUM(cambio_bicis) FILTER (WHERE cambio_bicis < 0)       AS bajadas,
       SUM(cambio_bicis) FILTER (WHERE cambio_bicis > 0)        AS subidas,
       ROUND(100.0 * ABS(SUM(cambio_bicis))
             / NULLIF(-SUM(cambio_bicis) FILTER (WHERE cambio_bicis < 0), 0), 2) AS saldo_sobre_bajadas_pct
FROM biki_valladolid.fact_disponibilidad;

-- -------------------------------------------------------------------------------------
-- 3.5. El cambio de bicis total frente a la suma por tipo
-- Hoja 3, matriz "Dónde reequilibrar" (usa cambio_bicis) y marea del día (usa los
-- cambios por tipo).
-- Qué comprueba: si el cambio de bicis total de cada lectura coincide con la suma de los
-- cambios de mecánicas y eléctricas. Importa porque la matriz se calcula con el total y
-- las retiradas con los dos tipos por separado.
-- Cómo interpretarlo: debe haber pocas o ninguna diferencia. Las que existan deberían
-- concentrarse en lecturas con incoherencia_tipos (la suma de bicis por tipo no cuadra
-- con las bicis disponibles) y es lo que hay que comprobar en la columna de la derecha.
-- -------------------------------------------------------------------------------------
-- Cuenta las lecturas en las que cambio_bicis no coincide con la suma de los cambios por tipo, separadas por incoherencia_tipos
SELECT incoherencia_tipos,
       COUNT(*) AS lecturas_con_cambio,
       COUNT(*) FILTER (WHERE cambio_bicis <> cambio_bicis_fit + cambio_bicis_efit) AS lecturas_con_diferencia
FROM biki_valladolid.fact_disponibilidad
WHERE cambio_bicis IS NOT NULL
GROUP BY incoherencia_tipos
ORDER BY incoherencia_tipos
LIMIT 1000;


-- #####################################################################################
-- HOJA 4: CAPACIDAD Y USO
-- #####################################################################################

-- -------------------------------------------------------------------------------------
-- 4.1. Indicadores de capacidad y ocupación
-- Hoja 4, tarjetas "Anclajes en total", "Ocupación mecánicas", "Ocupación eléctricas" y
-- "Cap. incoherente".
-- Qué comprueba: el total de anclajes de la red, la ocupación de cada tipo de bici (bicis
-- entre anclajes, sumando todas las lecturas) y el porcentaje de lecturas cuya capacidad
-- es incoherente.
-- Cómo interpretarlo: cada columna debe coincidir con su tarjeta, con los filtros del
-- dashboard en su valor por defecto. La ocupación total es la suma de las dos ocupaciones,
-- porque comparten denominador.
-- -------------------------------------------------------------------------------------
-- Calcula el total de anclajes, la ocupación de mecánicas y de eléctricas y el porcentaje de lecturas con capacidad incoherente
SELECT (SELECT SUM(capacidad) FROM biki_valladolid.dim_estaciones)           AS anclajes_en_total,
       ROUND(100.0 * SUM(d.bicis_fit)  / SUM(e.capacidad), 2)                AS ocupacion_fit_pct,
       ROUND(100.0 * SUM(d.bicis_efit) / SUM(e.capacidad), 2)                AS ocupacion_efit_pct,
       ROUND(100.0 * AVG(d.incoherencia_capacidad), 2)                       AS pct_incoherencia_capacidad
FROM biki_valladolid.fact_disponibilidad d
JOIN biki_valladolid.dim_estaciones e ON e.estacion_id = d.estacion_id;

-- -------------------------------------------------------------------------------------
-- 4.2. Tramos de capacidad
-- Hoja 4, gráficos "Reparto de anclajes y de uso" y "Ocupación por tamaño y tipo", y
-- glosario, término "Tramo de capacidad".
-- Qué comprueba: el rango de capacidades que contiene cada tramo y cuántas estaciones tiene.
-- Cómo interpretarlo: los tramos no deben solaparse y deben coincidir con los del glosario
-- (hasta 12, de 13 a 16, de 17 a 20, de 21 a 24 y 25 o más anclajes).
-- -------------------------------------------------------------------------------------
-- Muestra, para cada tramo de capacidad, la capacidad mínima y máxima de sus estaciones y cuántas estaciones tiene
SELECT tramo_capacidad_orden,
       tramo_capacidad,
       MIN(capacidad) AS capacidad_minima,
       MAX(capacidad) AS capacidad_maxima,
       COUNT(*)       AS estaciones
FROM biki_valladolid.dim_estaciones
GROUP BY tramo_capacidad_orden, tramo_capacidad
ORDER BY tramo_capacidad_orden
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 4.3. Estaciones infrautilizadas y poco llenas pero muy usadas
-- Hoja 4, tarjeta "Infrautilizadas", gráfico de dispersión "Ocupación según la capacidad"
-- y glosario ("Estación infrautilizada" y "Estación poco llena pero muy usada").
-- Qué comprueba: reproduce la definición. Lista las estaciones de 23 anclajes o más con
-- ocupación inferior al 30 % y las clasifica según su uso (retiradas estimadas por anclaje
-- y día) respecto a la mediana de uso de toda la red.
-- Cómo interpretarlo: las filas "Infrautilizada" deben coincidir en número con la tarjeta y
-- con los puntos oscuros de la dispersión, y las "Poco llena y muy usada" con los puntos
-- marrones. La capacidad y la ocupación de cada fila deben coincidir con la posición de su
-- punto. Una estación con uso muy cercano a la mediana puede cambiar de categoría al
-- ampliar los datos.
-- -------------------------------------------------------------------------------------
-- Lista las estaciones de 23 anclajes o más con ocupación inferior al 30 % y marca si su uso está por debajo de la mediana de la red (infrautilizada) o no
WITH por_estacion AS (
    SELECT e.estacion_id,
           e.nombre_estacion,
           e.capacidad,
           SUM(d.bicis_fit + d.bicis_efit)::numeric / (COUNT(*) * e.capacidad) AS ocupacion,
           ( COALESCE(-SUM(d.cambio_bicis_fit)  FILTER (WHERE d.cambio_bicis_fit  < 0), 0)
           + COALESCE(-SUM(d.cambio_bicis_efit) FILTER (WHERE d.cambio_bicis_efit < 0), 0) )::numeric
             / COUNT(DISTINCT d.fecha_id) / e.capacidad AS uso
    FROM biki_valladolid.fact_disponibilidad d
    JOIN biki_valladolid.dim_estaciones e ON e.estacion_id = d.estacion_id
    GROUP BY e.estacion_id, e.nombre_estacion, e.capacidad
),
mediana AS (
    SELECT (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY uso))::numeric AS mediana_uso
    FROM por_estacion
)
SELECT p.nombre_estacion,
       p.capacidad,
       ROUND(100 * p.ocupacion, 1) AS ocupacion_pct,
       ROUND(p.uso, 3)             AS uso,
       ROUND(m.mediana_uso, 3)     AS mediana_uso,
       CASE WHEN p.uso < m.mediana_uso THEN 'Infrautilizada'
            ELSE 'Poco llena y muy usada' END AS categoria
FROM por_estacion p
CROSS JOIN mediana m
WHERE p.capacidad >= 23
  AND p.ocupacion < 0.30
ORDER BY categoria, p.ocupacion
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 4.4. Sensibilidad de los umbrales de infrautilizada
-- Hoja 4, decisión metodológica de los umbrales (23 anclajes y 30 % de ocupación).
-- Qué comprueba: cuántas estaciones saldrían infrautilizadas y poco llenas pero muy usadas
-- con distintas capacidades mínimas y ocupaciones máximas.
-- Cómo interpretarlo: el resultado es estable cuando se cambia la capacidad mínima en torno
-- a 23 (no hay estaciones de 21 o 22 anclajes que alteren el indicador), pero el número
-- de estaciones crece de forma gradual al subir el umbral de ocupación, sin un corte
-- natural. Por eso el umbral de ocupación es un criterio propio del proyecto y el número
-- de estaciones infrautilizadas depende de él.
-- -------------------------------------------------------------------------------------
-- Cuenta cuántas estaciones serían infrautilizadas y poco llenas pero muy usadas con distintas capacidades mínimas y ocupaciones máximas
WITH por_estacion AS (
    SELECT e.estacion_id,
           e.capacidad,
           SUM(d.bicis_fit + d.bicis_efit)::numeric / (COUNT(*) * e.capacidad) AS ocupacion,
           ( COALESCE(-SUM(d.cambio_bicis_fit)  FILTER (WHERE d.cambio_bicis_fit  < 0), 0)
           + COALESCE(-SUM(d.cambio_bicis_efit) FILTER (WHERE d.cambio_bicis_efit < 0), 0) )::numeric
             / COUNT(DISTINCT d.fecha_id) / e.capacidad AS uso
    FROM biki_valladolid.fact_disponibilidad d
    JOIN biki_valladolid.dim_estaciones e ON e.estacion_id = d.estacion_id
    GROUP BY e.estacion_id, e.capacidad
),
mediana AS (
    SELECT (PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY uso))::numeric AS mediana_uso
    FROM por_estacion
),
capacidades AS (SELECT UNNEST(ARRAY[17, 21, 23, 25]) AS capacidad_minima),
ocupaciones AS (SELECT UNNEST(ARRAY[0.25, 0.30, 0.35, 0.40]) AS ocupacion_maxima)
SELECT c.capacidad_minima,
       o.ocupacion_maxima,
       COUNT(*) FILTER (WHERE p.uso <  m.mediana_uso) AS infrautilizadas,
       COUNT(*) FILTER (WHERE p.uso >= m.mediana_uso) AS poco_llenas_muy_usadas
FROM por_estacion p
CROSS JOIN mediana m
CROSS JOIN capacidades c
CROSS JOIN ocupaciones o
WHERE p.capacidad >= c.capacidad_minima
  AND p.ocupacion < o.ocupacion_maxima
GROUP BY c.capacidad_minima, o.ocupacion_maxima
ORDER BY c.capacidad_minima, o.ocupacion_maxima
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 4.5. Reparto de anclajes y de uso por tramo
-- Hoja 4, gráfico "Reparto de anclajes y de uso" (con el selector de tipo de bici) y
-- glosario ("% de anclajes del tramo", "% de retiradas del tramo" y "Correspondencia
-- entre capacidad y uso").
-- Qué comprueba: para cada tramo, el porcentaje de anclajes de la red y el porcentaje de
-- retiradas estimadas que recibe, con las dos clases de bici juntas, solo con las
-- mecánicas y solo con las eléctricas (las tres opciones del selector).
-- Cómo interpretarlo: la columna de anclajes debe coincidir con las barras oscuras y cada
-- columna de retiradas con las barras claras según el botón elegido. Cada columna suma
-- 100 %. Si la diferencia entre anclajes y retiradas de un tramo es de 3 puntos
-- porcentuales o menos, la capacidad se corresponde con el uso.
-- -------------------------------------------------------------------------------------
-- Calcula por tramo el porcentaje de anclajes de la red y el porcentaje de retiradas estimadas, con las dos clases de bici, solo mecánicas y solo eléctricas
WITH anclajes AS (
    SELECT tramo_capacidad, tramo_capacidad_orden, SUM(capacidad) AS anclajes
    FROM biki_valladolid.dim_estaciones
    GROUP BY tramo_capacidad, tramo_capacidad_orden
),
retiradas AS (
    SELECT e.tramo_capacidad,
           COALESCE(-SUM(d.cambio_bicis_fit)  FILTER (WHERE d.cambio_bicis_fit  < 0), 0) AS retiradas_fit,
           COALESCE(-SUM(d.cambio_bicis_efit) FILTER (WHERE d.cambio_bicis_efit < 0), 0) AS retiradas_efit
    FROM biki_valladolid.fact_disponibilidad d
    JOIN biki_valladolid.dim_estaciones e ON e.estacion_id = d.estacion_id
    GROUP BY e.tramo_capacidad
)
SELECT a.tramo_capacidad,
       ROUND(100.0 * a.anclajes / SUM(a.anclajes) OVER (), 1) AS pct_anclajes,
       ROUND(100.0 * (r.retiradas_fit + r.retiradas_efit)
             / SUM(r.retiradas_fit + r.retiradas_efit) OVER (), 1) AS pct_retiradas_las_dos,
       ROUND(100.0 * r.retiradas_fit  / SUM(r.retiradas_fit)  OVER (), 1) AS pct_retiradas_mecanicas,
       ROUND(100.0 * r.retiradas_efit / SUM(r.retiradas_efit) OVER (), 1) AS pct_retiradas_electricas
FROM anclajes a
JOIN retiradas r ON r.tramo_capacidad = a.tramo_capacidad
ORDER BY a.tramo_capacidad_orden
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 4.6. Ocupación por tramo y tipo de bici
-- Hoja 4, gráfico "Ocupación por tamaño y tipo" (columnas apiladas).
-- Qué comprueba: la ocupación de mecánicas y de eléctricas en cada tramo de capacidad
-- (bicis entre anclajes, sumando todas las lecturas).
-- Cómo interpretarlo: cada fila debe coincidir con su columna. La altura total de la
-- columna es la ocupación total, suma de las dos.
-- -------------------------------------------------------------------------------------
-- Calcula la ocupación de mecánicas, de eléctricas y total para cada tramo de capacidad
SELECT e.tramo_capacidad,
       ROUND(100.0 * SUM(d.bicis_fit)  / SUM(e.capacidad), 1)                   AS ocupacion_fit_pct,
       ROUND(100.0 * SUM(d.bicis_efit) / SUM(e.capacidad), 1)                   AS ocupacion_efit_pct,
       ROUND(100.0 * (SUM(d.bicis_fit) + SUM(d.bicis_efit)) / SUM(e.capacidad), 1) AS ocupacion_total_pct
FROM biki_valladolid.fact_disponibilidad d
JOIN biki_valladolid.dim_estaciones e ON e.estacion_id = d.estacion_id
GROUP BY e.tramo_capacidad, e.tramo_capacidad_orden
ORDER BY e.tramo_capacidad_orden
LIMIT 1000;


-- #####################################################################################
-- HOJA 5: AVERÍAS Y DESAJUSTES
-- #####################################################################################

-- -------------------------------------------------------------------------------------
-- 5.1. Tarjetas de bicis averiadas y desajuste entre tipos
-- Hoja 5, tarjetas "% bicis averiadas" y "Desajuste entre tipos" y glosario ("% de bicis
-- averiadas" y "Desajuste entre tipos").
-- Qué comprueba: el porcentaje de bicis averiadas sobre el total de bicis (averiadas más
-- disponibles) y el porcentaje de lecturas con desajuste (sin eléctricas pero con alguna
-- mecánica).
-- Cómo interpretarlo: cada columna debe coincidir con su tarjeta, con los filtros del
-- dashboard en su valor por defecto. El desajuste se calcula sobre lecturas y las averías
-- sobre bicis, y por eso tienen denominadores distintos.
-- -------------------------------------------------------------------------------------
-- Calcula el porcentaje de bicis averiadas sobre averiadas más disponibles y el porcentaje de lecturas con desajuste entre tipos
SELECT ROUND(100.0 * SUM(bicis_averiadas)
             / NULLIF(SUM(bicis_averiadas) + SUM(bicis_disponibles), 0), 1) AS pct_bicis_averiadas,
       ROUND(100.0 * AVG(sin_electricas_con_convencionales), 1)             AS pct_desajuste_entre_tipos
FROM biki_valladolid.fact_disponibilidad;

-- -------------------------------------------------------------------------------------
-- 5.2. La marca de desajuste coincide con su definición
-- Hoja 5, tarjeta "Desajuste entre tipos" y glosario ("Desajuste entre tipos").
-- Qué comprueba: que sin_electricas_con_convencionales vale 1 exactamente cuando no hay
-- ninguna bici eléctrica pero sí alguna mecánica.
-- Cómo interpretarlo: solo deben salir dos filas, (0, false) y (1, true). Si apareciera
-- una fila mezclada, la marca no coincidiría con la definición.
-- -------------------------------------------------------------------------------------
-- Comprueba que sin_electricas_con_convencionales coincide con la definición: ninguna eléctrica y alguna mecánica
SELECT sin_electricas_con_convencionales,
       (bicis_efit = 0 AND bicis_fit > 0) AS cumple_definicion,
       COUNT(*) AS lecturas
FROM biki_valladolid.fact_disponibilidad
GROUP BY sin_electricas_con_convencionales, (bicis_efit = 0 AND bicis_fit > 0)
ORDER BY 1, 2
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 5.3. Hora con más desajuste
-- Hoja 5, tarjeta "Hora con más desajuste" y glosario ("Hora crítica").
-- Qué comprueba: el porcentaje de lecturas con desajuste en cada hora del día, con todos
-- los días del periodo.
-- Cómo interpretarlo: la primera fila (la hora con el porcentaje más alto) debe coincidir
-- con la tarjeta. Si hay empate, la tarjeta muestra la hora más temprana, que es la que
-- sale primero en esta lista.
-- -------------------------------------------------------------------------------------
-- Calcula el porcentaje de lecturas con desajuste en cada hora y las ordena de mayor a menor (en caso de empate, la hora más temprana primero)
SELECT hora_id,
       ROUND(100.0 * AVG(sin_electricas_con_convencionales), 2) AS pct_desajuste
FROM biki_valladolid.fact_disponibilidad
GROUP BY hora_id
ORDER BY pct_desajuste DESC, hora_id
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 5.4. Tabla de zonas y zona con más desajuste
-- Hoja 5, tabla "Zonas: bicis, uso, averías y desajuste" y tarjeta "Zona con más desajuste".
-- Qué comprueba: para cada zona, el número de estaciones, las bicis medias por estación de
-- cada tipo, las retiradas estimadas por día, el porcentaje de lecturas sin cada tipo, el
-- porcentaje de bicis averiadas y el de desajuste.
-- Cómo interpretarlo: cada fila debe coincidir con la fila de su zona en la tabla del
-- dashboard, que está ordenada por % de desajuste, y la primera fila debe ser la zona de
-- la tarjeta. Las retiradas por día se calculan dividiendo las retiradas de la zona entre
-- los días con datos.
-- -------------------------------------------------------------------------------------
-- Calcula por zona las estaciones, las bicis medias, las retiradas por día, los porcentajes sin cada tipo, de averiadas y de desajuste, ordenadas por desajuste
SELECT e.zona_geografica,
       COUNT(DISTINCT d.estacion_id)                                         AS estaciones,
       ROUND(AVG(d.bicis_fit), 1)                                            AS bicis_fit_medias,
       ROUND(AVG(d.bicis_efit), 1)                                           AS bicis_efit_medias,
       ROUND(( COALESCE(-SUM(d.cambio_bicis_fit)  FILTER (WHERE d.cambio_bicis_fit  < 0), 0)
             + COALESCE(-SUM(d.cambio_bicis_efit) FILTER (WHERE d.cambio_bicis_efit < 0), 0) )::numeric
             / (SELECT COUNT(DISTINCT fecha_id) FROM biki_valladolid.fact_disponibilidad), 0) AS retiradas_por_dia,
       ROUND(100.0 * COUNT(*) FILTER (WHERE d.bicis_fit  = 0) / COUNT(*), 1) AS pct_sin_fit,
       ROUND(100.0 * COUNT(*) FILTER (WHERE d.bicis_efit = 0) / COUNT(*), 1) AS pct_sin_efit,
       ROUND(100.0 * SUM(d.bicis_averiadas)
             / NULLIF(SUM(d.bicis_averiadas) + SUM(d.bicis_disponibles), 0), 1) AS pct_averiadas,
       ROUND(100.0 * AVG(d.sin_electricas_con_convencionales), 1)            AS pct_desajuste
FROM biki_valladolid.fact_disponibilidad d
JOIN biki_valladolid.dim_estaciones e ON e.estacion_id = d.estacion_id
GROUP BY e.zona_geografica
ORDER BY AVG(d.sin_electricas_con_convencionales) DESC
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 5.5. El desajuste frente a la falta de eléctricas
-- Hoja 5 (conclusiones) y hoja 1, tarjeta "% lecturas sin EFIT".
-- Qué comprueba: qué parte de las lecturas sin eléctricas tiene alguna mecánica (es decir,
-- es un desajuste) y qué parte no tiene ninguna bici de ningún tipo.
-- Cómo interpretarlo: el porcentaje sin eléctricas debe coincidir con la tarjeta de la
-- hoja 1 y el de desajuste con la tarjeta de la hoja 5. Si casi todas las lecturas sin
-- eléctricas son desajuste, la falta de eléctricas se da con mecánicas disponibles y no
-- con la estación vacía.
-- -------------------------------------------------------------------------------------
-- Compara el porcentaje de lecturas sin eléctricas con el de desajuste y calcula qué parte de las primeras tiene alguna mecánica
SELECT ROUND(100.0 * COUNT(*) FILTER (WHERE bicis_efit = 0) / COUNT(*), 1)  AS pct_lecturas_sin_efit,
       ROUND(100.0 * AVG(sin_electricas_con_convencionales), 1)             AS pct_desajuste,
       ROUND(100.0 * SUM(sin_electricas_con_convencionales)
             / NULLIF(COUNT(*) FILTER (WHERE bicis_efit = 0), 0), 1)        AS pct_sin_efit_que_es_desajuste
FROM biki_valladolid.fact_disponibilidad;

-- -------------------------------------------------------------------------------------
-- 5.6. Niveles de color del mapa por vista
-- Hoja 5, mapa de estaciones y glosario ("Selector de vista del mapa").
-- Qué comprueba: cuántas estaciones caen en cada uno de los cinco niveles de color de cada
-- vista, con los tramos fijos de la medida Color del mapa (sin mecánicas, sin eléctricas y
-- desajuste: menos de 5 %, 5-10 %, 10-15 %, 15-25 % y 25 % o más; averiadas: menos de 3 %,
-- 3-6 %, 6-9 %, 9-12 % y 12 % o más).
-- Cómo interpretarlo: nivel 1 es el color más claro y nivel 5 el más intenso. Sirve para ver
-- si las escalas distinguen estaciones y no dejan casi todas en un mismo color. Con los
-- filtros por defecto, el número de burbujas de cada color del mapa debe coincidir con
-- esta tabla.
-- -------------------------------------------------------------------------------------
-- Reparte las estaciones en los cinco niveles de color de cada vista del mapa
WITH por_estacion AS (
    SELECT estacion_id,
           AVG((bicis_fit = 0)::int)                        AS sin_fit,
           AVG((bicis_efit = 0)::int)                       AS sin_efit,
           AVG(sin_electricas_con_convencionales)           AS desajuste,
           SUM(bicis_averiadas)::numeric
             / NULLIF(SUM(bicis_averiadas) + SUM(bicis_disponibles), 0) AS averiadas
    FROM biki_valladolid.fact_disponibilidad
    GROUP BY estacion_id
),
niveles AS (
    SELECT 'Sin mecánicas' AS vista, 1 AS orden,
           CASE WHEN sin_fit < 0.05 THEN 1 WHEN sin_fit < 0.10 THEN 2 WHEN sin_fit < 0.15 THEN 3
                WHEN sin_fit < 0.25 THEN 4 ELSE 5 END AS nivel FROM por_estacion
    UNION ALL
    SELECT 'Sin eléctricas', 2,
           CASE WHEN sin_efit < 0.05 THEN 1 WHEN sin_efit < 0.10 THEN 2 WHEN sin_efit < 0.15 THEN 3
                WHEN sin_efit < 0.25 THEN 4 ELSE 5 END FROM por_estacion
    UNION ALL
    SELECT 'Desajuste', 3,
           CASE WHEN desajuste < 0.05 THEN 1 WHEN desajuste < 0.10 THEN 2 WHEN desajuste < 0.15 THEN 3
                WHEN desajuste < 0.25 THEN 4 ELSE 5 END FROM por_estacion
    UNION ALL
    SELECT 'Averiadas', 4,
           CASE WHEN averiadas IS NULL THEN NULL
                WHEN averiadas < 0.03 THEN 1 WHEN averiadas < 0.06 THEN 2 WHEN averiadas < 0.09 THEN 3
                WHEN averiadas < 0.12 THEN 4 ELSE 5 END FROM por_estacion
)
SELECT vista,
       COUNT(*) FILTER (WHERE nivel = 1) AS nivel_1,
       COUNT(*) FILTER (WHERE nivel = 2) AS nivel_2,
       COUNT(*) FILTER (WHERE nivel = 3) AS nivel_3,
       COUNT(*) FILTER (WHERE nivel = 4) AS nivel_4,
       COUNT(*) FILTER (WHERE nivel = 5) AS nivel_5,
       COUNT(*) FILTER (WHERE nivel IS NULL) AS sin_dato
FROM niveles
GROUP BY vista, orden
ORDER BY orden
LIMIT 1000;


-- #####################################################################################
-- HOJA 6: METEO Y CALENDARIO
-- #####################################################################################

-- -------------------------------------------------------------------------------------
-- 6.1. Horas de meteorología con y sin datos de disponibilidad
-- Hoja 6, tarjeta "Temperatura media" y decisión de contar solo las horas con datos.
-- Qué comprueba: que la temperatura media de la tarjeta corresponde a las horas para las
-- que existe al menos una lectura de disponibilidad, y no a todas las horas de la tabla
-- de meteorología (que incluye horas sin disponibilidad, como las del último día).
-- Cómo interpretarlo: la tarjeta debe coincidir con la fila "Horas con datos de
-- disponibilidad". La media de todas las horas es algo distinta, y de ahí viene la
-- diferencia que se explicó al revisar la hoja.
-- -------------------------------------------------------------------------------------
-- Compara el número de horas y la temperatura media de todas las horas frente a las horas con datos de disponibilidad
SELECT 'Todas las horas de meteorología' AS grupo,
       COUNT(*)                          AS horas,
       ROUND(AVG(temperatura_c)::numeric, 1) AS temperatura_media
FROM biki_valladolid.fact_meteorologia
UNION ALL
SELECT 'Horas con datos de disponibilidad',
       COUNT(*),
       ROUND(AVG(m.temperatura_c)::numeric, 1)
FROM biki_valladolid.fact_meteorologia m
WHERE EXISTS (SELECT 1 FROM biki_valladolid.fact_disponibilidad d WHERE d.fecha_hora_id = m.fecha_hora_id);

-- -------------------------------------------------------------------------------------
-- 6.2. Horas de meteorología por día
-- Hoja 6, explicación de la diferencia entre todas las horas y las horas con datos.
-- Qué comprueba: en qué días la tabla de meteorología tiene horas sin disponibilidad.
-- Cómo interpretarlo: los días con horas_meteo mayor que horas_con_disponibilidad son los
-- que tienen horas sin lecturas (por ejemplo, un día que termina a mitad de jornada).
-- -------------------------------------------------------------------------------------
-- Cuenta, por día, las horas de meteorología y cuántas de ellas tienen datos de disponibilidad
SELECT m.fecha_hora::date AS dia,
       COUNT(*) AS horas_meteo,
       COUNT(*) FILTER (WHERE EXISTS (SELECT 1 FROM biki_valladolid.fact_disponibilidad d
                                      WHERE d.fecha_hora_id = m.fecha_hora_id)) AS horas_con_disponibilidad
FROM biki_valladolid.fact_meteorologia m
GROUP BY 1
ORDER BY 1
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 6.3. Porcentaje de horas con lluvia y con frío
-- Hoja 6, tarjetas "Horas con lluvia" y "Horas con frío (< 10 °C)" y glosario ("Horas con
-- lluvia / horas con frío").
-- Qué comprueba: el porcentaje de horas con datos en que llueve (más de 0 mm) o la
-- temperatura es inferior a 10 °C (categoría de temperatura "Frío").
-- Cómo interpretarlo: debe coincidir con las dos tarjetas con los filtros por defecto.
-- -------------------------------------------------------------------------------------
-- Calcula el porcentaje de horas con datos que tienen lluvia y que son de frío
SELECT COUNT(*) AS horas,
       ROUND(100.0 * COUNT(*) FILTER (WHERE m.lluvia_mm > 0) / COUNT(*), 1)                    AS pct_horas_con_lluvia,
       ROUND(100.0 * COUNT(*) FILTER (WHERE m.categoria_temperatura = 'Frío') / COUNT(*), 1)   AS pct_horas_de_frio
FROM biki_valladolid.fact_meteorologia m
WHERE EXISTS (SELECT 1 FROM biki_valladolid.fact_disponibilidad d WHERE d.fecha_hora_id = m.fecha_hora_id);

-- -------------------------------------------------------------------------------------
-- 6.4. Días no lectivos con datos
-- Hoja 6, tarjeta "Días no lectivos" y sombreado de fin de semana en el gráfico horario.
-- Qué comprueba: qué días con datos son no lectivos (fines de semana, festivos o
-- vacaciones de la universidad).
-- Cómo interpretarlo: el número de filas debe coincidir con la tarjeta.
-- -------------------------------------------------------------------------------------
-- Lista los días con datos de disponibilidad que la tabla de fechas marca como no lectivos
SELECT f.fecha, f.dia_semana, f.tipo_dia
FROM biki_valladolid.dim_fechas f
WHERE f.es_lectivo = 0
  AND EXISTS (SELECT 1 FROM biki_valladolid.fact_disponibilidad d WHERE d.fecha_id = f.fecha_id)
ORDER BY f.fecha
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 6.5. Retiradas por hora y variación según cada factor
-- Hoja 6, tarjetas de efecto (lluvia, frío, día no lectivo y festivo) y glosario ("Retiradas
-- por hora", "Variación del factor" y "Mínimo de horas para comparar").
-- Qué comprueba: las retiradas por hora de mecánicas y eléctricas en las horas con cada
-- factor frente a las demás, y la variación en porcentaje entre ambos grupos.
-- Cómo interpretarlo: cada fila debe coincidir con su tarjeta, y horas_con_factor y
-- horas_referencia con el número de horas que muestra su texto ("vs hora sin lluvia · 70 h").
-- Un -40 % significa que, con
-- ese factor, se retiran un 40 % menos de bicis por hora. Si alguno de los dos grupos tiene
-- menos de 24 horas, la variación sale vacía y la tarjeta muestra "Datos insuficientes".
-- Son comparaciones descriptivas: no separan el efecto del factor del de la hora del día.
-- -------------------------------------------------------------------------------------
-- Calcula las retiradas por hora con y sin cada factor y su variación (vacía si algún grupo tiene menos de 24 horas)
WITH por_hora AS (
    SELECT m.fecha_hora_id, m.lluvia_mm, m.categoria_temperatura, f.es_lectivo, f.es_festivo,
           COALESCE(SUM(-d.cambio_bicis_fit)  FILTER (WHERE d.cambio_bicis_fit  < 0), 0) AS retiradas_fit,
           COALESCE(SUM(-d.cambio_bicis_efit) FILTER (WHERE d.cambio_bicis_efit < 0), 0) AS retiradas_efit
    FROM biki_valladolid.fact_disponibilidad d
    JOIN biki_valladolid.fact_meteorologia m ON m.fecha_hora_id = d.fecha_hora_id
    JOIN biki_valladolid.dim_fechas f ON f.fecha_id = d.fecha_id
    GROUP BY m.fecha_hora_id, m.lluvia_mm, m.categoria_temperatura, f.es_lectivo, f.es_festivo
),
factores AS (
    SELECT 'Lluvia' AS factor, 1 AS orden, COALESCE(lluvia_mm > 0, false) AS con_factor, retiradas_fit, retiradas_efit FROM por_hora
    UNION ALL
    SELECT 'Frío (< 10 °C)', 2, COALESCE(categoria_temperatura = 'Frío', false), retiradas_fit, retiradas_efit FROM por_hora
    UNION ALL
    SELECT 'Día no lectivo', 3, (es_lectivo = 0), retiradas_fit, retiradas_efit FROM por_hora
    UNION ALL
    SELECT 'Festivo', 4, (es_festivo = 1), retiradas_fit, retiradas_efit FROM por_hora
),
resumen AS (
    SELECT factor, orden, con_factor,
           COUNT(*) AS horas,
           AVG(retiradas_fit)  AS fit_por_hora,
           AVG(retiradas_efit) AS efit_por_hora
    FROM factores
    GROUP BY factor, orden, con_factor
)
SELECT f.factor,
       COALESCE(c.horas, 0) AS horas_con_factor,
       COALESCE(r.horas, 0) AS horas_referencia,
       ROUND(c.fit_por_hora::numeric, 1)  AS fit_por_hora_con_factor,
       ROUND(r.fit_por_hora::numeric, 1)  AS fit_por_hora_referencia,
       ROUND(c.efit_por_hora::numeric, 1) AS efit_por_hora_con_factor,
       ROUND(r.efit_por_hora::numeric, 1) AS efit_por_hora_referencia,
       CASE WHEN COALESCE(c.horas, 0) < 24 OR COALESCE(r.horas, 0) < 24 THEN NULL
            ELSE ROUND(100 * (c.fit_por_hora / NULLIF(r.fit_por_hora, 0) - 1))::int END   AS variacion_fit_pct,
       CASE WHEN COALESCE(c.horas, 0) < 24 OR COALESCE(r.horas, 0) < 24 THEN NULL
            ELSE ROUND(100 * (c.efit_por_hora / NULLIF(r.efit_por_hora, 0) - 1))::int END AS variacion_efit_pct
FROM (SELECT DISTINCT factor, orden FROM factores) f
LEFT JOIN resumen c ON c.factor = f.factor AND c.con_factor
LEFT JOIN resumen r ON r.factor = f.factor AND NOT r.con_factor
ORDER BY f.orden
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 6.6. Evolución horaria de retiradas, lluvia y temperatura
-- Hoja 6, gráfico "Evolución horaria - retiradas, lluvia y temperatura" y glosario
-- ("Evolución horaria").
-- Qué comprueba: para cada hora con datos, las retiradas estimadas de mecánicas y de
-- eléctricas (las dos líneas), la lluvia en milímetros (las barras), la temperatura (la
-- línea inferior) y si el día es no lectivo (el sombreado de fondo).
-- Cómo interpretarlo: cada fila debe coincidir con su punto en los tres gráficos, y las
-- horas con es_dia_no_lectivo = true con las que quedan sombreadas. Las retiradas de una
-- hora son las bajadas de bicis de todas las estaciones en esa hora.
-- -------------------------------------------------------------------------------------
-- Calcula por hora las retiradas por tipo, la lluvia, la temperatura y si el día es no lectivo
SELECT m.fecha_hora,
       COALESCE(-SUM(d.cambio_bicis_fit)  FILTER (WHERE d.cambio_bicis_fit  < 0), 0) AS retiradas_fit,
       COALESCE(-SUM(d.cambio_bicis_efit) FILTER (WHERE d.cambio_bicis_efit < 0), 0) AS retiradas_efit,
       m.lluvia_mm,
       m.temperatura_c,
       (f.es_lectivo = 0) AS es_dia_no_lectivo
FROM biki_valladolid.fact_disponibilidad d
JOIN biki_valladolid.fact_meteorologia m ON m.fecha_hora_id = d.fecha_hora_id
JOIN biki_valladolid.dim_fechas f ON f.fecha_id = d.fecha_id
GROUP BY m.fecha_hora, m.lluvia_mm, m.temperatura_c, f.es_lectivo
ORDER BY m.fecha_hora
LIMIT 1000;

-- -------------------------------------------------------------------------------------
-- 6.7. Lecturas de disponibilidad sin meteorología
-- Hoja 6, tarjetas de efecto y gráfico horario (todo lo que une disponibilidad con
-- meteorología por fecha_hora_id).
-- Qué comprueba: que cada lectura de disponibilidad tiene su hora en la tabla de
-- meteorología. Si no la tuviera, esas lecturas no entrarían en las retiradas por hora de
-- la hoja 6 pero sí en las demás hojas.
-- Cómo interpretarlo: lecturas_sin_meteorologia debe ser 0. Si es mayor, la columna
-- horas_afectadas dice cuántas horas distintas faltan en fact_meteorologia.
-- -------------------------------------------------------------------------------------
-- Cuenta las lecturas de disponibilidad cuya hora no existe en la tabla de meteorología y cuántas horas distintas faltan
SELECT COUNT(*)                         AS lecturas_sin_meteorologia,
       COUNT(DISTINCT d.fecha_hora_id)  AS horas_afectadas
FROM biki_valladolid.fact_disponibilidad d
LEFT JOIN biki_valladolid.fact_meteorologia m ON m.fecha_hora_id = d.fecha_hora_id
WHERE m.fecha_hora_id IS NULL;

-- -------------------------------------------------------------------------------------
-- 6.8. Tramos de temperatura (análisis descartado)
-- Hoja 6, gráfico por tramos de temperatura que finalmente NO se incluyó en el dashboard.
-- Qué comprueba: cuántas horas hay en cada tramo de 5 °C y en qué franja horaria caen.
-- Cómo interpretarlo: los tramos mezclan temperatura y hora del día (por ejemplo, los
-- tramos más fríos se concentran en la madrugada y los más cálidos en la tarde), así que
-- sus diferencias de uso no se pueden atribuir a la temperatura. Esta consulta documenta
-- esa decisión.
-- -------------------------------------------------------------------------------------
-- Cuenta las horas con datos de cada tramo de temperatura (5 °C) repartidas por franja horaria
WITH horas_con_datos AS (
    SELECT m.fecha_hora, m.temperatura_c
    FROM biki_valladolid.fact_meteorologia m
    WHERE m.temperatura_c IS NOT NULL
      AND EXISTS (SELECT 1 FROM biki_valladolid.fact_disponibilidad d WHERE d.fecha_hora_id = m.fecha_hora_id)
),
con_tramo AS (
    SELECT CASE WHEN temperatura_c < 5  THEN 1
                WHEN temperatura_c < 10 THEN 2
                WHEN temperatura_c < 15 THEN 3
                WHEN temperatura_c < 20 THEN 4
                WHEN temperatura_c < 25 THEN 5
                WHEN temperatura_c < 30 THEN 6
                ELSE 7 END AS orden_tramo,
           EXTRACT(HOUR FROM fecha_hora)::int AS hora_id
    FROM horas_con_datos
)
SELECT t.orden_tramo,
       (ARRAY['Menos de 5 °C','5 a 10 °C','10 a 15 °C','15 a 20 °C','20 a 25 °C','25 a 30 °C','30 °C o más'])[t.orden_tramo] AS tramo_temperatura,
       h.franja_horaria,
       COUNT(*) AS horas
FROM con_tramo t
JOIN biki_valladolid.dim_horas h ON h.hora_id = t.hora_id
GROUP BY t.orden_tramo, h.franja_horaria, h.orden_franja
ORDER BY t.orden_tramo, h.orden_franja
LIMIT 1000;
