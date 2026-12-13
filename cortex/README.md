# Snowflake Cortex AI

| File | Contents |
|---|---|
| `00_entorno.sql` | Warehouse, spending limit, database and Cortex AI check |
| `01_aiops_clasificacion.sql` | Incident classification and summarisation with `AI_CLASSIFY` and `AI_COMPLETE`; accuracy and confusion matrix |
| `02_rag_cortex_search.sql` | RAG over a runbook with Cortex Search: hybrid search, filter by service and answer with a citation |
| `03_cortex_python.ipynb` | Both tests in Snowpark Python, with evaluation of the classification and of the retrieval |
| `03_cortex_python.py` | The same code as the notebook, as a script |
| `04_finops_cortex_analyst.sql` | Cloud costs, a semantic view with business rules, and validation of Cortex Analyst's natural language questions |

## Results

| Test | Metric | Result |
|---|---|---|
| Classification of 18 incidents (zero-shot) | Accuracy | Run the query below |
| Retrieval on 10 rephrased questions | Hit rate@1 | 90% |
| Retrieval on 10 rephrased questions | Hit rate@3 | 100% |
| Question outside the documentation | Answer | Acknowledges that it does not have the information |
| Cortex Analyst, 5 FinOps questions | Correct SQL | 5 out of 5 after adding rules to the semantic view |

### Classification accuracy

After running `00_entorno.sql` and `01_aiops_clasificacion.sql`, the accuracy and the confusion matrix can be obtained with these queries (section 4 of `01_aiops_clasificacion.sql`):

```sql
-- Accuracy (%)
SELECT ROUND(AVG(IFF(categoria_llm = categoria_real, 1, 0)) * 100, 1) AS exactitud_pct
FROM incidencias_enriquecidas;

-- Confusion matrix
SELECT categoria_real, categoria_llm, COUNT(*) AS n
FROM incidencias_enriquecidas
GROUP BY 1, 2
ORDER BY 1, 2;
```

## Decisions

- **SQL and Python:** Cortex functions run inside the Snowflake engine from both languages. SQL is used to transform columns; Python for reusable functions, evaluation with pandas and integration into applications.
- **`AI_COMPLETE` through parameterised SQL from Python:** the `snowflake.cortex.complete` SDK calls the Cortex REST API, which returned 403 from the notebook. The SQL call runs inside the engine and respects role-based permissions.
- **Out-of-scope answers:** the search always returns the most similar chunks, even when they are not relevant. The prompt requires the model to say when there is no answer and not to cite anything in that case; in production, a relevance threshold or a verification step would be added.
- **Semantic layer in Cortex Analyst:** the model carried over the period from previous questions and grouped incomplete weeks. This was fixed with rules in `AI_SQL_GENERATION` (default period, "this month" based on the data, a warning for incomplete periods) and verified queries for frequent questions.
- **Cost:** the Cortex Search service is suspended when finished (`SUSPEND SERVING`), and LLM results are stored in tables so that inference is not repeated.
