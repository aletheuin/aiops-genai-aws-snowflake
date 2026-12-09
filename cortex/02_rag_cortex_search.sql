-- RAG sobre documentación técnica con Cortex Search y AI_COMPLETE
-- La evaluación de la recuperación (hit rate@k) está en 03_cortex_python.ipynb:
-- SEARCH_PREVIEW solo admite argumentos constantes, así que no se puede aplicar fila a fila en SQL.
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPUTE_WH;
USE SCHEMA PREP_DEKO.AIOPS;

-- 1. Fragmentos de un runbook
CREATE OR REPLACE TABLE docs_tecnicos (id INT, titulo STRING, servicio STRING, contenido STRING);

INSERT INTO docs_tecnicos VALUES
 (1,'Reinicio de la cola de mensajes','Mensajería','Para reiniciar la cola de mensajes sin perder mensajes, pausa primero los productores desde la consola de administración, espera a que el número de mensajes en vuelo llegue a cero, reinicia el broker con systemctl restart rabbitmq-server y reactiva los productores. Comprueba después que no hay mensajes en la cola de mensajes fallidos.'),
 (2,'Escalado de la API de pólizas','API pólizas','Si la latencia de la API de pólizas supera 2 segundos durante más de 5 minutos, aumenta el número de réplicas del despliegue de 3 a 6 con kubectl scale. Si el problema persiste, revisa el tamaño del pool de conexiones a la base de datos, que por defecto es 50 conexiones.'),
 (3,'Pool de conexiones agotado','Base de datos','Cuando aparecen errores de pool de conexiones lleno, identifica las sesiones bloqueadas con la vista de sesiones activas, finaliza las que lleven más de 10 minutos inactivas y revisa si algún despliegue reciente ha cambiado el tiempo de espera de las conexiones.'),
 (4,'Rotación de certificados TLS','Seguridad','Los certificados TLS se renuevan 30 días antes de caducar. Para una rotación manual, genera el certificado en el gestor de certificados, actualiza el secreto en el clúster y reinicia el ingress. Un certificado caducado provoca errores de acceso en la intranet y en el portal de mediadores.'),
 (5,'Fallos de conexión a la VPN','Red','Si varios usuarios no pueden conectarse a la VPN, comprueba primero el estado del concentrador VPN y el número de licencias en uso, que tiene un límite de 500 conexiones simultáneas. Si el límite está alcanzado, desconecta las sesiones inactivas de más de 8 horas.'),
 (6,'Réplica de lectura con retraso','Base de datos','Un retraso de la réplica de lectura superior a 30 minutos suele deberse a cargas masivas en la base de datos principal. Pospón los procesos batch no críticos y, si el retraso supera 2 horas, redirige las consultas de informes a la base de datos principal en horario valle.'),
 (7,'Caída de la pasarela de pagos','Pagos','Si la pasarela de cobro de recibos no responde, activa el modo de reintento diferido para que los cobros se procesen cuando se recupere, comunica la incidencia al proveedor de pagos y abre una incidencia de prioridad 1. No reintentes cobros manualmente para evitar cargos duplicados.'),
 (8,'Proceso batch de siniestros lento','Batch siniestros','Si el batch nocturno de siniestros tarda más de 3 horas, revisa el consumo de CPU del servidor de procesos y si se están ejecutando cargas en paralelo. El batch debe terminar antes de las 7:00 para que el área de siniestros tenga los datos actualizados.'),
 (9,'Intentos de inicio de sesión sospechosos','Seguridad','Ante un pico de inicios de sesión fallidos desde IPs extranjeras, bloquea los rangos de IP en el firewall, fuerza el cambio de contraseña de las cuentas afectadas y notifica al equipo de seguridad. Conserva los registros durante al menos 90 días para el análisis forense.'),
 (10,'Tabla de auditoría llena','Base de datos','Cuando el espacio de la tabla de auditoría supera el 90 %, archiva en almacenamiento de objetos los registros de más de 12 meses y purga la tabla. Nunca borres registros de auditoría sin archivarlos antes, por obligación regulatoria.'),
 (11,'Saturación del enlace WAN','Red','Si hay cortes en videollamadas de una oficina, revisa la utilización del enlace WAN. Por encima del 85 % de uso, aplica la política de calidad de servicio que prioriza el tráfico de voz y vídeo y limita las descargas de actualizaciones a horario nocturno.'),
 (12,'Despliegue con degradación de rendimiento','Portal clientes','Si tras un despliegue el portal tarda más de lo habitual, compara las métricas antes y después del despliegue. Si la degradación supera el 50 %, haz rollback a la versión anterior con el pipeline de despliegue y abre una incidencia al equipo de desarrollo.');

-- 2. Servicio de búsqueda híbrida (semántica y por palabras clave) con filtro por servicio
CREATE OR REPLACE CORTEX SEARCH SERVICE docs_search
  ON contenido
  ATTRIBUTES servicio, titulo
  WAREHOUSE = COMPUTE_WH
  TARGET_LAG = '1 day'
  AS SELECT id, titulo, servicio, contenido FROM docs_tecnicos;

SHOW CORTEX SEARCH SERVICES;

-- 3. Búsqueda
SELECT PARSE_JSON(
  SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
    'PREP_DEKO.AIOPS.docs_search',
    '{"query": "cómo reinicio la cola sin perder mensajes", "columns": ["titulo", "contenido"], "limit": 3}'
  )
):results AS resultados;

-- Búsqueda semántica con filtro: la consulta no usa las palabras del documento
SELECT PARSE_JSON(
  SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
    'PREP_DEKO.AIOPS.docs_search',
    '{"query": "errores por falta de conexiones", "columns": ["titulo"],
      "filter": {"@eq": {"servicio": "Base de datos"}}, "limit": 3}'
  )
):results AS resultados;

-- 4. RAG: respuesta restringida al contexto recuperado, con cita
WITH ctx AS (
  SELECT PARSE_JSON(SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
    'PREP_DEKO.AIOPS.docs_search',
    '{"query": "la pasarela de cobro no responde, qué hago", "columns": ["titulo", "contenido"], "limit": 3}'
  )):results AS r
)
SELECT AI_COMPLETE('llama3.1-70b',
  'Eres un asistente para el equipo de operaciones de IT. Responde SOLO con la información del contexto. '
  || 'Si el contexto no contiene la respuesta, responde "No tengo información sobre eso en la documentación." y no cites ningún documento. '
  || 'Si respondes con el contexto, termina indicando entre corchetes el título del documento usado. '
  || 'Contexto: ' || r::STRING
  || ' Pregunta: La pasarela de cobro no responde, ¿qué hago?') AS respuesta
FROM ctx;

-- Pregunta fuera del ámbito de la documentación: debe reconocer que no tiene la respuesta
WITH ctx AS (
  SELECT PARSE_JSON(SNOWFLAKE.CORTEX.SEARCH_PREVIEW(
    'PREP_DEKO.AIOPS.docs_search',
    '{"query": "cómo configuro la impresora de la oficina", "columns": ["titulo", "contenido"], "limit": 3}'
  )):results AS r
)
SELECT AI_COMPLETE('llama3.1-70b',
  'Eres un asistente para el equipo de operaciones de IT. Responde SOLO con la información del contexto. '
  || 'Si el contexto no contiene la respuesta, responde "No tengo información sobre eso en la documentación." y no cites ningún documento. '
  || 'Si respondes con el contexto, termina indicando entre corchetes el título del documento usado. '
  || 'Contexto: ' || r::STRING
  || ' Pregunta: ¿Cómo configuro la impresora de la oficina?') AS respuesta
FROM ctx;

-- 5. El servicio tiene coste mientras está activo
ALTER CORTEX SEARCH SERVICE docs_search SUSPEND SERVING;
-- DROP CORTEX SEARCH SERVICE docs_search;
