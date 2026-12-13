# Amazon SageMaker

**Status:** done. Full lifecycle of an incident classifier: data in S3, training job, Model Registry, endpoint, evaluation, predictions in Snowflake and explanation with Cortex AI.

| File | Contents |
|---|---|
| `01_ciclo_completo_xgboost.ipynb` | Synthetic data, XGBoost training job, registration, endpoint, evaluation with thresholds, predictions to S3, and a comparison of configurations against overfitting |
| `02_snowflake_predicciones.sql` | Loading the predictions into Snowflake and explaining the alerts with `AI_COMPLETE` |

## Flow

```
synthetic metrics ──► S3 (train / validation / history)
                          │
              XGBoost training job (ml.g5.xlarge) ──► Model Registry (deko-incidencias, v1)
                          │
              endpoint (ml.m5.large): validation + new metrics in batches ──► deleted
                          │
              predictions ──► S3 ──► Snowflake (COPY INTO) ──► AI_COMPLETE explains the alerts
```

## Problem

Binary classification: the probability that a server has an incident, based on CPU, memory, latency and 5xx errors. 5,000 observations with 15% incidents and label noise. `scale_pos_weight` compensates for the class imbalance.

## Results

| Metric | Value |
|---|---|
| Validation AUC (150 rounds) | 0.848 |
| Best validation AUC (round ≈20) | 0.861 |
| Training AUC (round 150) | 0.968 |

| Threshold | Incidents detected | Incidents missed | False alarms | Precision |
|---|---|---|---|---|
| 0.3 | 81% | 42 | 253 | 0.41 |
| 0.5 | 71% | 64 | 128 | 0.55 |
| 0.7 | 54% | 100 | 60 | 0.67 |

With a cost of 10 per missed incident and 1 per false alarm, the lowest-cost threshold is 0.3 (673 vs. 768 at 0.5); with a cost of 3, it is 0.5. The threshold is agreed with operations, based on the cost of an outage versus the cost of reviewing an alert.

## Decisions and findings

- **Quotas:** the account only has training quota for GPU instances and none for batch transform. Training used `ml.g5.xlarge` with `tree_method="gpu_hist"`, and bulk inference was done by calling the endpoint in batches. With CPU quota, training would run on `ml.m5.large` and predictions would go through batch transform.
- **Capacity:** GPU training jobs can wait for capacity in small regions. This was solved by stopping the pending jobs and attaching the notebook to the completed job with `Estimator.attach`.
- **Overfitting:** validation AUC drops after round 20. The corrected version uses early stopping, depth 3 and `min_child_weight`; it is compared in section 6 of the notebook.
- **Calibration:** `scale_pos_weight` ranks risk well but inflates the probabilities. To read them as real probabilities, they would need calibration (isotonic or Platt).
- **LLM explanation:** without reference values, `AI_COMPLETE` pointed to the same metric in every alert. With the averages of servers without incidents, it identifies the metric that deviates most from normal. The next step would be to pass it the model's SHAP contributions.
- **Security:** the execution role accesses the bucket through a policy limited to that bucket; in production, any administrator permission would be removed.
- **SDK:** version 2 (`Estimator`), pinned in the notebook; SageMaker Studio ships with version 3 (`ModelTrainer`, `ModelBuilder`).

## Production

SageMaker Pipelines to chain preparation, training, evaluation and registration; manual approval in the Model Registry before deployment; Model Monitor for data drift; scheduled or alert-triggered retraining, orchestrated with Airflow. With real data: prediction N hours ahead with time-window features, labels from the ITSM tool, and time-based validation.

## Cleanup

Endpoint and model deleted at the end; JupyterLab space stopped.
