#!/usr/bin/env bash
# Bucket de intercambio entre AWS y Snowflake y usuario IAM con permisos mínimos sobre ese bucket.
# Ejecutar en AWS CloudShell o con la AWS CLI configurada.
set -euo pipefail

REGION="${REGION:-eu-north-1}"            # región del proyecto de AWS
BUCKET="${BUCKET:?Define BUCKET con un nombre único, p. ej. export BUCKET=deko-poc-xxxx}"
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

# 1. Bucket
aws s3 mb "s3://$BUCKET" --region "$REGION"

# 2. Política de acceso limitada al bucket
cat > politica-s3.json <<JSON
{
  "Version": "2012-10-17",
  "Statement": [
    {"Effect": "Allow",
     "Action": ["s3:GetObject","s3:GetObjectVersion","s3:PutObject","s3:DeleteObject","s3:DeleteObjectVersion"],
     "Resource": "arn:aws:s3:::$BUCKET/*"},
    {"Effect": "Allow",
     "Action": ["s3:ListBucket","s3:GetBucketLocation"],
     "Resource": "arn:aws:s3:::$BUCKET"}
  ]
}
JSON
aws iam create-policy --policy-name snowflake-s3-deko --policy-document file://politica-s3.json

# 3. Usuario técnico para el stage de Snowflake
aws iam create-user --user-name snowflake-s3-user
aws iam attach-user-policy --user-name snowflake-s3-user \
  --policy-arn "arn:aws:iam::$ACCOUNT_ID:policy/snowflake-s3-deko"

# La clave se muestra una sola vez: guardarla fuera del repositorio
aws iam create-access-key --user-name snowflake-s3-user

# 4. Fichero de prueba con el formato de las métricas (etiqueta en la primera columna, sin cabecera)
printf "1,92,85,900,9\n0,40,50,120,0\n" > prueba.csv
aws s3 cp prueba.csv "s3://$BUCKET/metricas/prueba.csv" --region "$REGION"
aws s3 ls "s3://$BUCKET/metricas/" --region "$REGION"

# Limpieza al terminar:
# aws iam list-access-keys --user-name snowflake-s3-user
# aws iam delete-access-key --user-name snowflake-s3-user --access-key-id <ID_DE_LA_CLAVE>
