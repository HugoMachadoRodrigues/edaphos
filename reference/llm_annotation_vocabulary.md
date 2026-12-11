# Canonical pedometric vocabulary for LLM-KG claims

Controlled list of variable names used by the prompt template in
[`causal_llm_extract()`](https://hugomachadorodrigues.github.io/edaphos/reference/causal_llm_extract.md)
and by the gold-standard annotation tooling. Keeping these labels stable
across thousands of abstracts is essential for computing precision /
recall against the gold standard: free-form labels like `"tree_cover"`
vs `"tree cover"` vs `"vegetation_cover"` would artificially depress
matching accuracy.

## Usage

``` r
llm_annotation_vocabulary(definitions = FALSE)
```

## Arguments

- definitions:

  If `TRUE`, return a data frame with each term's group, definition and
  the gold-standard version that introduced it.

## Value

Character vector of canonical variable names, or, with
`definitions = TRUE`, a data frame with columns `term`, `group`,
`definition` and `since`.

## Details

The first 22 terms are the vocabulary of the first (synthetic) gold
standard. The second gold standard, built on published abstracts, added
soil properties and, above all, management terms with a defined
direction: a claim such as "converting native Cerrado to pasture lowered
carbon stocks" is `native_vegetation_conversion -> soc` with polarity
`"-"`, which the generic `land_use` cannot express without an ambiguous
sign.

Polarity is always read as: increasing the cause (or moving to the named
practice, relative to its usual alternative) increases (`"+"`) or
decreases (`"-"`) the effect.

## Examples

``` r
head(llm_annotation_vocabulary(), 10)
#>  [1] "precipitation"             "mean_annual_precipitation"
#>  [3] "temperature"               "mean_annual_temperature"  
#>  [5] "elevation"                 "slope"                    
#>  [7] "aspect"                    "twi"                      
#>  [9] "clay"                      "sand"                     
voc <- llm_annotation_vocabulary(definitions = TRUE)
voc[voc$group == "management", c("term", "definition")]
#>                            term
#> 36                     land_use
#> 37               fire_frequency
#> 38 native_vegetation_conversion
#> 39          pasture_degradation
#> 40                   no_tillage
#> 41                  cover_crops
#> 42           integrated_systems
#> 43                fertilization
#> 44                       liming
#> 45            grazing_intensity
#> 46                   irrigation
#>                                                                                                                                                            definition
#> 36 a land-use contrast no directional term below covers; avoid when one does. Polarity: the later or more intensive use relative to the earlier or less intensive one
#> 37                                                                                                                    burning: its frequency, or burnt versus unburnt
#> 38                                                                              clearing native vegetation for crops, pasture or plantations: converted versus native
#> 39                                                                                                                                 degraded versus productive pasture
#> 40                                                                                                              no-till or direct seeding versus conventional tillage
#> 41                                                                                                              cover crops or crop rotation with them versus without
#> 42                                                                                             integrated crop-livestock(-forest) or agroforestry versus a single use
#> 43                                                               mineral or organic fertiliser, manure, sludge, vinasse, biochar or other amendment: more versus less
#> 44                                                                                                                                  lime or gypsum applied versus not
#> 45                                                                                                                                  stocking rate or grazing pressure
#> 46                                                                                                                                          irrigated versus rain-fed
```
