-- Entorno de trabajo: warehouse, límite de consumo, base de datos y comprobación de Cortex AI
USE ROLE ACCOUNTADMIN;

-- Warehouse pequeño con autosuspensión al minuto
ALTER WAREHOUSE COMPUTE_WH SET WAREHOUSE_SIZE = 'XSMALL' AUTO_SUSPEND = 60 AUTO_RESUME = TRUE;

-- Límite de créditos del warehouse (las funciones de Cortex se facturan aparte)
CREATE OR REPLACE RESOURCE MONITOR rm_prep_deko
  WITH CREDIT_QUOTA = 20 FREQUENCY = MONTHLY START_TIMESTAMP = IMMEDIATELY
  TRIGGERS ON 80 PERCENT DO NOTIFY ON 100 PERCENT DO SUSPEND;
ALTER WAREHOUSE COMPUTE_WH SET RESOURCE_MONITOR = rm_prep_deko;

-- Un esquema para las funciones de IA y otro para los datos de ML
CREATE DATABASE IF NOT EXISTS PREP_DEKO;
CREATE SCHEMA IF NOT EXISTS PREP_DEKO.AIOPS;
CREATE SCHEMA IF NOT EXISTS PREP_DEKO.ML;

USE WAREHOUSE COMPUTE_WH;
USE SCHEMA PREP_DEKO.AIOPS;

-- Comprobación de que las funciones de IA están disponibles
SELECT AI_COMPLETE('llama3.1-70b', 'Di hola en una palabra');

-- Si el modelo no está disponible en la región de la cuenta:
-- ALTER ACCOUNT SET CORTEX_ENABLED_CROSS_REGION = 'ANY_REGION';
