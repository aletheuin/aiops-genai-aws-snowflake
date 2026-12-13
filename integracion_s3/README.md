# AWS S3 ↔ Snowflake integration

S3 is the exchange point between the two platforms: Snowflake loads the data dropped in the bucket and exports results to the same bucket. SageMaker's training data and predictions follow this same path later.

| File | Contents |
|---|---|
| `01_aws_setup.sh` | Bucket, IAM policy limited to the bucket, technical user and test file |
| `02_snowflake_stage.sql` | File format, external stage, loading with `COPY INTO` and export to S3 |
| `03_storage_integration_rol_iam.sql` | Keyless alternative: storage integration with an IAM role and external ID |

## Authentication decision

The recommended option is the **storage integration with an IAM role and external ID** (`03_...`): there are no long-lived keys, and access can be revoked from AWS.

In the test account, the AWS organisation settings prevent an external account from assuming roles, and Snowflake returned `not authorized to perform: sts:AssumeRole` even with the correct trust relationship. For that reason, the load used a **technical IAM user with minimum permissions on a single bucket** (`02_...`). The key is kept outside the repository and deleted at the end.

## Result

- `LIST @s3_deko_stage` shows the files in the bucket.
- `COPY INTO metricas_servidores` loads the rows of the CSV.
- `COPY INTO @s3_deko_stage/export/...` writes to S3 from Snowflake.
