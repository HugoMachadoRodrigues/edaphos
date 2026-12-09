# Annotation rules: causal claims in soil-carbon abstracts

Cerrado gold standard, version 2.1, 2026-12-09. edaphos 2.0.0.

These are the rules the 350 claims of the gold standard follow. They are
read from the reasons the author recorded for each of the 484 review
decisions (`inst/extdata/cerrado_gold_v2_review_audit.csv`). A claim has a
cause, an effect, a direction (polarity), the passage of the abstract that
asserts it, and a strength (confidence). An abstract may assert no claim.

## What counts as a claim

1. **The abstract asserts it**: a result, or a mechanism stated as fact.
   Aims, hypotheses, questions and "we evaluated X" are not claims.
2. **Cause and effect are vocabulary terms** (table below). If the abstract
   speaks of something the vocabulary does not cover, there is no claim.
   Choose the most specific term that fits: "annual rainfall" is
   `mean_annual_precipitation`, "tree cover" is `vegetation`.
3. **Polarity is a sign**: raising the cause, or adopting the named
   practice instead of its usual alternative, raises (`+`) or lowers (`-`)
   the effect. "Reduces SOC" is `-`. A conditional claim ("reduces SOC if
   stocking exceeds 2 AU/ha") keeps its sign; lower the confidence instead.
4. **One claim per direct link**. "Rainfall raises plant production, which
   raises SOC" is two claims (`precipitation -> vegetation` and
   `vegetation -> soc`), not one indirect claim.
5. **No direction, no claim**. Reject a link whose direction is unstated
   or mixed ("SOC varied with land use").

### Cases to decide consistently

- **Correlations and associations.** A correlation (for example between
  bulk density and SOC), or a property that is merely higher where another
  is higher, does not establish which drives which: no claim. Record it
  only if the abstract itself asserts the causal direction.
- **Seasons.** A wet-season against dry-season contrast is not a rainfall
  contrast, because temperature, vegetation and management change with the
  season too: no `precipitation` claim.
- **Combined treatments.** When two practices or factors were applied
  together (no-till with a crop rotation, warming with less rainfall), an
  effect the abstract does not isolate belongs to neither: no claim for
  either. A land-use conversion that brings several changes at once is
  one claim on `native_vegetation_conversion` or `land_use`, not one per
  change.
- **Background sentences.** A mechanism stated in the introduction as
  established fact is a claim, at confidence 0.6.
- **Studies outside the Cerrado** are annotated the same way.

## The fields

- **Cause** and **effect**: vocabulary terms, never the same term.
- **Polarity**: `+` or `-`, as defined above.
- **Evidence**: the sentence of the abstract that asserts the claim,
  exactly as written (two sentences, in order, if both are needed). In
  version 2.1 each claim also records where the passage sits in the
  abstract (`evidence_start`, `evidence_end`) and how it was located
  (`evidence_source`).
- **Confidence**, how strongly the abstract asserts the claim:
  - **0.9** a measured result, from a comparison or experiment the study
    reports;
  - **0.6** a mechanism or result stated without the study's own
    measurement (background, or a qualitative statement);
  - **0.3** a suggestion ("may", "could", "suggests").

  Of the 350 claims, 319 use these three levels; 31 keep an intermediate
  value (0.7 or 0.8) from the draft the author edited.

## Vocabulary

| Term | Group | Definition |
|:--|:--|:--|
| `precipitation` | climate | rainfall amount, any period |
| `mean_annual_precipitation` | climate | long-term mean annual rainfall |
| `temperature` | climate | air or soil temperature, any period |
| `mean_annual_temperature` | climate | long-term mean annual air temperature |
| `elevation` | topography | height above sea level |
| `slope` | topography | slope gradient |
| `aspect` | topography | slope orientation |
| `twi` | topography | topographic wetness index, or landscape position that accumulates water |
| `clay` | texture and physics | clay content |
| `sand` | texture and physics | sand content |
| `silt` | texture and physics | silt content |
| `bulk_density` | texture and physics | soil bulk density; compaction raises it |
| `porosity` | texture and physics | total, macro- or microporosity |
| `aggregate_stability` | texture and physics | aggregate stability or mean weight diameter |
| `soil_moisture` | texture and physics | soil water content or water retention |
| `infiltration` | texture and physics | water infiltration rate or hydraulic conductivity |
| `runoff` | texture and physics | surface runoff volume |
| `penetration_resistance` | texture and physics | penetration resistance or soil strength |
| `soil_depth` | texture and physics | depth in the profile; as a cause, deeper versus shallower |
| `soc` | chemistry | soil organic carbon or organic matter: content, stock or a fraction of it |
| `ph` | chemistry | soil pH; acidity lowers it |
| `cec` | chemistry | cation exchange capacity |
| `parent_material` | chemistry | parent rock or sediment |
| `nitrogen` | chemistry | soil total or mineral nitrogen |
| `phosphorus` | chemistry | soil available or total phosphorus |
| `exchangeable_bases` | chemistry | exchangeable Ca, Mg or K, or base saturation |
| `vegetation` | biology | native vegetation cover, biomass or density |
| `ndvi` | biology | a vegetation index from remote sensing |
| `root_biomass` | biology | root biomass or root length |
| `litter_input` | biology | litter, residue or straw added to the soil |
| `microbial_biomass` | biology | soil microbial biomass or a microbial community measure |
| `soil_respiration` | biology | soil CO2 efflux or respiration |
| `enzyme_activity` | biology | soil enzyme activity |
| `greenhouse_gas_emissions` | biology | soil N2O or CH4 emission (CH4 uptake counts as negative emission) |
| `crop_yield` | biology | crop or pasture yield or productivity |
| `land_use` | management | a land-use contrast no directional term below covers; avoid when one does. Polarity: the later or more intensive use relative to the earlier or less intensive one |
| `fire_frequency` | management | burning: its frequency, or burnt versus unburnt |
| `native_vegetation_conversion` | management | clearing native vegetation for crops, pasture or plantations: converted versus native |
| `pasture_degradation` | management | degraded versus productive pasture |
| `no_tillage` | management | no-till or direct seeding versus conventional tillage |
| `cover_crops` | management | cover crops or crop rotation with them versus without |
| `integrated_systems` | management | integrated crop-livestock(-forest) or agroforestry versus a single use |
| `fertilization` | management | mineral or organic fertiliser, manure, sludge, vinasse, biochar or other amendment: more versus less |
| `liming` | management | lime or gypsum applied versus not |
| `grazing_intensity` | management | stocking rate or grazing pressure |
| `irrigation` | management | irrigated versus rain-fed |
| `erosion` | processes | soil loss by water or wind |
| `weathering` | processes | degree of mineral weathering |

