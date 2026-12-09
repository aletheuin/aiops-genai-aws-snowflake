# Amazon Bedrock

**Estado:** hecho. API Converse, Knowledge Base sobre runbooks con citas, Guardrails y evaluación de la recuperación, en `eu-north-1`.

| Fichero | Contenido |
|---|---|
| `runbooks/` | 12 fragmentos de runbook en Markdown, cada uno con su `.metadata.json` (id, título, servicio) para filtrar y evaluar |
| `01_converse.py` | Clasificación y causa probable de una incidencia con la API Converse |
| `02_kb_rag_guardrail.py` | RAG con la Knowledge Base, plantilla de prompt en español y guardrail; muestra citas y acción del guardrail |
| `03_rag_evaluacion_guardrails.ipynb` | Hit rate@k, pruebas de RAG con guardrail y Converse con guardrail |
| `guardrail_gr-operaciones-it.md` | Configuración del guardrail y resultados de las pruebas |

## Arquitectura

```
runbooks (S3) ──► Knowledge Base ──► Titan Text Embeddings V2 ──► Amazon S3 Vectors
                        │
pregunta ──► Guardrail (entrada) ──► recuperación (top 3) ──► Nova Lite + plantilla en español
                                                                  │
                                         Guardrail (salida, grounding) ──► respuesta con citas
```

## Configuración

| Elemento | Elección | Motivo |
|---|---|---|
| Región | `eu-north-1` | Región del proyecto de AWS; fuera de ella las cuotas son 0 |
| Modelos | Perfiles de inferencia `eu.amazon.nova-micro-v1:0` y `eu.amazon.nova-lite-v1:0` | Inferencia entre regiones europeas |
| Embeddings | Titan Text Embeddings V2, 1024 dimensiones | Disponible en la región y multilingüe |
| Almacén vectorial | Amazon S3 Vectors | Coste por almacenamiento y consulta, sin coste por hora |
| Prompt | Plantilla propia en español | La plantilla por defecto responde en inglés y añade citas aunque no haya respuesta |

## Resultados

| Prueba | Resultado |
|---|---|
| Recuperación, 10 preguntas reformuladas | Hit rate@1 100 %, hit rate@3 100 % (Cortex Search: 90 % y 100 %) |
| Pregunta fuera de ámbito | «No tengo información sobre eso en la documentación.», sin citas |
| Guardrail | Ver `guardrail_gr-operaciones-it.md` |
| Converse, Nova Micro frente a Nova Lite | Los dos aciertan la categoría; Nova Lite es más directo (46 frente a 73 tokens de salida). Sin contexto, la «causa» repite el síntoma |

La comparación con Cortex no es del todo homogénea: en Bedrock cada documento incluye el título y el servicio en el texto indexado, mientras que en Cortex Search solo se indexó el contenido. Con 10 preguntas, la diferencia es de una sola pregunta.

## Ejecución

```bash
pip install boto3 pandas
export AWS_REGION=eu-north-1
export KB_ID=<ID de la Knowledge Base>
export GUARDRAIL_ID=<ID del guardrail>
python 02_kb_rag_guardrail.py
```

## Limpieza

Borrar la Knowledge Base y el índice de S3 Vectors cuando ya no se necesiten. El guardrail no tiene coste mientras no se use.

## Siguientes pasos

- Agente con AgentCore que use la Knowledge Base y Cortex Analyst como herramientas.
- Evaluación de la fidelidad de las respuestas con un LLM como juez.
