skip_if_no_igraph <- function() {
  skip_if_not_installed("igraph")
}
skip_if_no_dagitty <- function() {
  skip_if_not_installed("dagitty")
}

test_that("causal_kg_new() returns an empty KG", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  expect_s3_class(kg, "edaphos_causal_kg")
  expect_identical(nrow(causal_kg_edges(kg)), 0L)
})

test_that("causal_kg_add_edge normalises node names and stores metadata", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(
    kg, "Mean Annual Precipitation", "organic-matter accumulation",
    source     = "Ferreira 2021",
    evidence   = "MAP drives SOC accumulation.",
    confidence = 0.9
  )
  e <- causal_kg_edges(kg)
  expect_identical(e$cause,  "mean_annual_precipitation")
  expect_identical(e$effect, "organic_matter_accumulation")
  expect_equal(e$confidence, 0.9)
  expect_false(is.na(e$timestamp))
})

test_that("duplicate edges merge (max confidence, concat evidence)", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "precip", "soc",
                           source = "A", evidence = "text-A",
                           confidence = 0.7)
  kg <- causal_kg_add_edge(kg, "precip", "soc",
                           source = "B", evidence = "text-B",
                           confidence = 0.9)
  e <- causal_kg_edges(kg)
  expect_identical(nrow(e), 1L)
  expect_equal(e$confidence, 0.9)
  expect_true(grepl("text-A", e$evidence, fixed = TRUE))
  expect_true(grepl("text-B", e$evidence, fixed = TRUE))
})

test_that("self-loops are rejected", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  expect_error(
    causal_kg_add_edge(kg, "soc", "soc", confidence = 0.8),
    "Self-loops"
  )
})

test_that("introducing a cycle warns and keeps the edge (cycle check)", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "a", "b", confidence = 0.9)
  kg <- causal_kg_add_edge(kg, "b", "c", confidence = 0.9)
  expect_warning(
    causal_kg_add_edge(kg, "c", "a", confidence = 0.9),
    "cycle"
  )
})

test_that("causal_kg_to_dagitty honours min_confidence", {
  skip_if_no_igraph(); skip_if_no_dagitty()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "x", "y", confidence = 0.9)
  kg <- causal_kg_add_edge(kg, "w", "y", confidence = 0.4)
  dag_all <- causal_kg_to_dagitty(kg, min_confidence = 0.1)
  dag_hi  <- causal_kg_to_dagitty(kg, min_confidence = 0.7)
  expect_s3_class(dag_all, "dagitty")
  expect_s3_class(dag_hi,  "dagitty")
  expect_identical(nrow(dagitty::edges(dag_all)), 2L)
  expect_identical(nrow(dagitty::edges(dag_hi)),  1L)
})

test_that("print.edaphos_causal_kg produces output", {
  skip_if_no_igraph()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "x", "y", confidence = 0.9)
  expect_output(print(kg), "edaphos_causal_kg")
})

test_that("causal_augment_dag merges KG into base DAG, preserves acyclicity", {
  skip_if_no_igraph(); skip_if_no_dagitty()
  base <- causal_cerrado_dag()
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "mean_annual_precipitation", "soc",
                           confidence = 0.9)
  kg <- causal_kg_add_edge(kg, "slope", "erosion", confidence = 0.85)
  kg <- causal_kg_add_edge(kg, "erosion", "soc", confidence = 0.8)
  aug <- causal_augment_dag(base, kg, min_confidence = 0.7)
  diff <- causal_augment_diff(base, aug)
  expect_true("kg" %in% diff$origin)
  expect_true("base" %in% diff$origin)
  expect_true(dagitty::isAcyclic(aug))
})

test_that("causal_augment_dag rejects KG edges that would create a cycle", {
  skip_if_no_igraph(); skip_if_no_dagitty()
  base <- dagitty::dagitty("dag { a -> b -> c }")
  kg <- causal_kg_new()
  kg <- causal_kg_add_edge(kg, "c", "a", confidence = 0.9)  # cycle
  expect_warning(
    aug <- causal_augment_dag(base, kg, min_confidence = 0.5),
    "cycle"
  )
  expect_true(dagitty::isAcyclic(aug))
})

test_that(
    paste0("node normalisation transliterates accented letters instead of",
           " dropping them"), {
  x <- c("Matéria Orgânica", "saturação por bases",
         "soil-organic carbon")
  expect_identical(.normalise_node(x),
                   c("materia_organica", "saturacao_por_bases",
                     "soil_organic_carbon"))
})

test_that("causal_augment_dag keeps bidirected edges and latent declarations", {
  skip_if_not_installed("dagitty")
  skip_if_not_installed("igraph")
  base <- dagitty::dagitty(
      "dag { U [latent]  U -> x  U -> y  x -> y  x <-> z  z -> y }")
  kg <- causal_kg_add_edge(causal_kg_new(), "w", "y", confidence = 0.9)
  aug <- causal_augment_dag(base, kg)
  e <- dagitty::edges(aug)
  expect_true(any(e$e == "<->" & e$v == "x" & e$w == "z"))
  expect_identical(dagitty::latents(aug), "U")
  expect_identical(attr(aug, "n_added_edges"), 1L)
})

test_that("causal_augment_dag maps KG nodes onto the base DAG's spelling", {
  skip_if_not_installed("dagitty")
  skip_if_not_installed("igraph")
  base <- dagitty::dagitty("dag { Clay -> SOC  MAP -> SOC }")
  kg <- causal_kg_add_edge(causal_kg_new(), "map", "clay", confidence = 0.9)
  aug <- causal_augment_dag(base, kg, allow_new_nodes = FALSE)
  expect_setequal(names(aug), c("Clay", "SOC", "MAP"))
  e <- dagitty::edges(aug)
  expect_true(any(e$v == "MAP" & e$w == "Clay"))
})
