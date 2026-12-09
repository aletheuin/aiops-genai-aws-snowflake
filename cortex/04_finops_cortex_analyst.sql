-- FinOps: preguntas en lenguaje natural sobre costes cloud con Cortex Analyst y una vista semántica
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPUTE_WH;
CREATE SCHEMA IF NOT EXISTS PREP_DEKO.FINOPS;
USE SCHEMA PREP_DEKO.FINOPS;

-- 1. Coste diario sintético (06/09/2026 - 05/12/2026) con tres patrones:
--    menos gasto en fin de semana, subida de SageMaker desde noviembre y pico de EC2 el 20/11
CREATE OR REPLACE TABLE costes_cloud AS
WITH dias AS (
  SELECT DATEADD(day, ROW_NUMBER() OVER (ORDER BY SEQ4()) - 1, '2026-09-06'::DATE) AS fecha
  FROM TABLE(GENERATOR(ROWCOUNT => 91))
),
servicios AS (
  SELECT * FROM VALUES
    ('EC2', 'Plataforma', 120), ('CloudWatch', 'Plataforma', 25),
    ('S3', 'Datos', 35), ('SageMaker', 'Datos', 60), ('Bedrock', 'Datos', 15),
    ('Snowflake', 'Datos', 90), ('GuardDuty', 'Seguridad', 20)
    AS s(servicio, equipo, base)
)
SELECT
  ROW_NUMBER() OVER (ORDER BY d.fecha, s.servicio) AS id,
  d.fecha, s.servicio, s.equipo,
  ROUND(s.base
        * IFF(DAYOFWEEKISO(d.fecha) >= 6, 0.7, 1.0)
        * IFF(s.servicio = 'SageMaker' AND d.fecha >= '2026-11-01', 1.8, 1.0)
        * IFF(s.servicio = 'EC2' AND d.fecha = '2026-11-20', 4.0, 1.0)
        * UNIFORM(90, 110, RANDOM()) / 100, 2)::NUMBER(10,2) AS coste_eur
FROM dias d CROSS JOIN servicios s;

SELECT MIN(fecha), MAX(fecha), COUNT(*), SUM(coste_eur) FROM costes_cloud;

-- 2. Vista semántica: métricas, dimensiones, sinónimos y reglas de negocio para la generación de SQL
CREATE OR REPLACE SEMANTIC VIEW finops_costes
  TABLES (
    costes AS PREP_DEKO.FINOPS.COSTES_CLOUD
      PRIMARY KEY (id)
      WITH SYNONYMS ('gasto cloud', 'factura cloud')
      COMMENT = 'Coste diario en euros por servicio cloud y equipo responsable'
  )
  FACTS (
    costes.coste_diario AS coste_eur
      COMMENT = 'Coste de un servicio en un día, en euros'
  )
  DIMENSIONS (
    costes.dia AS fecha
      COMMENT = 'Día al que corresponde el coste',
    costes.semana AS DATE_TRUNC('week', fecha)
      COMMENT = 'Semana (lunes) a la que corresponde el coste',
    costes.mes AS DATE_TRUNC('month', fecha)
      COMMENT = 'Mes al que corresponde el coste',
    costes.servicio_cloud AS servicio
      WITH SYNONYMS = ('servicio', 'producto')
      COMMENT = 'Servicio cloud: EC2, CloudWatch, S3, SageMaker, Bedrock, Snowflake o GuardDuty',
    costes.equipo_responsable AS equipo
      WITH SYNONYMS = ('equipo', 'departamento', 'área')
      COMMENT = 'Equipo que paga el servicio: Plataforma, Datos o Seguridad'
  )
  METRICS (
    costes.coste_total AS SUM(costes.coste_diario)
      WITH SYNONYMS = ('gasto total', 'coste', 'gasto')
      COMMENT = 'Suma del coste en euros',
    costes.coste_medio_diario AS AVG(costes.coste_diario)
      COMMENT = 'Coste medio por día y servicio, en euros'
  )
  COMMENT = 'Costes cloud diarios para análisis FinOps'
  AI_SQL_GENERATION 'Los importes están en euros y se redondean a 2 decimales. "Este mes" es el mes de la fecha más reciente de la tabla, no la fecha actual. Si la pregunta no indica un periodo, usa todo el histórico disponible. En tendencias semanales o mensuales, indica qué periodos están incompletos.';

-- 3. Consulta directa de la vista semántica
SELECT * FROM SEMANTIC_VIEW(
  finops_costes
  DIMENSIONS costes.mes, costes.servicio_cloud
  METRICS costes.coste_total
)
ORDER BY mes, coste_total DESC;

-- 4. Validación manual de "¿qué servicio ha subido más en noviembre respecto a octubre?"
SELECT servicio,
  SUM(IFF(DATE_TRUNC('month', fecha) = '2026-10-01', coste_eur, 0)) AS octubre,
  SUM(IFF(DATE_TRUNC('month', fecha) = '2026-11-01', coste_eur, 0)) AS noviembre,
  noviembre - octubre AS diferencia,
  ROUND((noviembre / NULLIF(octubre, 0) - 1) * 100, 1) AS variacion_pct
FROM costes_cloud
GROUP BY servicio
ORDER BY diferencia DESC;

/* Preguntas de prueba en Cortex Analyst (AI & ML > Cortex Analyst > FINOPS_COSTES)

| Pregunta                                                         | Resultado                                                      |
|------------------------------------------------------------------|----------------------------------------------------------------|
| Coste total por servicio en noviembre de 2026                    | Correcto                                                        |
| Servicio que más sube en noviembre respecto a octubre             | Correcto: SageMaker (+1.253,95 €); interpreta subida absoluta  |
| Tendencia semanal del coste total                                 | Arrastró el filtro de noviembre del contexto; correcto al pedir |
|                                                                   | todo el periodo; semanas incompletas en los extremos            |
| Día con el coste más alto de EC2                                  | Correcto: 20/11/2026                                            |
| Coste por equipo este mes                                         | Correcto: diciembre de 2026 (mes de la fecha más reciente),     |
|                                                                   | sin avisar de que el mes está incompleto                        |
*/
