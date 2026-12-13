# Amazon Bedrock

**Status:** done. Converse API, Knowledge Base over runbooks with citations, Guardrails and retrieval evaluation, in `eu-north-1`.

| File | Contents |
|---|---|
| `runbooks/` | 12 runbook chunks in Markdown, each with its `.metadata.json` (id, title, service) for filtering and evaluation |
| `01_converse.py` | Incident classification and probable cause with the Converse API |
| `02_kb_rag_guardrail.py` | RAG with the Knowledge Base, a Spanish prompt template and a guardrail; shows the citations and the guardrail action |
| `03_rag_evaluacion_guardrails.ipynb` | Hit rate@k, RAG tests with the guardrail, and Converse with the guardrail |
| `guardrail_gr-operaciones-it.md` | Guardrail configuration and test results |

## Architecture

```
runbooks (S3) ──► Knowledge Base ──► Titan Text Embeddings V2 ──► Amazon S3 Vectors
                        │
question ──► Guardrail (input) ──► retrieval (top 3) ──► Nova Lite + Spanish template
                                                                  │
                                       Guardrail (output, grounding) ──► answer with citations
```

## Configuration

| Item | Choice | Reason |
|---|---|---|
| Region | `eu-north-1` | The AWS project region; quotas are 0 outside it |
| Models | Inference profiles `eu.amazon.nova-micro-v1:0` and `eu.amazon.nova-lite-v1:0` | Cross-region inference within Europe |
| Embeddings | Titan Text Embeddings V2, 1024 dimensions | Available in the region and multilingual |
| Vector store | Amazon S3 Vectors | Pay per storage and query, no hourly cost |
| Prompt | Custom template in Spanish | The default template answers in English and adds citations even when there is no answer |

## Results

| Test | Result |
|---|---|
| Retrieval, 10 rephrased questions | Hit rate@1 100%, hit rate@3 100% (Cortex Search: 90% and 100%) |
| Out-of-scope question | "No tengo información sobre eso en la documentación." ("I have no information about that in the documentation."), with no citations |
| Guardrail | See `guardrail_gr-operaciones-it.md` |
| Converse, Nova Micro vs. Nova Lite | Both get the category right; Nova Lite is more direct (46 vs. 73 output tokens). Without context, the "cause" repeats the symptom |

The comparison with Cortex is not fully like-for-like: in Bedrock each document includes its title and service in the indexed text, while in Cortex Search only the content was indexed. With 10 questions, the difference is a single question.

## How to run

```bash
pip install boto3 pandas
export AWS_REGION=eu-north-1
export KB_ID=<Knowledge Base ID>
export GUARDRAIL_ID=<guardrail ID>
python 02_kb_rag_guardrail.py
```

## Cleanup

Delete the Knowledge Base and the S3 Vectors index when they are no longer needed. The guardrail has no cost while it is not used.

## Next steps

- An agent built with AgentCore that uses the Knowledge Base and Cortex Analyst as tools.
- Evaluation of answer faithfulness with an LLM as a judge.
