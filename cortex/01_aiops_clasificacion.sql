-- AIOps: clasificación y resumen de incidencias de IT con Cortex AI, y evaluación del resultado
USE ROLE ACCOUNTADMIN;
USE WAREHOUSE COMPUTE_WH;
USE SCHEMA PREP_DEKO.AIOPS;

-- 1. Incidencias de ejemplo con su categoría real
CREATE OR REPLACE TABLE incidencias (
  id INT, fecha DATE, servicio STRING, descripcion STRING, categoria_real STRING
);

INSERT INTO incidencias VALUES
 (1,'2026-11-02','Portal clientes','El portal tarda más de 30 segundos en cargar desde el despliegue de anoche','Rendimiento'),
 (2,'2026-11-03','API pólizas','Errores 500 intermitentes al consultar pólizas; el pool de conexiones a la base de datos está lleno','Base de datos'),
 (3,'2026-11-03','VPN','Varios usuarios no pueden conectarse a la VPN desde casa','Red'),
 (4,'2026-11-04','App móvil','La app no abre para ningún usuario; el servicio de autenticación devuelve timeout','Caída de servicio'),
 (5,'2026-11-04','Correo','Varios empleados reciben correos que suplantan al departamento de RRHH pidiendo credenciales','Seguridad'),
 (6,'2026-11-05','Data warehouse','La carga nocturna de siniestros falla por bloqueos en la tabla de pagos','Base de datos'),
 (7,'2026-11-05','Portal mediadores','El portal de mediadores devuelve error 503 a todos los usuarios desde las 9:00','Caída de servicio'),
 (8,'2026-11-06','CRM','Las búsquedas de clientes tardan más de un minuto en horas punta','Rendimiento'),
 (9,'2026-11-06','Oficina Madrid','Pérdida de conectividad en la planta 3; el switch principal no responde','Red'),
 (10,'2026-11-07','Servidores','El antivirus detecta un ejecutable sospechoso en un servidor de ficheros','Seguridad'),
 (11,'2026-11-08','API tarificación','El tiempo de respuesta del cotizador sube de 200 ms a 4 s tras escalar el tráfico','Rendimiento'),
 (12,'2026-11-08','Base de datos pólizas','La réplica de lectura acumula más de 2 horas de retraso','Base de datos'),
 (13,'2026-11-09','Pagos','La pasarela de cobro de recibos está completamente caída','Caída de servicio'),
 (14,'2026-11-10','Firewall','Se detectan miles de intentos de inicio de sesión fallidos desde IPs extranjeras','Seguridad'),
 (15,'2026-11-10','Oficina Barcelona','Alta latencia y cortes en las videollamadas por saturación del enlace WAN','Red'),
 (16,'2026-11-11','Batch siniestros','El proceso batch de siniestros tarda el triple que la semana pasada por consumo de CPU al 100 %','Rendimiento'),
 (17,'2026-11-12','Base de datos clientes','El espacio de la tabla de auditoría ha llegado al 98 % y las inserciones empiezan a fallar','Base de datos'),
 (18,'2026-11-12','Intranet','Un certificado TLS caducado impide acceder a la intranet','Seguridad');

-- 2. Clasificación zero-shot
SELECT id, descripcion, categoria_real,
  AI_CLASSIFY(descripcion,
    ['Rendimiento', 'Caída de servicio', 'Base de datos', 'Red', 'Seguridad']
  ):labels[0]::STRING AS categoria_llm
FROM incidencias;

-- 3. Clasificación y resumen con causa probable, guardados en tabla para no repetir la inferencia
CREATE OR REPLACE TABLE incidencias_enriquecidas AS
SELECT id, servicio, descripcion, categoria_real,
  AI_CLASSIFY(descripcion,
    ['Rendimiento', 'Caída de servicio', 'Base de datos', 'Red', 'Seguridad']
  ):labels[0]::STRING AS categoria_llm,
  AI_COMPLETE('llama3.1-70b',
    'Eres un ingeniero de operaciones de IT. Resume en una frase esta incidencia y '
    || 'propón la causa raíz más probable. Responde en español, máximo 40 palabras: '
    || descripcion) AS resumen_causa
FROM incidencias;

SELECT * FROM incidencias_enriquecidas;

-- 4. Evaluación: exactitud y matriz de confusión
SELECT ROUND(AVG(IFF(categoria_llm = categoria_real, 1, 0)) * 100, 1) AS exactitud_pct
FROM incidencias_enriquecidas;

SELECT categoria_real, categoria_llm, COUNT(*) AS n
FROM incidencias_enriquecidas
GROUP BY 1, 2
ORDER BY 1, 2;

-- 5. Consumo de las funciones de IA (la vista puede tardar en reflejar las llamadas)
SELECT *
FROM SNOWFLAKE.ACCOUNT_USAGE.CORTEX_AI_FUNCTIONS_USAGE_HISTORY
ORDER BY 1 DESC
LIMIT 20;
