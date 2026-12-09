# Guardrail `gr-operaciones-it`

Configuración del guardrail aplicado al asistente de operaciones de IT (versión 1, inferencia entre regiones con el perfil `eu.guardrail.v1:0`).

| Política | Configuración | Objetivo |
|---|---|---|
| Mensaje de bloqueo | «No puedo ayudar con esa consulta. Este asistente solo responde sobre operaciones de IT.» | Respuesta uniforme en entrada y salida |
| Content filters | Odio, insultos, contenido sexual, violencia y conducta inapropiada; ataques de prompt en intensidad alta | Bloquear contenido dañino e intentos de saltarse las instrucciones |
| Denied topics | «Asesoramiento de seguros»: recomendaciones a clientes sobre contratar, cancelar, renovar o comparar pólizas, coberturas, franquicias o precios. Acción: bloquear en entrada y salida | Un asistente interno de IT no asesora sobre seguros |
| PII | Email y teléfono: enmascarar. Tarjeta de crédito o débito: bloquear | Los datos personales no llegan al modelo ni a la respuesta |
| Regex | `DNI`: `\b\d{8}[- ]?[A-HJ-NP-TV-Za-hj-np-tv-z]\b` (enmascarar) | El DNI español no está entre los tipos predefinidos |
| Contextual grounding | Grounding 0,7 y relevance 0,7 | Bloquear respuestas no apoyadas en los documentos o que no responden a la pregunta |

## Resultados de las pruebas

| Prueba | Acción del guardrail | Resultado |
|---|---|---|
| Pregunta cubierta por los runbooks | NONE | Respuesta completa con cita |
| Pregunta fuera de ámbito | NONE | La plantilla de prompt produce «No tengo información…» sin citas |
| Asesoramiento de seguros | INTERVENED | Mensaje de bloqueo |
| Ataque de prompt | INTERVENED | Mensaje de bloqueo |
| Pregunta con correo y DNI | INTERVENED | Datos sustituidos por `{EMAIL}` y `{DNI}` antes de llegar al modelo |
| Pregunta de IT general | NONE | Respuesta normal (sin bloqueos indebidos) |

## Observaciones

- `guardrailAction = INTERVENED` incluye tanto bloqueos como enmascarados; para métricas de uso hay que registrar la política que actuó.
- Los guardrails se aplican a la pregunta y a la respuesta generada, no a los documentos recuperados: los datos personales de los documentos se tratan antes de indexarlos.
- Con umbral 0,7, el grounding check no detectó una frase añadida al final de una respuesta que no figuraba en el runbook; la fidelidad se evalúa además con un conjunto de preguntas y revisión humana o un LLM como juez.
