# %% [markdown]
# # AIOps con Snowflake Cortex AI desde Python (Snowpark)
#
# Dos pruebas de concepto sobre incidencias de IT, escritas con Snowpark Python:
#
# 1. **Clasificación y resumen de incidencias** con `AI_CLASSIFY` y `AI_COMPLETE`, y evaluación con exactitud y matriz de confusión.
# 2. **RAG sobre documentación técnica** con Cortex Search: búsqueda híbrida, respuesta con cita y evaluación de la recuperación (hit rate@3).
#
# **Requisitos**
#
# - Funciones de IA de Cortex activadas en la cuenta.
# - Base de datos `PREP_DEKO` y warehouse `COMPUTE_WH`.
# - En un Snowflake Notebook: paquetes `snowflake-ml-python` y `snowflake` (para `snowflake.core`) añadidos desde el menú **Packages**.
# - En local: `pip install snowflake-snowpark-python snowflake-ml-python snowflake pandas` y las variables de entorno `SNOWFLAKE_ACCOUNT`, `SNOWFLAKE_USER` y `SNOWFLAKE_PASSWORD`.

# %%
import os
import json
import time
import pandas as pd
from snowflake.snowpark import Session
from snowflake.snowpark.functions import col, lit, concat, call_function, array_construct
from snowflake.snowpark.types import StringType, DateType

try:
    # Dentro de un Snowflake Notebook
    from snowflake.snowpark.context import get_active_session
    session = get_active_session()
except Exception:
    # Ejecución local
    session = Session.builder.configs({
        "account": os.environ["SNOWFLAKE_ACCOUNT"],
        "user": os.environ["SNOWFLAKE_USER"],
        "password": os.environ["SNOWFLAKE_PASSWORD"],
        "role": "ACCOUNTADMIN",
        "warehouse": "COMPUTE_WH",
    }).create()

session.sql("CREATE DATABASE IF NOT EXISTS PREP_DEKO").collect()
session.sql("CREATE SCHEMA IF NOT EXISTS PREP_DEKO.AIOPS").collect()
session.use_warehouse("COMPUTE_WH")
session.use_database("PREP_DEKO")
session.use_schema("AIOPS")

MODELO = "llama3.1-70b"   # cambiar por otro modelo de Cortex si no está disponible en la región
print(session.get_current_database(), session.get_current_schema(), session.get_current_warehouse())

# %% [markdown]
# ## Parte 1 · Clasificación y resumen de incidencias
#
# ### 1.1 Datos de ejemplo
#
# Incidencias inventadas con su categoría real, que sirve para medir el acierto del LLM.

# %%
incidencias = [
    (1, "2026-11-02", "Portal clientes", "El portal tarda más de 30 segundos en cargar desde el despliegue de anoche", "Rendimiento"),
    (2, "2026-11-03", "API pólizas", "Errores 500 intermitentes al consultar pólizas; el pool de conexiones a la base de datos está lleno", "Base de datos"),
    (3, "2026-11-03", "VPN", "Varios usuarios no pueden conectarse a la VPN desde casa", "Red"),
    (4, "2026-11-04", "App móvil", "La app no abre para ningún usuario; el servicio de autenticación devuelve timeout", "Caída de servicio"),
    (5, "2026-11-04", "Correo", "Varios empleados reciben correos que suplantan al departamento de RRHH pidiendo credenciales", "Seguridad"),
    (6, "2026-11-05", "Data warehouse", "La carga nocturna de siniestros falla por bloqueos en la tabla de pagos", "Base de datos"),
    (7, "2026-11-05", "Portal mediadores", "El portal de mediadores devuelve error 503 a todos los usuarios desde las 9:00", "Caída de servicio"),
    (8, "2026-11-06", "CRM", "Las búsquedas de clientes tardan más de un minuto en horas punta", "Rendimiento"),
    (9, "2026-11-06", "Oficina Madrid", "Pérdida de conectividad en la planta 3; el switch principal no responde", "Red"),
    (10, "2026-11-07", "Servidores", "El antivirus detecta un ejecutable sospechoso en un servidor de ficheros", "Seguridad"),
    (11, "2026-11-08", "API tarificación", "El tiempo de respuesta del cotizador sube de 200 ms a 4 s tras escalar el tráfico", "Rendimiento"),
    (12, "2026-11-08", "Base de datos pólizas", "La réplica de lectura acumula más de 2 horas de retraso", "Base de datos"),
    (13, "2026-11-09", "Pagos", "La pasarela de cobro de recibos está completamente caída", "Caída de servicio"),
    (14, "2026-11-10", "Firewall", "Se detectan miles de intentos de inicio de sesión fallidos desde IPs extranjeras", "Seguridad"),
    (15, "2026-11-10", "Oficina Barcelona", "Alta latencia y cortes en las videollamadas por saturación del enlace WAN", "Red"),
    (16, "2026-11-11", "Batch siniestros", "El proceso batch de siniestros tarda el triple que la semana pasada por consumo de CPU al 100 %", "Rendimiento"),
    (17, "2026-11-12", "Base de datos clientes", "El espacio de la tabla de auditoría ha llegado al 98 % y las inserciones empiezan a fallar", "Base de datos"),
    (18, "2026-11-12", "Intranet", "Un certificado TLS caducado impide acceder a la intranet", "Seguridad"),
]

df_inc = session.create_dataframe(
    incidencias, schema=["ID", "FECHA", "SERVICIO", "DESCRIPCION", "CATEGORIA_REAL"]
).with_column("FECHA", col("FECHA").cast(DateType()))

df_inc.write.save_as_table("INCIDENCIAS_PY", mode="overwrite")
session.table("INCIDENCIAS_PY").show(5)

# %% [markdown]
# ### 1.2 Clasificar y resumir con el API de DataFrames
#
# `AI_CLASSIFY` y `AI_COMPLETE` se aplican como columnas del DataFrame: Snowpark genera el SQL y se ejecuta en Snowflake, sin traer los datos a Python. El resultado se guarda en una tabla para no volver a pagar la inferencia en cada consulta.

# %%
CATEGORIAS = ["Rendimiento", "Caída de servicio", "Base de datos", "Red", "Seguridad"]

prompt_resumen = concat(
    lit("Eres un ingeniero de operaciones de IT. Resume en una frase esta incidencia y "
        "propón la causa raíz más probable. Responde en español, máximo 40 palabras: "),
    col("DESCRIPCION"),
)

df_enriquecido = (
    session.table("INCIDENCIAS_PY")
    .with_column(
        "CATEGORIA_LLM",
        call_function("AI_CLASSIFY", col("DESCRIPCION"),
                      array_construct(*[lit(c) for c in CATEGORIAS]))["labels"][0].cast(StringType()),
    )
    .with_column("RESUMEN_CAUSA", call_function("AI_COMPLETE", lit(MODELO), prompt_resumen))
)

df_enriquecido.write.save_as_table("INCIDENCIAS_ENRIQUECIDAS_PY", mode="overwrite")

resultado = session.table("INCIDENCIAS_ENRIQUECIDAS_PY").to_pandas()
resultado[["ID", "DESCRIPCION", "CATEGORIA_REAL", "CATEGORIA_LLM", "RESUMEN_CAUSA"]]

# %% [markdown]
# ### 1.3 Evaluación
#
# Exactitud global, matriz de confusión e incidencias mal clasificadas.

# %%
exactitud = (resultado["CATEGORIA_REAL"] == resultado["CATEGORIA_LLM"]).mean()
print(f"Exactitud: {exactitud:.1%} sobre {len(resultado)} incidencias")

matriz = pd.crosstab(resultado["CATEGORIA_REAL"], resultado["CATEGORIA_LLM"],
                     rownames=["Real"], colnames=["LLM"])
print(matriz)

errores = resultado.loc[resultado["CATEGORIA_REAL"] != resultado["CATEGORIA_LLM"],
                        ["ID", "DESCRIPCION", "CATEGORIA_REAL", "CATEGORIA_LLM"]]
errores

# %%
# Métricas por clase (si scikit-learn está disponible en el entorno)
try:
    from sklearn.metrics import classification_report
    print(classification_report(resultado["CATEGORIA_REAL"], resultado["CATEGORIA_LLM"], zero_division=0))
except ImportError:
    print("scikit-learn no está instalado; se omite el informe por clase.")

# %% [markdown]
# ### 1.4 Informe para operaciones con una sola llamada al LLM
#
# Además de aplicar el modelo fila a fila, se puede hacer una única llamada desde Python con una función auxiliar sobre `AI_COMPLETE`, por ejemplo para generar un resumen de todas las incidencias de una categoría.

# %%
def completar(prompt, modelo=MODELO):
    """Llama a AI_COMPLETE con SQL parametrizado; se ejecuta en el motor de Snowflake."""
    r = session.sql("SELECT AI_COMPLETE(?, ?) AS R", params=[modelo, prompt]).collect()[0]["R"]
    # AI_COMPLETE devuelve el texto como cadena JSON (entre comillas y con caracteres escapados)
    try:
        return json.loads(r) if isinstance(r, str) and r.startswith('"') else r
    except json.JSONDecodeError:
        return r

categoria = "Base de datos"
textos = resultado.loc[resultado["CATEGORIA_LLM"] == categoria, "DESCRIPCION"].tolist()

prompt_informe = (
    f"Estas son las incidencias de la categoría '{categoria}' de la última semana:\n- "
    + "\n- ".join(textos)
    + "\n\nRedacta para el responsable de operaciones un informe de 4 líneas: patrón común, "
      "riesgo principal y dos acciones preventivas. Responde en español."
)

print(completar(prompt_informe))

# %% [markdown]
# ## Parte 2 · RAG sobre documentación técnica con Cortex Search
#
# ### 2.1 Fragmentos de un runbook

# %%
docs = [
    (1, "Reinicio de la cola de mensajes", "Mensajería", "Para reiniciar la cola de mensajes sin perder mensajes, pausa primero los productores desde la consola de administración, espera a que el número de mensajes en vuelo llegue a cero, reinicia el broker con systemctl restart rabbitmq-server y reactiva los productores. Comprueba después que no hay mensajes en la cola de mensajes fallidos."),
    (2, "Escalado de la API de pólizas", "API pólizas", "Si la latencia de la API de pólizas supera 2 segundos durante más de 5 minutos, aumenta el número de réplicas del despliegue de 3 a 6 con kubectl scale. Si el problema persiste, revisa el tamaño del pool de conexiones a la base de datos, que por defecto es 50 conexiones."),
    (3, "Pool de conexiones agotado", "Base de datos", "Cuando aparecen errores de pool de conexiones lleno, identifica las sesiones bloqueadas con la vista de sesiones activas, finaliza las que lleven más de 10 minutos inactivas y revisa si algún despliegue reciente ha cambiado el tiempo de espera de las conexiones."),
    (4, "Rotación de certificados TLS", "Seguridad", "Los certificados TLS se renuevan 30 días antes de caducar. Para una rotación manual, genera el certificado en el gestor de certificados, actualiza el secreto en el clúster y reinicia el ingress. Un certificado caducado provoca errores de acceso en la intranet y en el portal de mediadores."),
    (5, "Fallos de conexión a la VPN", "Red", "Si varios usuarios no pueden conectarse a la VPN, comprueba primero el estado del concentrador VPN y el número de licencias en uso, que tiene un límite de 500 conexiones simultáneas. Si el límite está alcanzado, desconecta las sesiones inactivas de más de 8 horas."),
    (6, "Réplica de lectura con retraso", "Base de datos", "Un retraso de la réplica de lectura superior a 30 minutos suele deberse a cargas masivas en la base de datos principal. Pospón los procesos batch no críticos y, si el retraso supera 2 horas, redirige las consultas de informes a la base de datos principal en horario valle."),
    (7, "Caída de la pasarela de pagos", "Pagos", "Si la pasarela de cobro de recibos no responde, activa el modo de reintento diferido para que los cobros se procesen cuando se recupere, comunica la incidencia al proveedor de pagos y abre una incidencia de prioridad 1. No reintentes cobros manualmente para evitar cargos duplicados."),
    (8, "Proceso batch de siniestros lento", "Batch siniestros", "Si el batch nocturno de siniestros tarda más de 3 horas, revisa el consumo de CPU del servidor de procesos y si se están ejecutando cargas en paralelo. El batch debe terminar antes de las 7:00 para que el área de siniestros tenga los datos actualizados."),
    (9, "Intentos de inicio de sesión sospechosos", "Seguridad", "Ante un pico de inicios de sesión fallidos desde IPs extranjeras, bloquea los rangos de IP en el firewall, fuerza el cambio de contraseña de las cuentas afectadas y notifica al equipo de seguridad. Conserva los registros durante al menos 90 días para el análisis forense."),
    (10, "Tabla de auditoría llena", "Base de datos", "Cuando el espacio de la tabla de auditoría supera el 90 %, archiva en almacenamiento de objetos los registros de más de 12 meses y purga la tabla. Nunca borres registros de auditoría sin archivarlos antes, por obligación regulatoria."),
    (11, "Saturación del enlace WAN", "Red", "Si hay cortes en videollamadas de una oficina, revisa la utilización del enlace WAN. Por encima del 85 % de uso, aplica la política de calidad de servicio que prioriza el tráfico de voz y vídeo y limita las descargas de actualizaciones a horario nocturno."),
    (12, "Despliegue con degradación de rendimiento", "Portal clientes", "Si tras un despliegue el portal tarda más de lo habitual, compara las métricas antes y después del despliegue. Si la degradación supera el 50 %, haz rollback a la versión anterior con el pipeline de despliegue y abre una incidencia al equipo de desarrollo."),
]

session.create_dataframe(docs, schema=["ID", "TITULO", "SERVICIO", "CONTENIDO"]) \
    .write.save_as_table("DOCS_TECNICOS_PY", mode="overwrite")
print(session.table("DOCS_TECNICOS_PY").count(), "fragmentos cargados")

# %% [markdown]
# ### 2.2 Servicio de Cortex Search
#
# El servicio indexa la columna `CONTENIDO` (búsqueda semántica y por palabras clave) y permite filtrar por `SERVICIO`. `TARGET_LAG = '1 day'` evita reindexaciones frecuentes. La indexación inicial tarda uno o dos minutos.

# %%
session.sql("""
CREATE OR REPLACE CORTEX SEARCH SERVICE DOCS_SEARCH_PY
  ON CONTENIDO
  ATTRIBUTES SERVICIO, TITULO
  WAREHOUSE = COMPUTE_WH
  TARGET_LAG = '1 day'
  AS SELECT ID, TITULO, SERVICIO, CONTENIDO FROM DOCS_TECNICOS_PY
""").collect()

time.sleep(60)
session.sql("SHOW CORTEX SEARCH SERVICES LIKE 'DOCS_SEARCH_PY'").to_pandas()

# %% [markdown]
# ### 2.3 Función de búsqueda
#
# Usa el API de Python `snowflake.core`. Si el paquete no está disponible, recurre a la función SQL `SEARCH_PREVIEW`.

# %%
SERVICIO_BUSQUEDA = "PREP_DEKO.AIOPS.DOCS_SEARCH_PY"

def buscar(consulta, limite=3, columnas=("ID", "TITULO", "CONTENIDO"), filtro=None):
    """Devuelve una lista de diccionarios con los fragmentos más relevantes."""
    try:
        from snowflake.core import Root
        bd, esquema, nombre = SERVICIO_BUSQUEDA.split(".")
        svc = Root(session).databases[bd].schemas[esquema].cortex_search_services[nombre]
        kwargs = {"query": consulta, "columns": list(columnas), "limit": limite}
        if filtro:
            kwargs["filter"] = filtro
        return svc.search(**kwargs).results
    except ImportError:
        cuerpo = {"query": consulta, "columns": list(columnas), "limit": limite}
        if filtro:
            cuerpo["filter"] = filtro
        fila = session.sql(
            "SELECT SNOWFLAKE.CORTEX.SEARCH_PREVIEW(?, ?) AS R",
            params=[SERVICIO_BUSQUEDA, json.dumps(cuerpo)],
        ).collect()[0]
        return json.loads(fila["R"])["results"]

def ver(resultados):
    return pd.DataFrame(resultados)

ver(buscar("cómo reinicio la cola sin perder mensajes"))

# %%
# Búsqueda semántica con filtro: la consulta no usa las palabras del documento
ver(buscar("errores por falta de conexiones", filtro={"@eq": {"SERVICIO": "Base de datos"}}))

# %% [markdown]
# ### 2.4 RAG: recuperar, generar y citar
#
# El prompt obliga a responder solo con el contexto recuperado, a citar el título y a reconocer cuándo la documentación no cubre la pregunta.

# %%
def responder(pregunta, limite=3):
    fragmentos = buscar(pregunta, limite=limite, columnas=("ID", "TITULO", "CONTENIDO"))
    contexto = "\n\n".join(f"[{f['TITULO']}] {f['CONTENIDO']}" for f in fragmentos)
    prompt = (
        "Eres un asistente para el equipo de operaciones de IT. Responde SOLO con la información del contexto. "
        "Si el contexto no contiene la respuesta, responde exactamente: "
        "'No tengo información sobre eso en la documentación.' y no cites ningún documento. "
        "Si respondes con el contexto, termina indicando entre corchetes el título del documento usado.\n\n"
        f"Contexto:\n{contexto}\n\nPregunta: {pregunta}"
    )
    respuesta = completar(prompt)
    return respuesta, [f["TITULO"] for f in fragmentos]

for pregunta in ["La pasarela de cobro no responde, ¿qué hago?",
                 "¿Cómo configuro la impresora de la oficina?"]:
    respuesta, fuentes = responder(pregunta)
    print(f"PREGUNTA: {pregunta}\nRESPUESTA: {respuesta}\nFRAGMENTOS RECUPERADOS: {fuentes}\n")

# %% [markdown]
# ### 2.5 Evaluación de la recuperación (hit rate@3)
#
# Para cada pregunta se comprueba si el documento esperado está entre los tres primeros resultados. Las preguntas usan palabras distintas a las del runbook.

# %%
eval_rag = pd.DataFrame([
    ("cómo vacío la cola sin que se pierdan mensajes", 1),
    ("la API de pólizas va muy lenta", 2),
    ("hay demasiadas sesiones abiertas en la base de datos", 3),
    ("ha caducado un certificado", 4),
    ("la gente no puede entrar en la VPN", 5),
    ("la réplica va muy retrasada", 6),
    ("no se pueden cobrar los recibos", 7),
    ("el proceso nocturno de siniestros no acaba", 8),
    ("ataque de fuerza bruta en el login", 9),
    ("se está llenando el espacio de auditoría", 10),
], columns=["pregunta", "id_esperado"])

eval_rag["ids_top3"] = eval_rag["pregunta"].apply(
    lambda q: [int(r["ID"]) for r in buscar(q, limite=3, columnas=("ID",))]
)
eval_rag["acierto_top3"] = eval_rag.apply(lambda r: r["id_esperado"] in r["ids_top3"], axis=1)
eval_rag["acierto_top1"] = eval_rag.apply(lambda r: r["ids_top3"][:1] == [r["id_esperado"]], axis=1)

print(f"Hit rate@1: {eval_rag['acierto_top1'].mean():.0%}")
print(f"Hit rate@3: {eval_rag['acierto_top3'].mean():.0%}")

# El visor de Snowflake no muestra bien las listas de Python: se convierten a texto
eval_rag["ids_top3"] = eval_rag["ids_top3"].apply(lambda ids: ", ".join(map(str, ids)))
eval_rag

# %% [markdown]
# Preguntas en las que el documento esperado no sale en primera posición: suelen ser casos de vocabulario compartido entre documentos, donde un paso de reranking ayudaría.

# %%
fallos_top1 = eval_rag[~eval_rag["acierto_top1"]].copy()
titulos = session.table("DOCS_TECNICOS_PY").select("ID", "TITULO").to_pandas().set_index("ID")["TITULO"]
fallos_top1["documento_esperado"] = fallos_top1["id_esperado"].map(titulos)
fallos_top1["primer_resultado"] = fallos_top1["ids_top3"].str.split(", ").str[0].astype(int).map(titulos)
fallos_top1[["pregunta", "documento_esperado", "primer_resultado", "ids_top3"]]

# %% [markdown]
# ### 2.6 Coste
#
# Un servicio de Cortex Search tiene coste mientras está activo. Al terminar se suspende o se elimina.

# %%
session.sql("ALTER CORTEX SEARCH SERVICE DOCS_SEARCH_PY SUSPEND SERVING").collect()
# session.sql("DROP CORTEX SEARCH SERVICE DOCS_SEARCH_PY").collect()

# %% [markdown]
# ## Conclusiones
#
# - **Clasificación:** zero-shot con `AI_CLASSIFY`, medida con exactitud y matriz de confusión. Con histórico etiquetado, el siguiente paso sería compararlo con un modelo supervisado (por ejemplo, embeddings + regresión logística) y vigilar la deriva de categorías.
# - **RAG:** recuperación evaluada con hit rate@k y generación restringida al contexto, con cita y respuesta explícita cuando la documentación no cubre la pregunta. En producción: conjunto de evaluación más amplio, LLM como juez para la fidelidad, control de acceso por documento y seguimiento de preguntas sin respuesta.
# - **SQL o Python:** las mismas funciones de Cortex se ejecutan en el motor de Snowflake desde los dos lenguajes. Python aporta funciones reutilizables, evaluación con pandas y scikit-learn, y facilidad para integrarlo en aplicaciones o pipelines.
