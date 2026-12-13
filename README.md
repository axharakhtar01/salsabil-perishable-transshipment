# Perishable Cold-Chain Transshipment Optimisation in AMPL — Chile to Nhava Sheva, India

A multi-echelon **mixed-integer programming (MIP)** model, written in **AMPL**,
for importing perishable fruit from Chile to India: packhouses → Chilean
ports → transshipment hubs (Singapore / Jebel Ali) → **Nhava Sheva (JNPT)**
customs clearance → regional **cold storage** → wholesale markets. The model
decides shipment flows, **reefer container consolidation** by temperature
zone, hub choice, cold-store inventory and market deliveries to maximise
net supply-chain profit subject to **shelf-life**, capacity and lead-time
constraints.

**Keywords:** AMPL · operations research · mixed-integer programming ·
supply chain optimisation · cold chain logistics · perishable inventory ·
transshipment network · reefer container consolidation · inventory
optimisation · Nhava Sheva · JNPT · Chile–India trade · import logistics ·
shelf-life management · spoilage · customs clearance · procurement

## Why this model

This model grows out of my work as Procurement and Supply Chain Coordinator
at **Salsabil International** (2024–2025), coordinating Chilean fruit imports
through Nhava Sheva. In that trade, fruit loses shelf life at every handover
— port, cold store, distributor — while decisions about routing, container
consolidation and storage duration were often made by habit. I taught myself
AMPL to make those decisions explicit and testable: what does a week of
extra storage cost, which hub is actually cheaper once both sea legs are
priced, and which markets can a short-life product such as cherries
physically reach before it expires?

## Network structure

```mermaid
flowchart LR
    PH[Chilean packhouses<br/>Rancagua, Curico] --> CP[Chilean ports<br/>San Antonio, Valparaiso]
    CP -->|Leg 1 reefers| H[Transshipment hubs<br/>Singapore, Jebel Ali]
    H -->|Leg 2 reefers| JNPT[Nhava Sheva JNPT<br/>customs + phytosanitary]
    JNPT --> CS[Cold stores<br/>Vashi Mumbai, Delhi NCR, Bengaluru]
    CS --> M[Markets<br/>Mumbai APMC, Azadpur Mandi, Bengaluru]
```

## Model formulation

**Decision variables**

| Variable | Meaning |
|---|---|
| `ShipChile` | Tons, packhouse → Chilean port, by product and week |
| `FlowLeg1` / `FlowLeg2` | Tons on each sea leg, by product and week |
| `ReefersLeg1` / `ReefersLeg2` | Integer 40ft reefer containers, by temperature zone |
| `ClearedImport` | Tons clearing customs at Nhava Sheva |
| `ShipToColdStore`, `InvColdStore` | Cold-store inflows and end-of-week inventory |
| `DeliverMarket`, `SpoiledQty`, `UnmetDemand` | Market deliveries, spoilage, unserved demand |

**Objective** — maximise revenue (counted in the week fruit *arrives* at
market) minus FOB procurement, inland transport, reefer freight and hub
handling, import duty on a CIF proxy value, clearance demurrage, Indian
linehaul, cold-storage holding, spoilage penalties, last-mile delivery and
an unmet-demand service penalty.

**Key constraints**

- Harvest supply and weekly market demand (arrivals + explicit unmet demand
  = demand; service level is a decision, not an accident)
- Flow conservation at ports and hubs with weekly lead times on every arc
- Reefer packing with **temperature segregation**: products sharing a
  temperature zone (cherries and grapes at −1°C) may consolidate into one
  container; apples (+2°C) may not join them. This is where container
  trips are saved.
- Port, hub, JNPT clearance and cold-store capacities
- **Shelf life**: a product/market route is allowed only if its minimum
  harvest-to-market lead time fits inside shelf life (`ALLOWED_DELIVERY`),
  and cold-store dwell is capped at the life remaining after the voyage
  (`max_cold_dwell`). Cherries (5-week life, 5-week minimum transit) can
  serve Mumbai only, with zero storage dwell. Grapes may dwell 2 weeks,
  apples 6.

## Data

The instance in `chile_india_coldchain.dat` is **illustrative, not Salsabil
International company data**. Network structure, lead times and cost
magnitudes reflect the real Chile → Nhava Sheva perishable trade; supply,
demand and prices are round values differentiated by product so the model
structure can be read and checked. No commercial conclusion should be drawn
from the absolute profit figure. Replacing this file with anonymised
operational data is the first step to using the model for real decisions.

## Run

Requires [AMPL](https://ampl.com) with the open-source HiGHS solver
(Gurobi or CPLEX also work):

```bash
ampl chile_india_coldchain.run
```

Expected output on the illustrative instance (HiGHS, 1% MIP gap):

```text
=== NET COLD-CHAIN PROFIT: $2914830.00 ===
Delivered (t): 2570.0
Unmet demand (t): 2830.0 total, 0.0 from week 8 (service window)
Spoiled (t): 0.0
Leg 1 reefers: 132
Leg 2 reefers: 132
Inventory ton-weeks: 0.0
```

## What the illustrative instance shows

- **Singapore beats Jebel Ali** on total reefer cost ($6,750 vs $6,900 per
  container across both legs plus handling), even though Jebel Ali has the
  cheaper second leg. Pricing one leg at a time gives the wrong hub.
- **Reefers run 97% full** (2,570 t in 132 containers) because temperature
  -zone consolidation lets cherries and grapes share containers.
- **Cherries are a Mumbai-only product** at these lead times. Delhi and
  Bengaluru cannot be reached inside a 5-week shelf life, whatever the price.
- **Cold storage is not used at all** (0 inventory ton-weeks). With flat
  weekly prices and demand, pass-through beats storage. Storage only earns
  its cost under seasonality, price variation or capacity smoothing —
  which is exactly the extension this model needs next, and a question I
  want to study properly.
- Early unmet demand is **structural**: the sea pipeline takes 5–7 weeks to
  fill, so the service penalty starts in week 8. Warm-up unmet demand is
  reported, not hidden.

## Limitations and next steps

- Deterministic, flat weekly supply/demand/prices; no seasonality, freight
  -rate or demand uncertainty, and no sensitivity analysis yet.
- Shelf-life ageing is an aggregate FIFO-style dwell constraint, not true
  cohort (age-indexed) inventory tracking.
- No port or hub inventory: arrivals must depart the same week.
- Purchasing terms (**FOB / CIF / CFR**) are context here, not yet a model
  decision; adding Incoterm selection and the off-season potato export flow
  to Saudi Arabia are planned extensions.
- Duty is charged on a flat CIF proxy value per product, not a computed
  landed cost.

Closing these gaps — stochastic demand and freight, sensitivity analysis,
and defensible assumptions — is why I am applying for the MSc in Logistics
(Supply Chain Management) at Molde University College.

## Files

| File | Contents |
|---|---|
| `chile_india_coldchain.mod` | AMPL model: sets, parameters, variables, objective, constraints |
| `chile_india_coldchain.dat` | Illustrative data instance (see Data above) |
| `chile_india_coldchain.run` | Solve script and summary report (HiGHS) |

## Authorship

Model structure and Salsabil trade context: **Azhar Abbasia**, self-taught
AMPL. The December 2026 revision — arrival-week revenue accounting,
shelf-life-feasible delivery routes, cold-store dwell limits, explicit
unmet demand, and this documentation — was prepared with help from my
brother Arshad Abbasia and AI assistance, and is being reviewed by me.
Data values are illustrative and are not company figures.

## Topics

`ampl` `operations-research` `mixed-integer-programming`
`supply-chain-optimization` `cold-chain` `perishable-inventory`
`transshipment` `logistics` `inventory-optimization` `reefer`
`nhava-sheva` `procurement`
