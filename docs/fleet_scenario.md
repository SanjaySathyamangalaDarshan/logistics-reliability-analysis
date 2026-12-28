# Fleet Scenario: How the Two Datasets Connect

## Why a scenario
Olist (deliveries) and Scania (truck sensors) come from different companies, so no real link exists. This document defines a transparent, simulated link so both can appear in one story. Results from the combined view describe the scenario, not real-world findings.

## Assumptions
1. Each row in the Scania test set represents one truck in a fleet (about 16,000 vehicles). The test set is used so the model scores trucks it has never seen.
2. Vehicles are assigned to regions (seller states) in proportion to each state's share of orders in `orders_enriched`, using a fixed random seed.
3. Because assignment is random, vehicle risk does NOT differ by region in any real sense. The regional view shows how a fleet risk scorecard would work, not which region has riskier trucks.
4. Costs: 500 per missed failure and 10 per unnecessary inspection come from the Scania dataset's cost rule. The dataset gives no currency, so I treat them as euros for the Excel scenario.

## What the scenario supports
- A regional view combining delay rate and number of high-risk vehicles
- A euro estimate of delay cost and maintenance cost side by side

## What it does not support
- Any claim that late deliveries are caused by vehicle breakdowns
- Any claim about real regional differences in vehicle failure

## Implementation (to be completed on Day 15)
- Random seed used: *(record the value here when the assignment is run)*
- Assignment code: `python/` notebook for the fleet risk table

## Additional limits
- Each Scania row is treated as one truck, but the dataset gives no vehicle IDs, so this is an assumption.
- Delivery cost and maintenance cost are shown side by side for one hypothetical operator. The two datasets do not come from the same company.

## Fleet risk table 
- Model: gradient boosting (`HistGradientBoostingClassifier`, `random_state=42`), trained on the Scania training set only.
- Fleet: the 16,000 trucks of the Scania test set, scored once. Threshold 0.006, chosen by 5-fold CV on the training set.
- Region: each truck is assigned a seller_state at random (`numpy` seed 42), weighted by each state's share of Olist orders.
- Tiers: High = flagged by the model (992 trucks); Medium = next 10% of trucks by risk score (1,600); Low = the rest (13,408).
- Outcome column (Caught failure / False alarm / Missed failure / No action needed) uses the Scania test labels, as a simulation of what would have happened.
- Regional differences in risk are random by construction. They carry no information about real regions and are not shown as findings.