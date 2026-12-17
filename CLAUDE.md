# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Availability analysis of BIKI, Valladolid's public bike service (104 stations, mechanical and electric bikes), over 14 Nov – 11 Dec 2026. It is a bootcamp capstone: notebooks → CSV → PostgreSQL (Supabase) → Power BI. Everything (docs, code comments, identifiers, commit messages) is written in Spanish; keep it that way.

## Commands

```bash
pip install -r requirements.txt

# Run one notebook in place (it rewrites the saved outputs, which are part of the deliverable)
jupyter nbconvert --to notebook --execute --inplace notebooks/06_modelado_datos.ipynb

# Capture one snapshot of station_status (run from the repo root)
python captura_biki.py
```

There is no test suite, linter or build. Verification is:

- `notebooks/01b_control_capturas.ipynb`: quality checklist of the raw captures (read-only).
- `notebooks/06_modelado_datos.ipynb`: validates keys, relations, nulls and flags of the processed CSVs (read-only).
- `sql/comprobaciones_biki.sql`: run query by query in Supabase. Each query states which dashboard card or chart it must match.

## Pipeline

Notebooks resolve paths as `Path.cwd().parent`, so they must run with `notebooks/` as the working directory.

| Step | Reads | Produces |
|---|---|---|
| `02_limpieza_transformacion` | `data/raw/` | `fact_disponibilidad.csv`, `dim_estaciones.csv` |
| `03_dim_fechas`, `04_dim_horas` | constants in the notebook | `dim_fechas.csv`, `dim_horas.csv` |
| `05_fact_meteorologia` | Open-Meteo archive API | `fact_meteorologia.csv` |
| `06_modelado_datos` | `data/processed/` | nothing |
| `07_carga_postgresql` | `data/processed/` | schema `biki_valladolid` |

`01_exploracion_etl` only explores the live API. `07` reads `SUPABASE_HOST`, `SUPABASE_USER` and `SUPABASE_PASSWORD` from the environment or a root `.env` (see `.env.example`), or prompts for them; never write them into the notebook.

## Data rules

- `data/raw/` is never modified. `02` and `01b` glob every `station_status_*.csv`, so running `captura_biki.py` here adds data that changes every published figure (279,329 readings after cleaning).
- The analysis period is hardcoded: dates in `05`, the 2026 calendar, holidays and university non-teaching days in `03`, the review blocks in `01b`. Extending the history means updating them.
- Station names are corrected by an explicit dictionary and zones are mapped from the API's `grupo N`, both in `02`.
- Cleaning in `02` drops the station without a station-information record (`station_id` 104, an aggregate row) and readings older than 30 minutes. `cambio_bicis*` is left empty after gaps over 15.5 minutes.
- "Retiradas" (withdrawals) are estimated as the sum of negative `cambio_bicis_*` between consecutive snapshots; they are not real trips.
- Weather joins to availability through `fecha_hora_id` (`AAAAMMDDHH`). There is no foreign key in the database; the relation exists only in the Power BI model.

## Keeping layers in sync

- Derived columns are computed in Python; Power BI only defines measures over them. A column change touches `02`–`05`, `sql/crear_tablas_biki.sql`, the DDL inside `07`, `sql/comprobaciones_biki.sql` and the `.pbix`.
- Thresholds behind the dashboard (chronic station, underused station, map colour bands) are the project's own criteria. They are repeated in the DAX measures (`medidas_dax_biki.pdf`), the glossary and `comprobaciones_biki.sql`.
- The table definitions exist twice and already differ: `07`'s DDL for `dim_estaciones` lacks `tramo_capacidad` and `tramo_capacidad_orden`, which the CSV has. On an empty database, run `sql/crear_tablas_biki.sql` first, or the column assertion in `07` fails.
- `07` upserts (`actualizar=True` on every table), so reloading updates existing rows as well as adding new ones.
- The `.pbix` needs Power BI Desktop (Windows) and cannot be edited as text.

## README

`README.md` is partly out of step with the repository: it names the capture script `notebooks/captura_station_status.py` (the file is `captura_biki.py` at the root), and links `docs/memoria_BIKI.pdf`, which is not there. Check paths against the tree before relying on it.
