-- Predicciones de SageMaker en Snowflake y explicación de las alertas con Cortex AI
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPUTE_WH;
USE SCHEMA PREP_DEKO.ML;

LIST @s3_deko_stage/predicciones/;

-- 1. Predicciones del modelo (métricas + probabilidad), generadas en SageMaker
CREATE OR REPLACE TABLE predicciones_incidencias (
  cpu FLOAT, memoria FLOAT, latencia_ms FLOAT, errores_5xx INT, prob_incidencia FLOAT
);
COPY INTO predicciones_incidencias
FROM @s3_deko_stage/predicciones/
FILE_FORMAT = (FORMAT_NAME = csv_sin_cabecera);

SELECT COUNT(*) AS predicciones,
       ROUND(AVG(prob_incidencia), 3) AS prob_media,
       COUNT_IF(prob_incidencia >= 0.5) AS alertas_umbral_05,
       COUNT_IF(prob_incidencia >= 0.3) AS alertas_umbral_03
FROM predicciones_incidencias;

-- 2. Histórico etiquetado usado para entrenar
COPY INTO metricas_servidores
FROM @s3_deko_stage/metricas/historico.csv
FILE_FORMAT = (FORMAT_NAME = csv_sin_cabecera);

-- 3. Explicación de las alertas de mayor riesgo.
--    El LLM recibe los valores habituales de los servidores sin incidencias para identificar
--    la métrica que más se aleja de lo normal; sin esa referencia, todas las explicaciones
--    señalaban la misma métrica.
CREATE OR REPLACE TABLE alertas_explicadas AS
WITH referencia AS (
  SELECT ROUND(AVG(cpu), 1) AS cpu_media, ROUND(AVG(memoria), 1) AS mem_media,
         ROUND(AVG(latencia_ms)) AS lat_media, ROUND(AVG(errores_5xx), 1) AS err_media
  FROM metricas_servidores
  WHERE incidencia = 0
)
SELECT p.cpu, p.memoria, p.latencia_ms, p.errores_5xx,
  ROUND(p.prob_incidencia, 3) AS prob_incidencia,
  AI_COMPLETE('llama3.1-70b',
    'Eres un ingeniero de operaciones de IT. Un modelo ha marcado este servidor como de alto riesgo de incidencia. '
    || 'Valores habituales en servidores sin incidencias: CPU ' || r.cpu_media || ' %, memoria ' || r.mem_media
    || ' %, latencia ' || r.lat_media || ' ms, ' || r.err_media || ' errores 5xx por minuto. '
    || 'Valores de este servidor: CPU ' || p.cpu || ' %, memoria ' || p.memoria || ' %, latencia '
    || p.latencia_ms || ' ms, ' || p.errores_5xx || ' errores 5xx por minuto. '
    || 'Identifica la métrica que más se aleja de lo habitual, en proporción, y explica en dos frases '
    || 'por qué es preocupante y qué revisarías primero. Responde en español.'
  ) AS explicacion
FROM predicciones_incidencias p CROSS JOIN referencia r
ORDER BY p.prob_incidencia DESC
LIMIT 5;

SELECT * FROM alertas_explicadas ORDER BY prob_incidencia DESC;
