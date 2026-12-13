# ==============================================================================
# MULTI-ECHELON PERISHABLE IMPORT MODEL: CHILE -> NHAVA SHEVA (INDIA)
# AMPL mixed-integer program: packhouses -> Chilean ports -> transshipment
# hubs -> Nhava Sheva (JNPT) customs -> regional cold stores -> markets.
#
# Revision notes (December 2026): revenue and demand are now counted in the
# week fruit ARRIVES at market (not the week it is dispatched); deliveries
# arriving after the horizon are forbidden; unmet demand is explicit and
# penalised instead of silently dropped; cold-store dwell is limited by the
# shelf life remaining after the sea voyage, and product/market combinations
# whose minimum harvest-to-market lead time exceeds shelf life are excluded
# through ALLOWED_DELIVERY in the data file. An Incoterms module (below)
# chooses one purchasing term for the season -- FOB, CFR or CIF Nhava Sheva --
# and prices who pays freight and insurance under each. An off-season potato
# export module (below) procures Indian potatoes in the harvest window, holds
# them in the same cold stores (sharing capacity with fruit inventory), and
# exports them via Nhava Sheva to Saudi Arabia. See README.md.
# ==============================================================================

# --- SETS ---
set PACKHOUSES;                 # Chilean packhouses (e.g., Rancagua, Curico)
set CHILE_PORTS;                # San Antonio, Valparaiso
set TRANSSHIP_HUBS;             # Singapore, Jebel Ali, Colombo
set INDIA_PORTS;                # Nhava_Sheva (JNPT)
set COLD_STORAGES;              # Vashi_Mumbai, Delhi_NCR, Bengaluru
set MARKETS;                    # Retail/wholesale demand zones
set PRODUCTS;                   # Cherries, Red_Globe_Grapes, Gala_Apples
set TEMP_ZONES;                 # Reefer temperature regimes (Minus1C, Plus2C)
set TERMS;                      # Purchasing terms: FOB, CFR, CIF (Incoterms 2020)
set SAUDI_PORTS;                # Potato export destinations: Jeddah, Dammam
set SCENARIOS;                  # Synthetic freight-rate scenarios (see .dat)

# Product/market routes that can physically arrive within shelf life.
# Anything not listed here is forbidden (see data file for the lead-time sum).
set ALLOWED_DELIVERY within {COLD_STORAGES, MARKETS, PRODUCTS};

param T >= 1, integer;          # Planning horizon in weeks
set WEEKS := 1..T;

# --- PRODUCT & COLD-CHAIN PARAMETERS ---
param prod_temp {PRODUCTS} symbolic in TEMP_ZONES;
param shelf_life {PRODUCTS} >= 1, integer;   # Max weeks, harvest to market
# Weeks a product may dwell in cold storage: shelf life minus the minimum
# harvest-to-market transit time. Cherries arrive with no life to spare.
param max_cold_dwell {PRODUCTS} >= 0, integer;
param reefer_cap_tons > 0;                   # Payload per 40ft reefer (tons)
param fob_price {PRODUCTS} >= 0;              # USD per ton, by product
param selling_price {MARKETS, PRODUCTS} >= 0; # USD per ton, by market/product
param spoilage_penalty {PRODUCTS} >= 0;
param unmet_penalty {PRODUCTS} >= 0;         # Extra cost per ton of unmet demand
param first_service_week >= 1, integer;      # Unmet penalty applies from here:
                                             # earlier demand is pipeline warm-up
param cif_value {PRODUCTS} >= 0;             # CIF proxy value per ton, duty base

# --- SUPPLY & DEMAND ---
param harvest_supply {PACKHOUSES, PRODUCTS} >= 0;  # Tons available per week
param market_demand {MARKETS, PRODUCTS} >= 0;      # Tons demanded per week
# Weekly rates are flat in this instance; indexing them by WEEKS is the
# first extension for seasonality (harvest windows, festival demand).

# --- LEAD TIMES (IN WEEKS) ---
param lt_inland_chile {PACKHOUSES, CHILE_PORTS} >= 0, integer;
param lt_leg1 {CHILE_PORTS, TRANSSHIP_HUBS} >= 1, integer;
param lt_leg2 {TRANSSHIP_HUBS, INDIA_PORTS} >= 1, integer;
param lt_customs {INDIA_PORTS, PRODUCTS} >= 0, integer;  # Phytosanitary/customs
param lt_india_dist {INDIA_PORTS, COLD_STORAGES} >= 0, integer;
param lt_last_mile {COLD_STORAGES, MARKETS} >= 0, integer;

# --- CAPACITIES ---
param port_reefer_cap {CHILE_PORTS, WEEKS} >= 0;
param hub_transship_cap {TRANSSHIP_HUBS, WEEKS} >= 0;
param jnpt_clearance_cap {INDIA_PORTS, WEEKS} >= 0;  # Reefer plug-in/customs
param cold_storage_cap {COLD_STORAGES} >= 0;         # Total tonnage capacity

# --- COSTS & TARIFFS (USD) ---
param cost_inland_chile {PACKHOUSES, CHILE_PORTS} >= 0;   # Per ton
param cost_reefer_leg1 {CHILE_PORTS, TRANSSHIP_HUBS} >= 0; # Per 40ft reefer
param cost_transship_hub {TRANSSHIP_HUBS} >= 0;            # Handling per reefer
param cost_reefer_leg2 {TRANSSHIP_HUBS, INDIA_PORTS} >= 0; # Per 40ft reefer
param import_duty_rate {INDIA_PORTS, PRODUCTS} >= 0;       # Duty fraction of CIF
param port_demurrage_cost {INDIA_PORTS} >= 0;  # Per ton per week in clearance
param cost_india_linehaul {INDIA_PORTS, COLD_STORAGES} >= 0; # Reefer truck/ton
param cost_cold_storage {COLD_STORAGES} >= 0;  # Holding cost per ton-week
param cost_last_mile {COLD_STORAGES, MARKETS} >= 0;        # Per ton

# --- INCOTERMS MODULE -------------------------------------------------------
# One purchasing term is chosen for the whole season (a contract policy, not
# a per-shipment choice). Cost allocation, Incoterms 2020:
#   FOB Chilean port : seller delivers on board; BUYER contracts and pays
#                      ocean freight (reefer rates below) and own insurance.
#   CFR Nhava Sheva  : SELLER contracts/pays freight to Nhava Sheva, charged
#                      back inside the price as seller_freight_per_ton;
#                      buyer still insures. Risk passes on board in Chile.
#   CIF Nhava Sheva  : as CFR, plus seller-arranged minimum insurance,
#                      charged as seller_insurance_per_ton.
# Import duty and clearance are the buyer's under all three terms.
# The fob_price is the goods price delivered on board, so Chilean inland
# transport is the seller's cost under every term and is not charged here;
# cost_inland_chile is kept for the EXW extension.
param seller_freight_per_ton {PRODUCTS} >= 0;    # Embedded in CFR/CIF price
param seller_insurance_per_ton {PRODUCTS} >= 0;  # Embedded in CIF price
param buyer_insurance_rate >= 0;                 # Fraction of CIF value
# Big-M bound: maximum tons of a product that can ship in the horizon.
param max_tons {p in PRODUCTS} :=
    T * sum {ph in PACKHOUSES} harvest_supply[ph, p];

# --- OFF-SEASON POTATO EXPORT MODULE ---------------------------------------
# Indian potatoes are procurable only in a short harvest window, but the
# Saudi export programme (reefer bookings via Nhava Sheva) runs at a capped
# weekly rate. The gap between the two is what fills the cold store in the
# fruit off-season: potatoes are bought in the window, held in the same
# stores as fruit (sharing cold_storage_cap), and exported week by week.
# All values illustrative (see data file).
param potato_supply_week {WEEKS} >= 0;        # Tons procurable per week
param potato_procure_cost {COLD_STORAGES} >= 0; # USD/ton delivered to store
param potato_holding_cost >= 0;               # USD per ton-week (bulk chamber)
param potato_to_port_cost {COLD_STORAGES} >= 0; # USD/ton, store to Nhava Sheva
param potato_handling_cost >= 0;              # USD/ton exported (stuffing/docs)
param potato_export_price {SAUDI_PORTS} >= 0; # USD/ton, CFR Saudi port
param potato_freight_reefer {SAUDI_PORTS} >= 0; # USD per 40ft reefer ex Nhava
param potato_export_cap_week >= 0;            # Tons/week, reefer programme cap
param lt_potato_export {SAUDI_PORTS} >= 0, integer; # Weeks, dispatch to arrival

# --- STOCHASTIC INCOTERMS + CARBON ACCOUNTING (SYNTHETIC) -------------------
# Freight scenarios are SYNTHETIC: invented multipliers and probabilities
# for method demonstration, not a freight forecast. The purchasing term is
# the here-and-now (first-stage) decision, chosen before the scenario is
# known; flows are recourse decisions that adapt per scenario.
# stochastic_incoterms.run evaluates each term across all scenarios and
# reports expected profit, worst case and regret vs perfect information.
param freight_mult {SCENARIOS} > 0;   # Multiplier on buyer-paid reefer rates
param scenario_prob {SCENARIOS} >= 0; # Synthetic probabilities, sum to 1

# Carbon factors are SYNTHETIC round values (tCO2e), labelled as such:
# per reefer on each sea leg, per potato reefer, per cold-store ton-week,
# plus a fixed weekly store footprint (refrigeration plant running whether
# the store is full or empty -- this is what makes empty capacity visible
# in CO2e per delivered tonne).
param co2_reefer_leg1 >= 0;        # tCO2e per reefer, Chile -> hub
param co2_reefer_leg2 >= 0;        # tCO2e per reefer, hub -> Nhava Sheva
param co2_potato_reefer >= 0;      # tCO2e per reefer, Nhava Sheva -> Saudi
param co2_cold_ton_week >= 0;      # tCO2e per ton-week in cold storage
param co2_store_fixed_week >= 0;   # tCO2e per store per week, fixed


# ==============================================================================
# DECISION VARIABLES
# ==============================================================================

# Echelon 1: packhouse to Chilean port (tons)
var ShipChile {PACKHOUSES, CHILE_PORTS, PRODUCTS, WEEKS} >= 0;

# Echelon 2: maritime legs 1 and 2 (tons and integer 40ft reefers)
var FlowLeg1 {CHILE_PORTS, TRANSSHIP_HUBS, PRODUCTS, WEEKS} >= 0;
var ReefersLeg1 {CHILE_PORTS, TRANSSHIP_HUBS, TEMP_ZONES, WEEKS} >= 0, integer;
var FlowLeg2 {TRANSSHIP_HUBS, INDIA_PORTS, PRODUCTS, WEEKS} >= 0;
var ReefersLeg2 {TRANSSHIP_HUBS, INDIA_PORTS, TEMP_ZONES, WEEKS} >= 0, integer;

# Echelon 3: Nhava Sheva clearance, cold-store inventory, market delivery
var ClearedImport {INDIA_PORTS, PRODUCTS, WEEKS} >= 0;
var ShipToColdStore {INDIA_PORTS, COLD_STORAGES, PRODUCTS, WEEKS} >= 0;
var InvColdStore {COLD_STORAGES, PRODUCTS, 0..T} >= 0;
var DeliverMarket {COLD_STORAGES, MARKETS, PRODUCTS, WEEKS} >= 0;
var SpoiledQty {COLD_STORAGES, PRODUCTS, WEEKS} >= 0;
var UnmetDemand {MARKETS, PRODUCTS, WEEKS} >= 0;

# Incoterms choice and linearisation auxiliaries. BuyerReefers* equals the
# physical reefer count under FOB (buyer pays freight) and 0 under CFR/CIF
# (freight is inside the seller's price). SellerFreightTons / SellerInsuredTons
# / BuyerInsuredTons do the same job for per-ton charges.
var ChooseTerm {TERMS} binary;
var BuyerReefersLeg1 {CHILE_PORTS, TRANSSHIP_HUBS, TEMP_ZONES, WEEKS} >= 0, integer;
var BuyerReefersLeg2 {TRANSSHIP_HUBS, INDIA_PORTS, TEMP_ZONES, WEEKS} >= 0, integer;
var SellerFreightTons {PRODUCTS} >= 0;
var SellerInsuredTons {PRODUCTS} >= 0;
var BuyerInsuredTons {PRODUCTS} >= 0;

# Off-season potato export: procurement into cold stores, inventory held
# alongside fruit, weekly exports to Saudi ports in integer reefers.
var PotatoProcure {COLD_STORAGES, WEEKS} >= 0;
var PotatoInv {COLD_STORAGES, 0..T} >= 0;
var PotatoExport {COLD_STORAGES, SAUDI_PORTS, WEEKS} >= 0;
var PotatoReefers {SAUDI_PORTS, WEEKS} >= 0, integer;

# Total emissions of the current plan (reporting only, not in the objective;
# synthetic factors above). Fixed store footprint is included so that
# filling empty capacity shows up in CO2e per delivered tonne.
var Total_CO2e =
    co2_reefer_leg1 * sum {cp in CHILE_PORTS, h in TRANSSHIP_HUBS,
                           z in TEMP_ZONES, t in WEEKS} ReefersLeg1[cp, h, z, t]
  + co2_reefer_leg2 * sum {h in TRANSSHIP_HUBS, ip in INDIA_PORTS,
                           z in TEMP_ZONES, t in WEEKS} ReefersLeg2[h, ip, z, t]
  + co2_potato_reefer * sum {sp in SAUDI_PORTS, t in WEEKS} PotatoReefers[sp, t]
  + co2_cold_ton_week * (sum {cs in COLD_STORAGES, p in PRODUCTS, t in WEEKS}
                             InvColdStore[cs, p, t]
                         + sum {cs in COLD_STORAGES, t in WEEKS}
                             PotatoInv[cs, t])
  + co2_store_fixed_week * card(COLD_STORAGES) * T;

# ==============================================================================
# OBJECTIVE: MAXIMISE NET SUPPLY-CHAIN PROFIT (USD)
# ==============================================================================
maximize Net_Supply_Chain_Profit:
    # 1. Market revenue, counted in the week of ARRIVAL at the market.
    #    Deliveries arriving after week T earn nothing and are forbidden below.
    sum {cs in COLD_STORAGES, m in MARKETS, p in PRODUCTS, t in WEEKS:
         t + lt_last_mile[cs, m] <= T}
        selling_price[m, p] * DeliverMarket[cs, m, p, t]

    # 2. Less unmet-demand penalty (service level is a decision, not an accident)
    - sum {m in MARKETS, p in PRODUCTS, t in WEEKS: t >= first_service_week}
        unmet_penalty[p] * UnmetDemand[m, p, t]

    # 3. Less procurement at the FOB (on-board) goods price
    - sum {ph in PACKHOUSES, cp in CHILE_PORTS, p in PRODUCTS, t in WEEKS}
        fob_price[p] * ShipChile[ph, cp, p, t]

    # 4. Less purchasing-term charges. Under FOB the buyer pays reefer freight
    #    and hub handling directly (BuyerReefers*) and insures the cargo;
    #    under CFR/CIF freight is charged per ton inside the seller's price,
    #    and under CIF insurance is too. Exactly one of these blocks is live,
    #    selected by ChooseTerm -- freight is never paid twice.
    - sum {cp in CHILE_PORTS, h in TRANSSHIP_HUBS, z in TEMP_ZONES, t in WEEKS}
        (cost_reefer_leg1[cp, h] + cost_transship_hub[h]) * BuyerReefersLeg1[cp, h, z, t]
    - sum {h in TRANSSHIP_HUBS, ip in INDIA_PORTS, z in TEMP_ZONES, t in WEEKS}
        cost_reefer_leg2[h, ip] * BuyerReefersLeg2[h, ip, z, t]
    - sum {p in PRODUCTS} seller_freight_per_ton[p] * SellerFreightTons[p]
    - sum {p in PRODUCTS} seller_insurance_per_ton[p] * SellerInsuredTons[p]
    - sum {p in PRODUCTS} buyer_insurance_rate * cif_value[p] * BuyerInsuredTons[p]

    # 5. Less import duty on the CIF proxy value, and clearance demurrage.
    #    Duty is charged on every ton that departs a hub early enough to clear
    #    within the horizon.
    - sum {h in TRANSSHIP_HUBS, ip in INDIA_PORTS, p in PRODUCTS, t in WEEKS:
           t + lt_leg2[h, ip] + lt_customs[ip, p] <= T}
        import_duty_rate[ip, p] * cif_value[p] * FlowLeg2[h, ip, p, t]
    - sum {ip in INDIA_PORTS, p in PRODUCTS, t in WEEKS}
        port_demurrage_cost[ip] * lt_customs[ip, p] * ClearedImport[ip, p, t]

    # 6. Less Indian cold-chain transport, storage, spoilage, last mile
    - sum {ip in INDIA_PORTS, cs in COLD_STORAGES, p in PRODUCTS, t in WEEKS}
        cost_india_linehaul[ip, cs] * ShipToColdStore[ip, cs, p, t]
    - sum {cs in COLD_STORAGES, p in PRODUCTS, t in WEEKS}
        (cost_cold_storage[cs] * InvColdStore[cs, p, t]
         + spoilage_penalty[p] * SpoiledQty[cs, p, t])
    - sum {cs in COLD_STORAGES, m in MARKETS, p in PRODUCTS, t in WEEKS}
        cost_last_mile[cs, m] * DeliverMarket[cs, m, p, t]

    # 7. Plus the off-season potato export margin: CFR Saudi revenue (counted
    #    on arrival, so late dispatches earn nothing and are forbidden below)
    #    minus procurement, holding, store-to-port transport, handling and
    #    reefer freight ex Nhava Sheva.
    + sum {cs in COLD_STORAGES, sp in SAUDI_PORTS, t in WEEKS:
           t + lt_potato_export[sp] <= T}
        potato_export_price[sp] * PotatoExport[cs, sp, t]
    - sum {cs in COLD_STORAGES, t in WEEKS}
        (potato_procure_cost[cs] * PotatoProcure[cs, t]
         + potato_holding_cost * PotatoInv[cs, t])
    - sum {cs in COLD_STORAGES, sp in SAUDI_PORTS, t in WEEKS}
        (potato_to_port_cost[cs] + potato_handling_cost) * PotatoExport[cs, sp, t]
    - sum {sp in SAUDI_PORTS, t in WEEKS}
        potato_freight_reefer[sp] * PotatoReefers[sp, t];

# ==============================================================================
# CONSTRAINTS
# ==============================================================================

# 1. Chilean harvest supply limit
subject to Harvest_Availability {ph in PACKHOUSES, p in PRODUCTS, t in WEEKS}:
    sum {cp in CHILE_PORTS} ShipChile[ph, cp, p, t] <= harvest_supply[ph, p];

# 2. Flow conservation at Chilean ports (no port inventory: arrivals depart
#    on leg 1 in the same week they reach the port)
subject to Chile_Port_Balance {cp in CHILE_PORTS, p in PRODUCTS, t in WEEKS}:
    sum {ph in PACKHOUSES: t - lt_inland_chile[ph, cp] >= 1}
        ShipChile[ph, cp, p, t - lt_inland_chile[ph, cp]]
    = sum {h in TRANSSHIP_HUBS} FlowLeg1[cp, h, p, t];

# 3. Reefer packing with temperature segregation, leg 1: products sharing a
#    temperature zone may consolidate into the same container; products in
#    different zones may not. This is where container trips are saved.
subject to Leg1_Reefer_Packing
    {cp in CHILE_PORTS, h in TRANSSHIP_HUBS, z in TEMP_ZONES, t in WEEKS}:
    sum {p in PRODUCTS: prod_temp[p] = z} FlowLeg1[cp, h, p, t]
    <= reefer_cap_tons * ReefersLeg1[cp, h, z, t];

subject to Chile_Port_Capacity {cp in CHILE_PORTS, t in WEEKS}:
    sum {h in TRANSSHIP_HUBS, z in TEMP_ZONES} ReefersLeg1[cp, h, z, t]
    <= port_reefer_cap[cp, t];

# 4. Transshipment hub flow conservation (no hub inventory)
subject to Transshipment_Balance {h in TRANSSHIP_HUBS, p in PRODUCTS, t in WEEKS}:
    sum {cp in CHILE_PORTS: t - lt_leg1[cp, h] >= 1}
        FlowLeg1[cp, h, p, t - lt_leg1[cp, h]]
    = sum {ip in INDIA_PORTS} FlowLeg2[h, ip, p, t];

# 5. Reefer packing and hub capacity, leg 2 (hub to Nhava Sheva)
subject to Leg2_Reefer_Packing
    {h in TRANSSHIP_HUBS, ip in INDIA_PORTS, z in TEMP_ZONES, t in WEEKS}:
    sum {p in PRODUCTS: prod_temp[p] = z} FlowLeg2[h, ip, p, t]
    <= reefer_cap_tons * ReefersLeg2[h, ip, z, t];

subject to Hub_Throughput_Cap {h in TRANSSHIP_HUBS, t in WEEKS}:
    sum {ip in INDIA_PORTS, z in TEMP_ZONES} ReefersLeg2[h, ip, z, t]
    <= hub_transship_cap[h, t];

# 6. Nhava Sheva arrival and customs/phytosanitary clearance
subject to JNPT_Customs_Clearance {ip in INDIA_PORTS, p in PRODUCTS, t in WEEKS}:
    ClearedImport[ip, p, t]
    = sum {h in TRANSSHIP_HUBS: t - lt_leg2[h, ip] - lt_customs[ip, p] >= 1}
        FlowLeg2[h, ip, p, t - lt_leg2[h, ip] - lt_customs[ip, p]];

subject to JNPT_Terminal_Cap {ip in INDIA_PORTS, t in WEEKS}:
    sum {p in PRODUCTS} ClearedImport[ip, p, t]
    <= jnpt_clearance_cap[ip, t] * reefer_cap_tons;

# 7. Dispatch from Nhava Sheva to regional cold stores (no port inventory)
subject to JNPT_Dispatch_Balance {ip in INDIA_PORTS, p in PRODUCTS, t in WEEKS}:
    ClearedImport[ip, p, t] = sum {cs in COLD_STORAGES} ShipToColdStore[ip, cs, p, t];

# 8. Regional cold-store inventory balance
subject to Initial_Cold_Inv {cs in COLD_STORAGES, p in PRODUCTS}:
    InvColdStore[cs, p, 0] = 0;

subject to Cold_Storage_Balance {cs in COLD_STORAGES, p in PRODUCTS, t in WEEKS}:
    InvColdStore[cs, p, t] = InvColdStore[cs, p, t - 1]
        + sum {ip in INDIA_PORTS: t - lt_india_dist[ip, cs] >= 1}
            ShipToColdStore[ip, cs, p, t - lt_india_dist[ip, cs]]
        - sum {m in MARKETS} DeliverMarket[cs, m, p, t]
        - SpoiledQty[cs, p, t];

subject to Cold_Storage_Capacity {cs in COLD_STORAGES, t in WEEKS}:
    sum {p in PRODUCTS} InvColdStore[cs, p, t] + PotatoInv[cs, t]
    <= cold_storage_cap[cs];

# 9. Cold-store dwell limit. End-of-week inventory may not exceed arrivals
#    inside the dwell window, so stock older than max_cold_dwell must have
#    been delivered or spoiled. This is an aggregate (FIFO-style) ageing
#    constraint, not true cohort tracking: fresh arrivals can mask old stock.
#    max_cold_dwell = 0 (cherries) forces same-week pass-through.
subject to Cold_Dwell_Limit {cs in COLD_STORAGES, p in PRODUCTS, t in WEEKS}:
    InvColdStore[cs, p, t]
    <= sum {tau in max(1, t - max_cold_dwell[p] + 1)..t,
            ip in INDIA_PORTS: tau - lt_india_dist[ip, cs] >= 1}
        ShipToColdStore[ip, cs, p, tau - lt_india_dist[ip, cs]];

# 10. Only shelf-life-feasible cold-store/market/product routes may deliver,
#     and nothing may be dispatched so late that it arrives after week T.
subject to Delivery_Route_Allowed
    {(cs, m, p) in {COLD_STORAGES, MARKETS, PRODUCTS} diff ALLOWED_DELIVERY,
     t in WEEKS}:
    DeliverMarket[cs, m, p, t] = 0;

subject to No_Late_Dispatch
    {cs in COLD_STORAGES, m in MARKETS, p in PRODUCTS, t in WEEKS:
     t + lt_last_mile[cs, m] > T}:
    DeliverMarket[cs, m, p, t] = 0;

# 11. Market demand: arrivals plus explicit unmet demand meet demand exactly.
#     Early weeks cannot be served (the pipeline starts empty), so unmet
#     demand there is structural and reported, not hidden.
subject to Market_Demand_Balance {m in MARKETS, p in PRODUCTS, t in WEEKS}:
    sum {cs in COLD_STORAGES: t - lt_last_mile[cs, m] >= 1}
        DeliverMarket[cs, m, p, t - lt_last_mile[cs, m]]
    + UnmetDemand[m, p, t]
    = market_demand[m, p];

# 12. Incoterms: exactly one purchasing term for the season.
subject to One_Term: sum {k in TERMS} ChooseTerm[k] = 1;

# Buyer-paid reefers track physical reefers under FOB, and are zero otherwise.
# (Port/hub weekly reefer caps bound the big-M.)
subject to Buyer_Reefers1_Upper
    {cp in CHILE_PORTS, h in TRANSSHIP_HUBS, z in TEMP_ZONES, t in WEEKS}:
    BuyerReefersLeg1[cp, h, z, t] <= ReefersLeg1[cp, h, z, t];
subject to Buyer_Reefers1_Term
    {cp in CHILE_PORTS, h in TRANSSHIP_HUBS, z in TEMP_ZONES, t in WEEKS}:
    BuyerReefersLeg1[cp, h, z, t] <= port_reefer_cap[cp, t] * ChooseTerm['FOB'];
subject to Buyer_Reefers1_Lower
    {cp in CHILE_PORTS, h in TRANSSHIP_HUBS, z in TEMP_ZONES, t in WEEKS}:
    BuyerReefersLeg1[cp, h, z, t]
    >= ReefersLeg1[cp, h, z, t] - port_reefer_cap[cp, t] * (1 - ChooseTerm['FOB']);

subject to Buyer_Reefers2_Upper
    {h in TRANSSHIP_HUBS, ip in INDIA_PORTS, z in TEMP_ZONES, t in WEEKS}:
    BuyerReefersLeg2[h, ip, z, t] <= ReefersLeg2[h, ip, z, t];
subject to Buyer_Reefers2_Term
    {h in TRANSSHIP_HUBS, ip in INDIA_PORTS, z in TEMP_ZONES, t in WEEKS}:
    BuyerReefersLeg2[h, ip, z, t] <= hub_transship_cap[h, t] * ChooseTerm['FOB'];
subject to Buyer_Reefers2_Lower
    {h in TRANSSHIP_HUBS, ip in INDIA_PORTS, z in TEMP_ZONES, t in WEEKS}:
    BuyerReefersLeg2[h, ip, z, t]
    >= ReefersLeg2[h, ip, z, t] - hub_transship_cap[h, t] * (1 - ChooseTerm['FOB']);

# Per-ton term charges apply to shipped tons, switched by the chosen term.
subject to Seller_Freight_Tons_Upper {p in PRODUCTS}:
    SellerFreightTons[p]
    <= sum {ph in PACKHOUSES, cp in CHILE_PORTS, t in WEEKS} ShipChile[ph, cp, p, t];
subject to Seller_Freight_Tons_Term {p in PRODUCTS}:
    SellerFreightTons[p] <= max_tons[p] * (ChooseTerm['CFR'] + ChooseTerm['CIF']);
subject to Seller_Freight_Tons_Lower {p in PRODUCTS}:
    SellerFreightTons[p]
    >= sum {ph in PACKHOUSES, cp in CHILE_PORTS, t in WEEKS} ShipChile[ph, cp, p, t]
       - max_tons[p] * ChooseTerm['FOB'];

subject to Seller_Insured_Tons_Upper {p in PRODUCTS}:
    SellerInsuredTons[p]
    <= sum {ph in PACKHOUSES, cp in CHILE_PORTS, t in WEEKS} ShipChile[ph, cp, p, t];
subject to Seller_Insured_Tons_Term {p in PRODUCTS}:
    SellerInsuredTons[p] <= max_tons[p] * ChooseTerm['CIF'];
subject to Seller_Insured_Tons_Lower {p in PRODUCTS}:
    SellerInsuredTons[p]
    >= sum {ph in PACKHOUSES, cp in CHILE_PORTS, t in WEEKS} ShipChile[ph, cp, p, t]
       - max_tons[p] * (1 - ChooseTerm['CIF']);

subject to Buyer_Insured_Tons_Upper {p in PRODUCTS}:
    BuyerInsuredTons[p]
    <= sum {ph in PACKHOUSES, cp in CHILE_PORTS, t in WEEKS} ShipChile[ph, cp, p, t];
subject to Buyer_Insured_Tons_Term {p in PRODUCTS}:
    BuyerInsuredTons[p] <= max_tons[p] * (1 - ChooseTerm['CIF']);
subject to Buyer_Insured_Tons_Lower {p in PRODUCTS}:
    BuyerInsuredTons[p]
    >= sum {ph in PACKHOUSES, cp in CHILE_PORTS, t in WEEKS} ShipChile[ph, cp, p, t]
       - max_tons[p] * ChooseTerm['CIF'];

# 13. Off-season potato export. Procurement is limited to the harvest
#     window; exports run at the capped weekly reefer-programme rate, so
#     stock bought in the window must be held in the cold store (sharing
#     capacity with fruit, constraint 8) and drawn down week by week.
subject to Potato_Supply_Window {t in WEEKS}:
    sum {cs in COLD_STORAGES} PotatoProcure[cs, t] <= potato_supply_week[t];

subject to Potato_Initial_Inv {cs in COLD_STORAGES}:
    PotatoInv[cs, 0] = 0;

subject to Potato_Inv_Balance {cs in COLD_STORAGES, t in WEEKS}:
    PotatoInv[cs, t] = PotatoInv[cs, t - 1] + PotatoProcure[cs, t]
        - sum {sp in SAUDI_PORTS} PotatoExport[cs, sp, t];

subject to Potato_Export_Packing {sp in SAUDI_PORTS, t in WEEKS}:
    sum {cs in COLD_STORAGES} PotatoExport[cs, sp, t]
    <= reefer_cap_tons * PotatoReefers[sp, t];

subject to Potato_Export_Cap {t in WEEKS}:
    sum {cs in COLD_STORAGES, sp in SAUDI_PORTS} PotatoExport[cs, sp, t]
    <= potato_export_cap_week;

subject to Potato_No_Late_Export
    {cs in COLD_STORAGES, sp in SAUDI_PORTS, t in WEEKS:
     t + lt_potato_export[sp] > T}:
    PotatoExport[cs, sp, t] = 0;
