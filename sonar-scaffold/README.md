# Sonar

Market coverage tool for Elbow Beach Ventures. Continuously scans the UK for
climate companies from incorporation to Series A, scores them against the
investment thesis, checks Affinity for an existing relationship, and delivers
a weekly banded digest of everything missed.

See the build plan artifact for the full architecture and six-week schedule.
This repo is being built by Tom, directed by Claude, following that plan.

## Structure

```
db/         Postgres schema (Supabase). One .sql file per migration.
workers/    One folder per ingestion source (Companies House, UKRI, ...).
            Each adapter normalises to the shared candidate schema in db/schema.sql.
app/        Review queue UI + digest (Next.js). Built in Week 5.
```

## Principles (from the build plan — keep these when adding anything)

1. **Source adapters are pluggable.** Every source normalises to one candidate
   schema. A new source is a new adapter, not a rebuild.
2. **Signals are stored separately from scores.** Weightings will change
   repeatedly in the first quarter — re-scoring must be a database operation,
   not a re-ingestion.
3. **Deterministic scoring and LLM judgement stay separate.** When a company
   scores wrong, you need to know which half was wrong.

## Status

- [x] Repo scaffold
- [ ] Supabase project + schema applied
- [ ] Companies House ingestion adapter (incorporations by SIC)
- [ ] Officer / PSC ingestion
- [ ] ...see the build plan for the rest of Week 1–6
