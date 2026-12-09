# Amazon SageMaker

**Estado:** hecho. Ciclo completo de un clasificador de incidencias: datos en S3, training job, Model Registry, endpoint, evaluación, predicciones en Snowflake y explicación con Cortex AI.

| Fichero | Contenido |
|---|---|
| `01_ciclo_completo_xgboost.ipynb` | Datos sintéticos, training job con XGBoost, registro, endpoint, evaluación con umbrales, predicciones a S3 y comparación de configuraciones contra el sobreajuste |
| `02_snowflake_predicciones.sql` | Carga de las predicciones en Snowflake y explicación de las alertas con `AI_COMPLETE` |

## Flujo

```
métricas sintéticas ──► S3 (train / validation / histórico)
                          │
              training job XGBoost (ml.g5.xlarge) ──► Model Registry (deko-incidencias, v1)
                          │
              endpoint (ml.m5.large): validación + métricas nuevas por lotes ──► borrado
                          │
              predicciones ──► S3 ──► Snowflake (COPY INTO) ──► AI_COMPLETE explica las alertas
```

## Problema

Clasificación binaria: probabilidad de incidencia de un servidor a partir de CPU, memoria, latencia y errores 5xx. 5.000 observaciones con un 15 % de incidencias y ruido en la etiqueta. `scale_pos_weight` compensa el desequilibrio de clases.

## Resultados

| Métrica | Valor |
|---|---|
| AUC de validación (150 rondas) | 0,848 |
| Mejor AUC de validación (ronda ≈20) | 0,861 |
| AUC de entrenamiento (ronda 150) | 0,968 |

| Umbral | Incidencias detectadas | Incidencias perdidas | Falsas alarmas | Precisión |
|---|---|---|---|---|
| 0,3 | 81 % | 42 | 253 | 0,41 |
| 0,5 | 71 % | 64 | 128 | 0,55 |
| 0,7 | 54 % | 100 | 60 | 0,67 |

Con un coste de 10 por incidencia perdida y 1 por falsa alarma, el umbral de menor coste es 0,3 (673 frente a 768 con 0,5); con un coste de 3, es 0,5. El umbral se acuerda con operaciones según el coste de una caída frente al de revisar una alerta.

## Decisiones y hallazgos

- **Cuotas:** la cuenta solo tiene cuota de entrenamiento en instancias con GPU y ninguna de batch transform. El entrenamiento usó `ml.g5.xlarge` con `tree_method="gpu_hist"` y la inferencia masiva se hizo llamando al endpoint por lotes. Con cuota de CPU, se entrenaría en `ml.m5.large` y las predicciones irían por batch transform.
- **Capacidad:** los training jobs con GPU pueden quedarse esperando capacidad en regiones pequeñas; se resolvió parando los jobs pendientes y vinculando el notebook al job completado con `Estimator.attach`.
- **Sobreajuste:** el AUC de validación cae a partir de la ronda 20. La versión corregida usa early stopping, profundidad 3 y `min_child_weight`; se compara en la sección 6 del notebook.
- **Calibración:** `scale_pos_weight` ordena bien el riesgo, pero infla las probabilidades. Para interpretarlas como probabilidades reales habría que calibrarlas (isotónica o Platt).
- **Explicación con LLM:** sin valores de referencia, `AI_COMPLETE` señalaba la misma métrica en todas las alertas. Con las medias de los servidores sin incidencias, identifica la métrica que más se aleja de lo normal. El siguiente paso sería pasarle las contribuciones SHAP del modelo.
- **Seguridad:** el rol de ejecución tiene acceso al bucket con una política limitada a ese bucket; en producción se retiraría cualquier permiso de administrador.
- **SDK:** versión 2 (`Estimator`), fijada en el notebook; SageMaker Studio trae la versión 3 (`ModelTrainer`, `ModelBuilder`).

## Producción

SageMaker Pipelines para encadenar preparación, entrenamiento, evaluación y registro; aprobación manual en el Model Registry antes de desplegar; Model Monitor para la deriva de datos; reentrenamiento programado o por alerta, orquestado con Airflow. Con datos reales: predicción a N horas con variables de ventana temporal, etiquetas de la herramienta ITSM y validación temporal.

## Limpieza

Endpoint y modelo borrados al terminar; espacio de JupyterLab detenido.
