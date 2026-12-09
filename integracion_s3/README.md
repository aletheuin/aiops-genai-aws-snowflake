# Integración AWS S3 ↔ Snowflake

S3 es el punto de intercambio entre las dos plataformas: Snowflake carga los datos que se dejan en el bucket y exporta resultados al mismo bucket, que es el camino que siguen después los datos de entrenamiento y las predicciones de SageMaker.

| Fichero | Contenido |
|---|---|
| `01_aws_setup.sh` | Bucket, política IAM limitada al bucket, usuario técnico y fichero de prueba |
| `02_snowflake_stage.sql` | Formato de fichero, stage externo, carga con `COPY INTO` y exportación a S3 |
| `03_storage_integration_rol_iam.sql` | Alternativa sin claves: storage integration con rol IAM y external ID |

## Decisión de autenticación

La opción recomendada es la **storage integration con rol IAM y external ID** (`03_...`): no hay claves de larga duración y el acceso se revoca desde AWS.

En la cuenta de pruebas, la configuración de la organización de AWS impide que una cuenta externa asuma roles, y Snowflake devolvía `not authorized to perform: sts:AssumeRole` aun con la relación de confianza correcta. Por eso la carga se hizo con un **usuario IAM técnico con permisos mínimos sobre un único bucket** (`02_...`). La clave se guarda fuera del repositorio y se elimina al terminar.

## Resultado

- `LIST @s3_deko_stage` muestra los ficheros del bucket.
- `COPY INTO metricas_servidores` carga las filas del CSV.
- `COPY INTO @s3_deko_stage/export/...` escribe en S3 desde Snowflake.
