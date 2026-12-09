# Snowflake Cortex AI

| Fichero | Contenido |
|---|---|
| `00_entorno.sql` | Warehouse, límite de consumo, base de datos y comprobación de Cortex AI |
| `01_aiops_clasificacion.sql` | Clasificación y resumen de incidencias con `AI_CLASSIFY` y `AI_COMPLETE`; exactitud y matriz de confusión |
| `02_rag_cortex_search.sql` | RAG sobre un runbook con Cortex Search: búsqueda híbrida, filtro por servicio y respuesta con cita |
| `03_cortex_python.ipynb` | Las dos pruebas en Snowpark Python, con evaluación de la clasificación y de la recuperación |
| `03_cortex_python.py` | El mismo código que el notebook, como script |
| `04_finops_cortex_analyst.sql` | Costes cloud, vista semántica con reglas de negocio y validación de las preguntas en lenguaje natural de Cortex Analyst |

## Resultados

| Prueba | Métrica | Resultado |
|---|---|---|
| Clasificación de 18 incidencias (zero-shot) | Exactitud | _completar_ |
| Recuperación en 10 preguntas reformuladas | Hit rate@1 | 90 % |
| Recuperación en 10 preguntas reformuladas | Hit rate@3 | 100 % |
| Pregunta fuera de la documentación | Respuesta | Reconoce que no tiene la información |
| Cortex Analyst, 5 preguntas de FinOps | SQL correcto | 5 de 5 tras añadir reglas a la vista semántica |

## Decisiones

- **SQL y Python:** las funciones de Cortex se ejecutan en el motor de Snowflake desde los dos lenguajes. SQL para transformar columnas; Python para funciones reutilizables, evaluación con pandas e integración en aplicaciones.
- **`AI_COMPLETE` por SQL parametrizado en Python:** el SDK `snowflake.cortex.complete` llama al API REST de Cortex, que devolvía 403 desde el notebook. La llamada SQL se ejecuta en el motor y respeta los permisos por rol.
- **Respuesta fuera de ámbito:** la búsqueda siempre devuelve los fragmentos más parecidos, aunque no sean relevantes. El prompt obliga a reconocer cuándo no hay respuesta y a no citar en ese caso; en producción se añadiría un umbral de relevancia o un paso de verificación.
- **Capa semántica en Cortex Analyst:** el modelo arrastraba el periodo de preguntas anteriores y agrupaba semanas incompletas. Se resolvió con reglas en `AI_SQL_GENERATION` (periodo por defecto, "este mes" según los datos, aviso de periodos incompletos) y consultas verificadas para las preguntas frecuentes.
- **Coste:** el servicio de Cortex Search se suspende al terminar (`SUSPEND SERVING`) y los resultados de los LLM se guardan en tablas para no repetir la inferencia.
