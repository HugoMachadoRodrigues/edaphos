#!/usr/bin/env Rscript
# ---------------------------------------------------------------------------
# data-raw/llm_gold_annotation_guide.R
#
# Writes the annotation rules of the Cerrado gold standard, shipped with
# version 2.1 so that anyone extending or re-checking it applies the same
# rules. The rules are those the author applied to v2
# (data-raw/llm_gold_v2_REVIEW.md), written for an annotator who starts from
# a blank page; the vocabulary table is read from the package, so the guide
# cannot drift from the terms the app offers.
#
# Output: data-raw/llm_gold_annotation_guide.md
# ---------------------------------------------------------------------------

suppressMessages(pkgload::load_all(".", quiet = TRUE))
OUT <- "data-raw/llm_gold_annotation_guide.md"
v <- llm_annotation_vocabulary(definitions = TRUE)
vt <- c("| Term | Group | Definition |", "|:--|:--|:--|",
        sprintf("| `%s` | %s | %s |", v$term, v$group, v$definition))

guide <- c(
"# Annotation rules: causal claims in soil-carbon abstracts",
"",
sprintf("Cerrado gold standard, version 2.1, %s. edaphos %s.",
        format(Sys.Date()),
        as.character(utils::packageVersion("edaphos"))),
"",
"These are the rules the 350 claims of the gold standard follow. They are",
"read from the reasons the author recorded for each of the 484 review",
"decisions (`inst/extdata/cerrado_gold_v2_review_audit.csv`). A claim has a",
"cause, an effect, a direction (polarity), the passage of the abstract that",
"asserts it, and a strength (confidence). An abstract may assert no claim.",
"",
"## What counts as a claim",
"",
"1. **The abstract asserts it**: a result, or a mechanism stated as fact.",
"   Aims, hypotheses, questions and \"we evaluated X\" are not claims.",
"2. **Cause and effect are vocabulary terms** (table below). If the abstract",
"   speaks of something the vocabulary does not cover, there is no claim.",
"   Choose the most specific term that fits: \"annual rainfall\" is",
"   `mean_annual_precipitation`, \"tree cover\" is `vegetation`.",
"3. **Polarity is a sign**: raising the cause, or adopting the named",
"   practice instead of its usual alternative, raises (`+`) or lowers (`-`)",
"   the effect. \"Reduces SOC\" is `-`. A conditional claim (\"reduces SOC if",
"   stocking exceeds 2 AU/ha\") keeps its sign; lower the confidence instead.",
"4. **One claim per direct link**. \"Rainfall raises plant production, which",
"   raises SOC\" is two claims (`precipitation -> vegetation` and",
"   `vegetation -> soc`), not one indirect claim.",
"5. **No direction, no claim**. Reject a link whose direction is unstated",
"   or mixed (\"SOC varied with land use\").",
"",
"### Cases to decide consistently",
"",
"- **Correlations and associations.** A correlation (for example between",
"  bulk density and SOC), or a property that is merely higher where another",
"  is higher, does not establish which drives which: no claim. Record it",
"  only if the abstract itself asserts the causal direction.",
"- **Seasons.** A wet-season against dry-season contrast is not a rainfall",
"  contrast, because temperature, vegetation and management change with the",
"  season too: no `precipitation` claim.",
"- **Combined treatments.** When two practices or factors were applied",
"  together (no-till with a crop rotation, warming with less rainfall), an",
"  effect the abstract does not isolate belongs to neither: no claim for",
"  either. A land-use conversion that brings several changes at once is",
"  one claim on `native_vegetation_conversion` or `land_use`, not one per",
"  change.",
"- **Background sentences.** A mechanism stated in the introduction as",
"  established fact is a claim, at confidence 0.6.",
"- **Studies outside the Cerrado** are annotated the same way.",
"",
"## The fields",
"",
"- **Cause** and **effect**: vocabulary terms, never the same term.",
"- **Polarity**: `+` or `-`, as defined above.",
"- **Evidence**: the sentence of the abstract that asserts the claim,",
"  exactly as written (two sentences, in order, if both are needed). In",
"  version 2.1 each claim also records where the passage sits in the",
"  abstract (`evidence_start`, `evidence_end`) and how it was located",
"  (`evidence_source`).",
"- **Confidence**, how strongly the abstract asserts the claim:",
"  - **0.9** a measured result, from a comparison or experiment the study",
"    reports;",
"  - **0.6** a mechanism or result stated without the study's own",
"    measurement (background, or a qualitative statement);",
"  - **0.3** a suggestion (\"may\", \"could\", \"suggests\").",
"",
"  Of the 350 claims, 319 use these three levels; 31 keep an intermediate",
"  value (0.7 or 0.8) from the draft the author edited.",
"",
"## Vocabulary",
"",
vt,
"")
writeLines(guide, OUT)
message("wrote ", OUT)
