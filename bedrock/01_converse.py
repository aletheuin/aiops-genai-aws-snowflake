"""Clasificación y causa probable de una incidencia de IT con la API Converse de Amazon Bedrock."""
import os
import boto3

REGION = os.environ.get("AWS_REGION", "eu-north-1")
# ID del modelo o del perfil de inferencia, tal como aparece en el catálogo de modelos de la región
MODEL_ID = os.environ.get("BEDROCK_MODEL_ID", "eu.amazon.nova-micro-v1:0")

brt = boto3.client("bedrock-runtime", region_name=REGION)

incidencia = ("Errores 500 intermitentes en la API de pólizas; "
              "el pool de conexiones a la base de datos está lleno")

resp = brt.converse(
    modelId=MODEL_ID,
    messages=[{
        "role": "user",
        "content": [{"text":
            "Clasifica esta incidencia de IT (Rendimiento, Caída de servicio, Base de datos, Red o Seguridad) "
            "y propón la causa más probable en una frase: " + incidencia}],
    }],
    inferenceConfig={"maxTokens": 300, "temperature": 0.2},
)

print(resp["output"]["message"]["content"][0]["text"])
print("Tokens:", resp["usage"])
