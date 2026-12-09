-- Alternativa recomendada para producción: storage integration con rol IAM y external ID, sin claves.
-- En la cuenta de pruebas la organización de AWS impide que una cuenta externa asuma roles,
-- por lo que la carga se hizo con el stage de 02_snowflake_stage.sql.
--
-- Pasos en AWS (previos):
--   1. Rol IAM con la política snowflake-s3-deko y una relación de confianza provisional.
--   2. Tras crear la integración, actualizar la relación de confianza con los valores de
--      STORAGE_AWS_IAM_USER_ARN y STORAGE_AWS_EXTERNAL_ID (ver plantilla al final).
USE ROLE ACCOUNTADMIN;

CREATE OR REPLACE STORAGE INTEGRATION s3_deko
  TYPE = EXTERNAL_STAGE
  STORAGE_PROVIDER = 'S3'
  ENABLED = TRUE
  STORAGE_AWS_ROLE_ARN = 'arn:aws:iam::<ACCOUNT_ID>:role/snowflake-s3-deko-role'
  STORAGE_ALLOWED_LOCATIONS = ('s3://<BUCKET>/');

DESC INTEGRATION s3_deko;

SELECT "property", "property_value"
FROM TABLE(RESULT_SCAN(LAST_QUERY_ID()))
WHERE "property" IN ('STORAGE_AWS_IAM_USER_ARN', 'STORAGE_AWS_EXTERNAL_ID');

-- Stage sobre la integración
USE SCHEMA PREP_DEKO.ML;
CREATE OR REPLACE STAGE s3_deko_stage_rol
  STORAGE_INTEGRATION = s3_deko
  URL = 's3://<BUCKET>/'
  FILE_FORMAT = csv_sin_cabecera;

LIST @s3_deko_stage_rol;

/* Plantilla de la relación de confianza del rol (aws iam update-assume-role-policy):
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": {"AWS": "<STORAGE_AWS_IAM_USER_ARN>"},
    "Action": "sts:AssumeRole",
    "Condition": {"StringEquals": {"sts:ExternalId": "<STORAGE_AWS_EXTERNAL_ID>"}}
  }]
}
*/
