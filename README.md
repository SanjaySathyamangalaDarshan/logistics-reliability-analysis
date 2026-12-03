# Logistics Reliability Project: Delivery Performance & Predictive Fleet Maintenance

> I connected delivery delays and vehicle breakdown risk into one logistics reliability story, and put a euro value on both.

## Business Question
Where are deliveries delayed, and which vehicles need maintenance before they break down?

## Datasets
- **Olist Brazilian E-Commerce Dataset:** Real order, fulfilment and delivery timestamps across sellers and customer regions. It is Brazilian data, so the method is what transfers to a German logistics network, not the numbers. It has no carrier ID, so the analysis uses delivery stages and routes instead. Link: https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce
- **Scania APS Failure Dataset (UCI):** Real, anonymised truck sensor data with a cost rule: **500** per missed failure, **10** per false alarm. Link: https://www.kaggle.com/datasets/uciml/aps-failure-at-scania-trucks-data-set

## How the Datasets Connect
The two datasets come from different companies, so the link is a simulated fleet scenario, documented in `docs/fleet_scenario.md`. The aim is to show how delivery performance and fleet risk can be analysed together in one view.

## Tools
- **SQL (PostgreSQL):** Data profiling, cleaning, route and stage bottleneck analysis, views
- **Python:** Root-cause analysis, preprocessing, cost-based predictive maintenance model, fleet risk scoring
- **Excel:** Cost-of-delay model, reactive vs. predictive maintenance comparison in euros, sensitivity analysis
- **Power BI:** Delay performance pages, fleet risk scorecard, KPI cards, slicers

## Key Findings
*(Filled in as the analysis is completed.)*

## Planned Outputs
- [ ] Cleaned Postgres tables and analytical views (`sql/`)
- [ ] Root-cause and predictive maintenance notebook (`python/`)
- [ ] Fleet risk table `fleet_risk.csv` (`powerbi/`)
- [ ] Cost-of-delay and maintenance policy workbook (`excel/`)
- [ ] Power BI report: `.pbix`, PDF, screenshots (`powerbi/`, `images/`)
- [ ] Data dictionary, fleet scenario notes, messy middle log, case study, one-page brief (`docs/`)

## Project Structure
- `data/`: raw data (not tracked, see download links above)
- `sql/`: queries and views
- `python/`: notebooks
- `excel/`: Excel models
- `powerbi/`: dashboard files and exports
- `docs/`: documentation and write-ups
- `images/`: screenshots

## Limitations
*(Completed at the end of the project. Current known limits: Olist is Brazilian data, Olist has no carrier ID, and the fleet link is simulated.)*

## Status
Started December 2, 2026. Work in progress.