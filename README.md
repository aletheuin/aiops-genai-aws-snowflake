# AIOps y GenAI sobre AWS y Snowflake

Pruebas de concepto de Machine Learning e IA generativa para operaciones de IT (AIOps) en un entorno combinado de AWS y Snowflake: clasificación de incidencias, RAG sobre documentación técnica, integración de datos entre S3 y Snowflake RAG con Bedrock Knowledge Bases y Guardrails, y un modelo de detección de incidencias entrenado y desplegado en SageMaker cuyas predicciones se explican con Cortex en Snowflake.

## Arquitectura

```
Métricas e incidencias ──► S3 ──(stage externo)──► Snowflake
                            ▲                         │
                            │                         ├─ Cortex AI_CLASSIFY / AI_COMPLETE: clasificar y resumir incidencias
                            │                         ├─ Cortex Search + AI_COMPLETE: RAG sobre runbooks
                            │                         └─ Cortex Analyst: preguntas en lenguaje natural sobre costes
                            │
          SageMaker: XGBoost de detección de incidencias (training job, Model Registry, endpoint)
                            │
          predicciones ──► S3 ──► Snowflake ──► AI_COMPLETE explica las de mayor riesgo

Bedrock: Knowledge Base sobre runbooks (Titan V2 + S3 Vectors) con Guardrails y citas
```

## Estructura

| Carpeta | Contenido | Estado |
|---|---|---|
| [`cortex/`](cortex/) | Clasificación de incidencias y RAG con Snowflake Cortex AI, en SQL y en Snowpark Python | Hecho |
| [`integracion_s3/`](integracion_s3/) | Bucket compartido, stage externo, carga y exportación entre S3 y Snowflake | Hecho |
| [`bedrock/`](bedrock/) | API Converse, Knowledge Base con citas, Guardrails y evaluación de la recuperación | Hecho |
| [`sagemaker/`](sagemaker/) | Entrenamiento, registro, despliegue y evaluación de un modelo de detección de incidencias; predicciones explicadas con Cortex | Hecho |

## Requisitos

- Snowflake con las funciones de Cortex AI activadas, warehouse `COMPUTE_WH` y rol con permisos para crear bases de datos y servicios.
- AWS CLI con permisos sobre S3, IAM, Bedrock y SageMaker en la región del proyecto (`eu-north-1`).
- Python 3.10+ para el notebook y los scripts.

## Orden de ejecución

1. `cortex/00_entorno.sql`
2. `cortex/01_aiops_clasificacion.sql`
3. `cortex/02_rag_cortex_search.sql`
4. `cortex/03_cortex_python.ipynb` (en un Snowflake Notebook o en local)
5. `cortex/04_finops_cortex_analyst.sql` y preguntas en Cortex Analyst
6. `integracion_s3/01_aws_setup.sh` y después `integracion_s3/02_snowflake_stage.sql`
7. `bedrock/runbooks/` a S3, creación de la Knowledge Base y del guardrail, y después `bedrock/03_rag_evaluacion_guardrails.ipynb`
8. `sagemaker/01_ciclo_completo_xgboost.ipynb` en SageMaker Studio y después `sagemaker/02_snowflake_predicciones.sql`

## Control de costes

- Warehouse XSMALL con autosuspensión a 60 s y resource monitor de 20 créditos.
- Servicios de Cortex Search suspendidos al terminar.
- Presupuesto mensual en AWS con avisos al 50 % y al 100 %.
- Endpoints de SageMaker y almacenes vectoriales borrados al terminar cada prueba.
- Sin credenciales en el repositorio: los valores sensibles aparecen como `***` o `<...>`.
