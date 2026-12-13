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

Citable record: Abbasia, A. (2026). Contract Terms Inside the Network Model: Perishable Cold-Chain Transshipment Optimisation in AMPL, Chile to Nhava Sheva. Zenodo. [https://doi.org/10.5281/zenodo.25167500](https://doi.org/10.5281/zenodo.25167500)

**Keywords:** AMPL · operations research · mixed-integer programming ·
supply chain optimisation · cold chain logistics · perishable inventory ·
transshipment network · reefer container consolidation · inventory
optimisation · Nhava Sheva · JNPT · Chile–India trade · import logistics ·
shelf-life management · spoilage · customs clearance · procurement ·
Incoterms · FOB · CFR · CIF · freight risk · potato export ·
Saudi Arabia · cold-store utilisation · stochastic programming ·
scenario analysis · regret · carbon accounting · CO2e per tonne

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
| `Total_CO2e` | Reporting expression: plan emissions under synthetic carbon factors |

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

## Research gaps this model addresses

A December 2026 literature check found the cold-chain frontier in robust
and stochastic optimisation with freshness targets and carbon limits
(Ding et al., *Transportation Research Part E*, 2025), and shared
cold-store capacity treated as admission control between competing
requests (Liu & Zhao, *International Journal of Production Research*,
2025). Against that frontier, this small model touches four gaps:

1. **Incoterms as an optimisation decision.** Routing, hub and inventory
   models treat contract terms as context; we found no journal work
   choosing FOB/CFR/CIF *inside* the network model under freight-rate
   uncertainty. `stochastic_incoterms.run` does exactly that: the term is
   the here-and-now contract decision, flows are recourse, and each term
   is scored on expected profit, worst case and regret against perfect
   information, over **synthetic** freight scenarios (×0.9 / ×1.0 / ×1.2 /
   ×1.4 with invented probabilities 0.20 / 0.40 / 0.25 / 0.15).
2. **Counter-seasonal shared capacity.** Shared-capacity research pits
   competing requests against one warehouse. Here an import fruit flow
   and an off-season potato export flow share the same stores across
   seasons — a real structure in India, where roughly three-quarters of
   national cold-storage capacity is used for potatoes, and where
   official NABCONS estimates put fruit post-harvest losses at
   6.02–15.05%.
3. **Shelf-life-feasible market reach.** Freshness models usually price
   decay as a penalty. Here reach is a hard feasibility cut: cherries
   can serve Mumbai only, because the voyage consumes their whole shelf
   life. Which markets are physically reachable is decided before price.
4. **Carbon of empty capacity.** Emissions accounting (synthetic
   factors: per reefer leg, per cold-store ton-week, plus a fixed weekly
   store footprint) shows total CO2e rising with the potato flow while
   CO2e *per delivered tonne* falls, because the refrigeration plant
   runs whether the store is full or empty.

Verified results on the synthetic scenarios (HiGHS replication; the
deterministic baselines reproduce the tables above):

```text
Term        Soft       Base      Tight      Shock   Expected      Worst  E[regret]
FOB      3149358    3066828    2901668    2736508    2992496    2736508      30164
CFR      2915144    2915144    2915144    2915144    2915144    2915144     107516
CIF      2868180    2868180    2868180    2868180    2868180    2868180     154480
Perfect-information expected profit: $3022660

Carbon (synthetic factors, base rates, FOB):
  Without potato module: 673.1 tCO2e on 2560 t delivered = 0.263 tCO2e/t
  With potato module:    761.5 tCO2e on 3660 t delivered = 0.208 tCO2e/t
```

Reading: FOB keeps the highest expected profit and the lowest expected
regret on these invented probabilities, but it alone carries the freight
risk — its worst case is about $179k below CFR. The CFR/CIF seller
markup is readable as an insurance premium: a known cost paid to make
profit scenario-invariant. Expected regret is the value of knowing the
freight scenario before signing the contract.

## Limitations and next steps

- Flat weekly supply/demand/prices; demand is still deterministic and
  there is no seasonality. Freight uncertainty enters only through four
  synthetic scenarios with invented probabilities — no estimated
  distribution, no decomposition, no robust counterpart yet.
- Carbon factors are synthetic round values for accounting structure,
  not measured emission factors; no carbon price or cap in the objective.
- Shelf-life ageing is an aggregate FIFO-style dwell constraint, not true
  cohort (age-indexed) inventory tracking.
- No port or hub inventory: arrivals must depart the same week.
- The Incoterms module chooses one term for the whole season and prices
  cost allocation only: it does not model who controls routing under
  CFR/CIF, payment timing or working capital, or minimum-cover quality
  under CIF. Freight uncertainty is scenario-based and synthetic.
- The potato module is deterministic with flat CFR prices, no shrinkage
  or quality loss in store, no export incentives, and one capped weekly
  reefer programme; the harvest window and prices are illustrative.
- Duty is charged on a flat CIF proxy value per product, not a computed
  landed cost.

Closing these gaps — stochastic demand, estimated freight distributions,
robust counterparts and defensible assumptions — is why I am applying for the MSc in Logistics
(Supply Chain Management) at Molde University College.

## Files

| File | Contents |
|---|---|
| `chile_india_coldchain.mod` | AMPL model: sets, parameters, variables, objective, constraints |
| `chile_india_coldchain.dat` | Illustrative data instance (see Data above) |
| `chile_india_coldchain.run` | Solve script and summary report (HiGHS) |
| `incoterms_scenarios.run` | FOB vs CFR vs CIF comparison, base rates and +40% freight shock |
| `potato_scenarios.run` | Potato module off vs on: profit and cold-store use |
| `stochastic_incoterms.run` | Term choice under synthetic freight scenarios: expected profit, worst case, regret; carbon with/without potato module |

## Authorship

Model structure and Salsabil trade context: **Azhar Abbasia**, self-taught
AMPL. The December 2026 revision — arrival-week revenue accounting,
shelf-life-feasible delivery routes, cold-store dwell limits, explicit
unmet demand, the Incoterms module, the off-season potato export module, the
stochastic-Incoterms and carbon-accounting extension, and this
documentation — was prepared with help from my
brother Arshad Abbasia and AI assistance, and is being reviewed by me.
Data values are illustrative or synthetic and are not company figures.

## Topics

`ampl` `operations-research` `mixed-integer-programming`
`supply-chain-optimization` `cold-chain` `perishable-inventory`
`transshipment` `logistics` `inventory-optimization` `reefer`
`nhava-sheva` `procurement` `incoterms`
