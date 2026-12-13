# Perishable Cold-Chain Transshipment Optimisation in AMPL — Chile to Nhava Sheva, India

A multi-echelon **mixed-integer programming (MIP)** model, written in **AMPL**,
for importing perishable fruit from Chile to India: packhouses → Chilean
ports → transshipment hubs (Singapore / Jebel Ali) → **Nhava Sheva (JNPT)**
customs clearance → regional **cold storage** → wholesale markets. The model
decides shipment flows, **reefer container consolidation** by temperature
zone, hub choice, cold-store inventory and market deliveries to maximise
net supply-chain profit subject to **shelf-life**, capacity and lead-time
constraints. An **off-season potato export module** runs the same cold
stores in reverse: Indian potatoes bought in a short harvest window are
held in store and exported via Nhava Sheva to Saudi Arabia.

**Keywords:** AMPL · operations research · mixed-integer programming ·
supply chain optimisation · cold chain logistics · perishable inventory ·
transshipment network · reefer container consolidation · inventory
optimisation · Nhava Sheva · JNPT · Chile–India trade · import logistics ·
shelf-life management · spoilage · customs clearance · procurement ·
Incoterms · FOB · CFR · CIF · freight risk · potato export ·
Saudi Arabia · cold-store utilisation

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
| `ChooseTerm` | Binary purchasing-term choice for the season: FOB, CFR or CIF |
| `PotatoProcure`, `PotatoInv` | Off-season potato procurement and cold-store inventory |
| `PotatoExport`, `PotatoReefers` | Weekly potato exports to Jeddah/Dammam, integer reefers |

**Objective** — maximise revenue (counted in the week fruit *arrives* at
market) minus procurement at the FOB (on-board) goods price, the
purchasing-term charges below, import duty on a CIF proxy value, clearance
demurrage, Indian linehaul, cold-storage holding, spoilage penalties,
last-mile delivery and an unmet-demand service penalty.

**Incoterms module** — one purchasing term is chosen for the season
(Incoterms 2020 cost allocation; risk passes on board in Chile under all
three, and import duty is always the buyer's):

| Term | Ocean freight | Insurance |
|---|---|---|
| **FOB** Chilean port | Buyer contracts and pays reefer rates, chooses hub, consolidates containers | Buyer, at own rate (0.8% of CIF value) |
| **CFR** Nhava Sheva | Seller arranges; charged per ton inside the price, with a markup | Buyer, at own rate |
| **CIF** Nhava Sheva | Seller arranges; charged per ton inside the price | Seller-arranged minimum cover, charged per ton at a markup |

Exactly one term's charges are live in the objective, switched by
`ChooseTerm` with linearised auxiliary variables — freight is never paid
twice. `incoterms_scenarios.run` forces each term in turn and compares
profit at base reefer rates and under a +40% freight shock.

**Off-season potato module** — potatoes are procurable only in a four-week
harvest window (300 t/week illustrative), while the Saudi reefer programme
ex Nhava Sheva takes at most 100 t/week. The model buys in the window,
holds stock in the same cold stores as fruit (sharing
`cold_storage_cap`), and exports week by week to Jeddah or Dammam at CFR
prices, paying procurement, bulk holding, store-to-port transport,
handling and reefer freight. `potato_scenarios.run` solves with the module
off and on; the profit difference is what keeping the store busy off
season is worth on this instance.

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
=== NET COLD-CHAIN PROFIT: $3066828.00 ===
Chosen purchasing term: FOB (buyer pays freight + insurance)
Delivered (t): 2560.0
Unmet demand (t): 2840.0 total, 0.0 from week 8 (service window)
Spoiled (t): 0.0
Leg 1 reefers: 129
Leg 2 reefers: 129
Inventory ton-weeks: 0.0

--- OFF-SEASON POTATO EXPORT (Saudi Arabia) ---
Potatoes procured (t): 1100.0
Potatoes exported (t): 1100.0 in 55 reefers
Potato inventory ton-weeks: 3700.0
```

And the Incoterms comparison (`ampl incoterms_scenarios.run`):

```text
Term    Profit base ($)  Profit +40% frt  Delivered    Reefers
FOB             3066678          2736508       2560        129
CFR             2915144          2915144       2570        133
CIF             2868180          2868180       2570        133
```

## What the illustrative instance shows

- **Singapore beats Jebel Ali** on total reefer cost ($6,750 vs $6,900 per
  container across both legs plus handling), even though Jebel Ali has the
  cheaper second leg. Pricing one leg at a time gives the wrong hub.
- **Reefers run 99% full** under FOB (2,560 t in 129 containers) because
  temperature-zone consolidation lets cherries and grapes share containers.
- **FOB wins while freight rates hold; CFR/CIF are a hedge.** FOB beats CFR
  by about $152k at base rates because the buyer consolidates and pays no
  seller markup — but a freight rise of roughly **18%** erases that
  advantage, and at +40% CFR is ahead by about $179k because its freight
  charge is fixed inside the contract price. CIF trails CFR by about $47k:
  seller-arranged insurance is priced above the buyer's own rate, so its
  value is cover and administration, not price. Note also that under
  CFR/CIF the plan ships 10 t more in 4 more containers — when freight is
  charged per ton, nobody is rewarded for filling the box.
- **Cherries are a Mumbai-only product** at these lead times. Delhi and
  Bengaluru cannot be reached inside a 5-week shelf life, whatever the price.
- **Fruit pass-through beats fruit storage, but potatoes fill the store.**
  With flat weekly fruit prices and demand, fruit inventory is near zero.
  The potato module changes the picture: 1,100 t procured in the harvest
  window, held as 3,700 inventory ton-weeks (peak 700 t in week 4, about
  88% of the Vashi store), and exported 100 t/week to Saudi Arabia
  (1,000 t Jeddah, 100 t Dammam, 55 reefers). It adds about **$72k** of
  profit (about $65/t) over the fruit-only plan. Delhi procurement is
  cheaper per ton but loses: the store is too far from Nhava Sheva, so
  all potatoes route through Vashi. The margin survives holding costs up
  to about $27/ton-week, so it is not an artefact of the $8 bulk rate —
  but a CFR price fall of more than about $65/t would erase it.
- Early unmet demand is **structural**: the sea pipeline takes 5–7 weeks to
  fill, so the service penalty starts in week 8. Warm-up unmet demand is
  reported, not hidden.

## Limitations and next steps

- Deterministic, flat weekly supply/demand/prices; no seasonality, freight
  -rate or demand uncertainty, and no sensitivity analysis yet.
- Shelf-life ageing is an aggregate FIFO-style dwell constraint, not true
  cohort (age-indexed) inventory tracking.
- No port or hub inventory: arrivals must depart the same week.
- The Incoterms module chooses one term for the whole season and prices
  cost allocation only: it does not model who controls routing under
  CFR/CIF, payment timing or working capital, minimum-cover quality under
  CIF, or freight-rate uncertainty beyond the +40% scenario.
- The potato module is deterministic with flat CFR prices, no shrinkage
  or quality loss in store, no export incentives, and one capped weekly
  reefer programme; the harvest window and prices are illustrative.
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
| `incoterms_scenarios.run` | FOB vs CFR vs CIF comparison, base rates and +40% freight shock |
| `potato_scenarios.run` | Potato module off vs on: profit and cold-store use |

## Authorship

Model structure and Salsabil trade context: **Azhar Abbasia**, self-taught
AMPL. The December 2026 revision — arrival-week revenue accounting,
shelf-life-feasible delivery routes, cold-store dwell limits, explicit
unmet demand, the Incoterms module, the off-season potato export module,
and this documentation — was prepared with help from my
brother Arshad Abbasia and AI assistance, and is being reviewed by me.
Data values are illustrative and are not company figures.

## Topics

`ampl` `operations-research` `mixed-integer-programming`
`supply-chain-optimization` `cold-chain` `perishable-inventory`
`transshipment` `logistics` `inventory-optimization` `reefer`
`nhava-sheva` `procurement` `incoterms`
