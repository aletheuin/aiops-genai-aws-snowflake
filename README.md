# AIOps and GenAI on AWS and Snowflake

Machine learning and generative AI proofs of concept for IT operations (AIOps) in a combined AWS and Snowflake environment. The repository covers incident classification, RAG over technical documentation, data integration between S3 and Snowflake, RAG with Bedrock Knowledge Bases and Guardrails, and an incident detection model trained and deployed on SageMaker, whose predictions are explained with Cortex in Snowflake.

## Architecture

```
Metrics and incidents ──► S3 ──(external stage)──► Snowflake
                           ▲                          │
                           │                          ├─ Cortex AI_CLASSIFY / AI_COMPLETE: classify and summarise incidents
                           │                          ├─ Cortex Search + AI_COMPLETE: RAG over runbooks
                           │                          └─ Cortex Analyst: natural language questions about costs
                           │
         SageMaker: XGBoost incident detection model (training job, Model Registry, endpoint)
                           │
         predictions ──► S3 ──► Snowflake ──► AI_COMPLETE explains the highest-risk ones

Bedrock: Knowledge Base over runbooks (Titan V2 + S3 Vectors) with Guardrails and citations
```

## Structure

| Folder | Contents | Status |
|---|---|---|
| [`cortex/`](cortex/) | Incident classification and RAG with Snowflake Cortex AI, in SQL and in Snowpark Python | Done |
| [`integracion_s3/`](integracion_s3/) | Shared bucket, external stage, loading and exporting data between S3 and Snowflake | Done |
| [`bedrock/`](bedrock/) | Converse API, Knowledge Base with citations, Guardrails and retrieval evaluation | Done |
| [`sagemaker/`](sagemaker/) | Training, registration, deployment and evaluation of an incident detection model; predictions explained with Cortex | Done |

## Requirements

- Snowflake with Cortex AI functions enabled, a `COMPUTE_WH` warehouse and a role allowed to create databases and services.
- AWS CLI with permissions on S3, IAM, Bedrock and SageMaker in the project region (`eu-north-1`).
- Python 3.10+ for the notebooks and scripts.

## Execution order

1. `cortex/00_entorno.sql`
2. `cortex/01_aiops_clasificacion.sql`
3. `cortex/02_rag_cortex_search.sql`
4. `cortex/03_cortex_python.ipynb` (in a Snowflake Notebook or locally)
5. `cortex/04_finops_cortex_analyst.sql`, then questions in Cortex Analyst
6. `integracion_s3/01_aws_setup.sh`, then `integracion_s3/02_snowflake_stage.sql`
7. Upload `bedrock/runbooks/` to S3, create the Knowledge Base and the guardrail, then run `bedrock/03_rag_evaluacion_guardrails.ipynb`
8. `sagemaker/01_ciclo_completo_xgboost.ipynb` in SageMaker Studio, then `sagemaker/02_snowflake_predicciones.sql`

## Cost control

- XSMALL warehouse with auto-suspend after 60 s and a 20-credit resource monitor.
- Cortex Search services suspended when finished.
- Monthly AWS budget with alerts at 50% and 100%.
- SageMaker endpoints and vector stores deleted at the end of each test.
- No credentials in the repository: sensitive values appear as `***` or `<...>`.
