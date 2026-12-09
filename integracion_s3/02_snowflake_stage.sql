-- Stage externo sobre S3, carga de métricas en Snowflake y exportación de resultados a S3
-- Las credenciales no se guardan en el repositorio: sustituir los valores *** al ejecutar.
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPUTE_WH;
USE SCHEMA PREP_DEKO.ML;

CREATE OR REPLACE FILE FORMAT csv_sin_cabecera
  TYPE = CSV
  SKIP_HEADER = 0
  FIELD_DELIMITER = ',';

CREATE OR REPLACE STAGE s3_deko_stage
  URL = 's3://<BUCKET>/'
  CREDENTIALS = (AWS_KEY_ID = '***' AWS_SECRET_KEY = '***')
  FILE_FORMAT = csv_sin_cabecera;

LIST @s3_deko_stage;

-- Vista previa del fichero antes de cargarlo
SELECT $1, $2, $3, $4, $5 FROM @s3_deko_stage/metricas/prueba.csv;

CREATE OR REPLACE TABLE metricas_servidores (
  incidencia  INT,
  cpu         FLOAT,
  memoria     FLOAT,
  latencia_ms FLOAT,
  errores_5xx INT
);

COPY INTO metricas_servidores
FROM @s3_deko_stage/metricas/
ON_ERROR = 'ABORT_STATEMENT';

SELECT * FROM metricas_servidores;

-- Escritura en S3: mismo camino que seguirán las predicciones
COPY INTO @s3_deko_stage/export/metricas_
FROM metricas_servidores
FILE_FORMAT = (FORMAT_NAME = csv_sin_cabecera)
OVERWRITE = TRUE;

LIST @s3_deko_stage/export/;
