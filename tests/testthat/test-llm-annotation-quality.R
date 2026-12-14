# Quality tooling for the causal-claim gold standard: evidence spans,
# agreement, and the frozen test split.

test_that("evidence spans are exact, whitespace-tolerant and case-sensitive", {
  txt <- "Liming raised pH. Under no-till, SOC   increased by 12% (p<0.05)."
  s <- llm_evidence_span(c("SOC increased by 12% (p<0.05).", "soc increased",
                           "SOC rose", NA, "", "pH."), txt)
  expect_identical(substr(txt, s$start[1], s$end[1]),
               "SOC   increased by 12% (p<0.05).")
  expect_true(all(is.na(s$start[2:5])))
  expect_identical(c(s$start[6], s$end[6]), c(15L, 17L))
  expect_identical(nrow(llm_evidence_span(character(), "x")), 0L)
})

test_that("agreement counts shared claims, polarity and empty abstracts", {
  a <- list(list(abstract_id = "A1", claims = data.frame(
              cause = c("liming", "no_tillage"), effect = c("ph", "soc"),
              polarity = c("+", "+"))),
            list(abstract_id = "A2", claims = list()))
  b <- list(list(abstract_id = "A1", claims = data.frame(
              cause = c("liming", "erosion"), effect = c("ph", "soc"),
              polarity = c("-", "-"), status = c("added", "rejected"))),
            list(abstract_id = "A2", claims = list()))
  s <- llm_annotation_agreement(a, b, n_boot = 50)$summary
  expect_identical(c(s$n_a, s$n_b, s$n_both), c(2L, 1L, 1L))
  expect_identical(s$psa, 2 / 3)
  expect_identical(s$polarity_agreement, 0)
  expect_identical(s$any_claim_kappa, 1)
  expect_error(llm_annotation_agreement(a, b, ids = "A3", n_boot = 10),
               "Not annotated in both")
})

test_that(
    "agreement of the gold with Claude's drafts is the benchmark's draft F1", {
  gs <- system.file("extdata", "cerrado_gold_standard_v2.jsonl",
                    package = "edaphos")
  dr <- system.file("extdata", "cerrado_gold_v2_draft.jsonl",
                    package = "edaphos")
  bm <- readRDS(system.file("extdata", "llm_benchmark_v2.rds",
                            package = "edaphos"))
  s <- llm_annotation_agreement(gs, dr, keep_status_b = "draft",
                                n_boot = 20)$summary
  expect_equal(s$psa, bm$draft_vs_gold$f1, tolerance = 1e-12)
})

test_that("the frozen split is a partition with every recurring term in test", {
  sp <- utils::read.csv(system.file("extdata", "cerrado_gold_v2_split.csv",
                                    package = "edaphos"), stringsAsFactors = FALSE)
  gs <- .jsonl_read(system.file("extdata", "cerrado_gold_standard_v2.jsonl",
                                package = "edaphos"))
  ids <- vapply(gs, `[[`, "", "abstract_id")
  expect_setequal(sp$abstract_id, ids)
  expect_false(anyDuplicated(sp$abstract_id) > 0)
  expect_setequal(unique(sp$split), c("train", "test"))
  expect_identical(sum(sp$split == "test"), 72L)
  labs <- lapply(gs, function(r) if (NROW(r$claims)) unique(c(r$claims$cause,
                                                              r$claims$effect))
                 else "no_claim")
  test <- sp$split[match(ids, sp$abstract_id)] == "test"
  for (l in unique(unlist(labs))) {
    has <- vapply(labs, function(x) l %in% x, TRUE)
    if (sum(has) >= 2) expect_true(any(has & test), info = l)
  }
})

test_that("gold v2.1 keeps every v2 label and adds spans, split and flags", {
  v2  <- .jsonl_read(system.file("extdata", "cerrado_gold_standard_v2.jsonl",
                                 package = "edaphos"))
  v21 <- .jsonl_read(system.file("extdata", "cerrado_gold_standard_v2.1.jsonl",
                                 package = "edaphos"))
  expect_identical(vapply(v21, `[[`, "", "abstract_id"),
                   vapply(v2, `[[`, "", "abstract_id"))
  for (i in seq_along(v2)) {
    a <- v2[[i]]$claims; b <- v21[[i]]$claims
    expect_identical(NROW(a), NROW(b))
    if (NROW(a)) {
      expect_identical(b[, c("cause", "effect", "polarity", "rationale")],
                       a[, c("cause", "effect", "polarity", "rationale")])
      expect_true(all(b$evidence_source %in% c("verbatim", "best_sentence",
                                               "paraphrase")))
      ok <- !is.na(b$evidence_start)
      expect_identical(ok, b$evidence_source != "paraphrase")
      expect_true(all(b$evidence_end[ok] <= nchar(v21[[i]]$abstract_text)))
    }
    expect_true(v21[[i]]$split %in% c("train", "test"))
  }
})

test_that(
    "the shipped sensitivity analysis reproduces the benchmark and is robust", {
  s <- readRDS(system.file("extdata", "llm_gold_v21_sensitivity.rds",
                           package = "edaphos"))
  vb <- readRDS(system.file("extdata", "llm_vote_benchmark.rds",
                            package = "edaphos"))$table
  s0 <- s$s1_flags[s$s1_flags$scenario == "S0_published", ]
  expect_identical(s0$weighted, vb$f1[vb$rule == "weighted_precision"])
  expect_identical(s0$majority, vb$f1[vb$rule == "majority"])
  expect_setequal(s$s2_noise$rate, c(0.05, 0.10, 0.20))
  expect_true(all(s$s2_noise$reps == 1000))
  expect_identical(unname(s$robust), c(TRUE, TRUE))
})
