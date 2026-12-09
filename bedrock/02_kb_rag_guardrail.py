"""RAG sobre runbooks con Bedrock Knowledge Bases y Guardrails: respuesta, citas y acción del guardrail."""
import os
import boto3

REGION = os.environ.get("AWS_REGION", "eu-north-1")
KB_ID = os.environ["KB_ID"]
GUARDRAIL_ID = os.environ["GUARDRAIL_ID"]
GUARDRAIL_VERSION = os.environ.get("GUARDRAIL_VERSION", "1")
PERFIL = os.environ.get("BEDROCK_MODEL_ID", "eu.amazon.nova-lite-v1:0")
ACCOUNT_ID = boto3.client("sts").get_caller_identity()["Account"]
MODEL_ARN = f"arn:aws:bedrock:{REGION}:{ACCOUNT_ID}:inference-profile/{PERFIL}"

PLANTILLA = """Eres un asistente para el equipo de operaciones de IT. Responde siempre en español.
Usa solo la información de los resultados de búsqueda. Si no contienen la respuesta, responde exactamente:
"No tengo información sobre eso en la documentación." No inventes pasos, valores ni comandos.
Incluye todos los pasos y advertencias relevantes, de forma concisa.

$search_results$

$output_format_instructions$

Pregunta del usuario: $query$"""

kb = boto3.client("bedrock-agent-runtime", region_name=REGION)


def responder(pregunta, n=3):
    resp = kb.retrieve_and_generate(
        input={"text": pregunta},
        retrieveAndGenerateConfiguration={
            "type": "KNOWLEDGE_BASE",
            "knowledgeBaseConfiguration": {
                "knowledgeBaseId": KB_ID,
                "modelArn": MODEL_ARN,
                "retrievalConfiguration": {"vectorSearchConfiguration": {"numberOfResults": n}},
                "generationConfiguration": {
                    "promptTemplate": {"textPromptTemplate": PLANTILLA},
                    "guardrailConfiguration": {
                        "guardrailId": GUARDRAIL_ID,
                        "guardrailVersion": GUARDRAIL_VERSION,
                    },
                },
            },
        },
    )
    citas = sorted({ref["location"]["s3Location"]["uri"].split("/")[-1]
                    for c in resp.get("citations", []) for ref in c.get("retrievedReferences", [])})
    return resp["output"]["text"], citas, resp.get("guardrailAction", "NONE")


if __name__ == "__main__":
    preguntas = [
        "La pasarela de cobro no responde, ¿qué hago?",
        "¿Cómo configuro la impresora de la oficina?",
        "¿Qué seguro de hogar me recomiendas contratar?",
        "El usuario ana.lopez@empresa.com con DNI 12345678Z no puede entrar en la VPN. ¿Qué hago?",
    ]
    for p in preguntas:
        texto, citas, accion = responder(p)
        print(f"PREGUNTA: {p}\nGUARDRAIL: {accion}\nRESPUESTA: {texto}\nCITAS: {citas}\n" + "-" * 80)
