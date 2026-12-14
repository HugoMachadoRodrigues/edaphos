# Pillar 6 -- Variational Quantum Eigensolver (VQE) bridge.
#
# Reticulate + Qiskit implementation of the Peruzzo et al. 2014 VQE
# algorithm for the ground-state energy of a user-supplied Hamiltonian.
# Four Hamiltonian builders ship alongside the public
# quantum_hamiltonian() constructor: the canonical textbook H2
# benchmark, the 1-D transverse-field Ising chain, the toy 4-qubit
# organo-mineral cluster, and -- since v0.9.0 -- the qiskit-nature-
# backed molecular Hamiltonian derived from an ab initio PySCF run
# (see R/quantum_nature.R) so that realistic humic-proxy and
# iron-coordination fragments can be dispatched from R.
#
# All Python interop goes through `reticulate` (Suggests). A one-shot
# module loader caches the imported Qiskit modules in a local
# environment so subsequent calls do not pay the import cost. Every
# public function fails gracefully with a clear install-hint when
# `reticulate` or Qiskit is missing.
#
# The VQE back end dispatches over three choices:
#   * "aer_statevector" -- exact noiseless statevector simulation
#                          (default). Deterministic, analytical.
#   * "aer_shots"       -- shot-based simulation with the Aer
#                          EstimatorV2 primitive (finite-sample noise,
#                          optional depolarising / readout noise
#                          model). Ansatz is transpiled to a standard
#                          basis gate set.
#   * "ibmq"            -- real hardware via the IBM Quantum Runtime
#                          EstimatorV2 primitive (see
#                          R/quantum_ibmq.R). Requires qiskit-ibm-
#                          runtime and an IBMQ_TOKEN environment
#                          variable; supports M3 and ZNE mitigation
#                          through the `mitigation` argument.

.qk_env <- new.env(parent = emptyenv())

.qk_require <- function() {
  if (!requireNamespace("reticulate", quietly = TRUE)) {
    stop("Install the `reticulate` package to use quantum_vqe_*().",
         call. = FALSE)
  }
  if (!reticulate::py_module_available("qiskit")) {
    stop("Install the Qiskit stack once via\n",
         "   reticulate::py_install(c('qiskit','qiskit-aer',",
         "'qiskit-algorithms','scipy'), pip = TRUE)\n",
         "then restart R.", call. = FALSE)
  }
  if (is.null(.qk_env$qi)) {
    .qk_env$qi <- reticulate::import("qiskit.quantum_info",
                                      delay_load = FALSE)
    .qk_env$ql <- reticulate::import("qiskit.circuit.library",
                                      delay_load = FALSE)
    .qk_env$qp <- reticulate::import("qiskit.primitives",
                                      delay_load = FALSE)
    .qk_env$qk <- reticulate::import("qiskit",
                                      delay_load = FALSE)
    .qk_env$qa <- reticulate::import("qiskit_algorithms",
                                      delay_load = FALSE)
    .qk_env$qo <- reticulate::import("qiskit_algorithms.optimizers",
                                      delay_load = FALSE)
  }
  invisible(TRUE)
}

# Optional: Aer primitives. Imported lazily on demand because shot-
# based VQE only needs them when `backend = "aer_shots"`.
.qk_require_aer <- function() {
  .qk_require()
  if (!reticulate::py_module_available("qiskit_aer")) {
    stop("`qiskit_aer` Python module not found. Install once via\n",
         "   reticulate::py_install('qiskit-aer', pip = TRUE)\n",
         "then restart R.", call. = FALSE)
  }
  if (is.null(.qk_env$ae)) {
    .qk_env$ae <- reticulate::import("qiskit_aer.primitives",
                                      delay_load = FALSE)
  }
  invisible(TRUE)
}

.qk_is_valid_pauli <- function(s, n) {
  is.character(s) && length(s) == 1L &&
    nchar(s) == n &&
    grepl("^[IXYZ]+$", s, perl = TRUE)
}

# ---- Hamiltonian builders ---------------------------------------------------

#' Build a quantum Hamiltonian from Pauli-string coefficients
#'
#' Constructs an `edaphos_quantum_hamiltonian` wrapping a
#' `qiskit.quantum_info.SparsePauliOp`. Pauli strings use the standard
#' `\{I, X, Y, Z\}` alphabet; the highest-index qubit is on the left
#' (Qiskit convention).
#'
#' @param pauli_terms Named numeric vector or list mapping Pauli
#'   strings to their coefficients, e.g.
#'   `c("II" = -1.05, "ZZ" = -0.01, "XX" = 0.18)`.
#' @param n_qubits Integer override — defaults to the length of the
#'   first Pauli string.
#'
#' @return An object of class `edaphos_quantum_hamiltonian` carrying
#'   the Python `SparsePauliOp` handle (`$op`), the tidy
#'   `$pauli_terms`, and `$n_qubits`.
#' @examplesIf interactive() && requireNamespace("reticulate", quietly = TRUE) && reticulate::py_module_available("qiskit_algorithms")
#' # Everything in Pillar 6 talks to a live Qiskit stack through
#' # reticulate; install it once with
#' #   reticulate::py_install(c("qiskit", "qiskit-aer",
#' #                            "qiskit-algorithms"), pip = TRUE)
#'
#' # Two non-interacting spins with different Zeeman energies.
#' h <- quantum_hamiltonian(c("ZI" = 1, "IZ" = 2))
#' h
#'
#' # Qubit order is the trap.  The LEFTMOST character is the HIGHEST
#' # qubit index, so the coefficient 2 sits on qubit 0, not qubit 1.
#' # The diagonal, in Qiskit's |q1 q0> basis order (00, 01, 10, 11),
#' # comes back as 3, -1, 1, -3: flipping qubit 0 costs 4 = 2 * 2,
#' # flipping qubit 1 only 2 = 2 * 1.
#' Re(diag(h$op$to_matrix()))
#'
#' # `n_qubits` is inferred from the FIRST string alone, so a ragged
#' # set of terms surfaces as an invalid-Pauli error naming the
#' # second string, never as a length mismatch.
#' try(quantum_hamiltonian(c("ZZI" = 1, "ZZ" = 1)))
#'
#' # The alphabet is {I, X, Y, Z} and it is case sensitive.
#' try(quantum_hamiltonian(c("zz" = 1)))
#'
#' # An all-identity term is a pure energy offset: it shifts every
#' # eigenvalue and no variational circuit can lower it.
#' quantum_vqe_exact(quantum_hamiltonian(c("IIII" = -2.5)))   # -2.5
#'
#' # Repeated Pauli strings are NOT rejected -- SparsePauliOp adds
#' # them up, so this is the single term ZI with coefficient 3 and a
#' # ground state at -3.  De-duplicate upstream if that is not what
#' # you meant; nothing downstream will warn you.
#' quantum_vqe_exact(quantum_hamiltonian(c("ZI" = 1, "ZI" = 2)))  # -3
#' @export
quantum_hamiltonian <- function(pauli_terms, n_qubits = NULL) {
  .qk_require()
  stopifnot(length(pauli_terms) >= 1L,
            !is.null(names(pauli_terms)))
  strings <- names(pauli_terms)
  coeffs  <- unname(as.numeric(pauli_terms))
  if (is.null(n_qubits)) n_qubits <- nchar(strings[1L])
  n_qubits <- as.integer(n_qubits)
  ok <- vapply(strings, .qk_is_valid_pauli, logical(1L), n = n_qubits)
  if (!all(ok)) {
    bad <- strings[!ok]
    stop("Invalid Pauli string(s): ", toString(bad),
         " (expected ", n_qubits,
         " characters from {I,X,Y,Z}).", call. = FALSE)
  }
  terms <- lapply(seq_along(strings), function(i) {
    reticulate::tuple(list(strings[i], coeffs[i]))
  })
  sp <- .qk_env$qi$SparsePauliOp$from_list(terms)
  structure(
    list(
      op          = sp,
      pauli_terms = stats::setNames(coeffs, strings),
      n_qubits    = n_qubits
    ),
    class = "edaphos_quantum_hamiltonian"
  )
}

#' Molecular H2 in the Bravyi-Kitaev-tapered 2-qubit basis
#'
#' Textbook Hamiltonian of the hydrogen molecule in the STO-3G basis
#' after parity mapping plus Z2 symmetry reduction — the 2-qubit
#' problem whose ground-state energy is the hallmark VQE benchmark.
#' Coefficients are reported at the equilibrium bond length 0.735 A.
#'
#' @return An `edaphos_quantum_hamiltonian` with 2 qubits.
#' @references Peruzzo, A. et al. (2014). A variational eigenvalue
#'   solver on a photonic quantum processor. *Nature Communications*
#'   **5**, 4213. doi:10.1038/ncomms5213.
#' @examplesIf interactive() && requireNamespace("reticulate", quietly = TRUE) && reticulate::py_module_available("qiskit_algorithms")
#' h2 <- quantum_hamiltonian_h2()
#' h2                                  # 2 qubits, 5 Pauli terms
#'
#' # The reference every VQE run in this package is scored against:
#' # the exact STO-3G ground state at 0.735 A.
#' round(quantum_vqe_exact(h2), 6)                      # -1.857275
#'
#' # -1.052373 of that is the "II" term, a constant no ansatz can
#' # touch.  Only -0.804902 Ha is what the circuit actually has to
#' # find, so a relative error quoted against -1.857 flatters the
#' # fit by a factor of 2.31.
#' h2_var <- quantum_hamiltonian(
#'   h2$pauli_terms[names(h2$pauli_terms) != "II"])
#' round(quantum_vqe_exact(h2_var), 6)                  # -0.804902
#' round(quantum_vqe_exact(h2) / quantum_vqe_exact(h2_var), 2)  # 2.31
#'
#' # Four levels only, so the whole spectrum is inspectable.  The
#' # 0.6127 Ha gap to the first excited state is what makes H2 a
#' # forgiving benchmark: shot noise of order 0.02 Ha cannot confuse
#' # the two.  Read it next to the 0.1258 Ha gap of
#' # quantum_hamiltonian_organo_mineral(), where it can.
#' lv <- sort(Re(eigen(h2$op$to_matrix(), only.values = TRUE)$values))
#' round(lv, 6)     # -1.857275 -1.244584 -0.882722 -0.224911
#' round(lv[2] - lv[1], 4)                              # 0.6127
#' @export
quantum_hamiltonian_h2 <- function() {
  quantum_hamiltonian(c(
    "II" = -1.0523732,
    "IZ" =  0.39793742,
    "ZI" = -0.39793742,
    "ZZ" = -0.01128010,
    "XX" =  0.18093119
  ), n_qubits = 2L)
}

#' Transverse-field Ising Hamiltonian on an n-qubit chain
#'
#' \eqn{H = -J \sum_{i=1}^{n-1} Z_i Z_{i+1} - h \sum_{i=1}^{n} X_i}.
#' Classic condensed-matter benchmark with a well-known ground state.
#'
#' @param n_qubits Integer number of sites / qubits (>= 2).
#' @param J Nearest-neighbour coupling.
#' @param h Transverse field strength.
#' @return An `edaphos_quantum_hamiltonian`.
#' @examplesIf interactive() && requireNamespace("reticulate", quietly = TRUE) && reticulate::py_module_available("qiskit_algorithms")
#' # The chain is OPEN: n - 1 couplings plus n field terms = 2n - 1.
#' h <- quantum_hamiltonian_ising_1d(4)
#' h$pauli_terms     # IIZZ IZZI ZZII IIIX IIXI IXII XIII
#' length(h$pauli_terms)                                     # 7
#'
#' # Two limits have closed forms and make good unit checks.  With
#' # h = 0 the chain is classical, E0 = -J (n - 1) = -3; with J = 0
#' # the spins are free, E0 = -h n = -4.
#' quantum_vqe_exact(quantum_hamiltonian_ising_1d(4, J = 1, h = 0))  # -3
#' quantum_vqe_exact(quantum_hamiltonian_ising_1d(4, J = 0, h = 1))  # -4
#'
#' # At the critical point J = h = 1 neither limit applies.
#' round(quantum_vqe_exact(quantum_hamiltonian_ising_1d(4)), 6)
#'
#' # Finite size, not the solver, is what limits this benchmark.
#' # Energy per site creeps towards the known infinite-chain value
#' # -4/pi = -1.273240 but is still 0.035091 Ha per site above it at
#' # n = 10, because both end spins of an open chain are missing a
#' # neighbour.  Do not compare a 4-qubit run to a textbook number.
#' eps <- vapply(c(2, 4, 6, 8, 10), function(n)
#'   quantum_vqe_exact(quantum_hamiltonian_ising_1d(n)) / n, numeric(1))
#' round(eps, 6)     # -1.118034 -1.189693 -1.216038 -1.229744 -1.238149
#' round(eps[5] - (-4 / pi), 6)                          # 0.035091
#'
#' # The sign of J is invisible in the spectrum of an open chain --
#' # flipping every second spin gauges it away -- so the "antiferro-
#' # magnetic" chain returns the identical ground-state energy.
#' round(quantum_vqe_exact(quantum_hamiltonian_ising_1d(4, J = -1)), 6)
#'
#' # `n_qubits` is truncated, not validated: 3.7 silently builds a
#' # 3-site chain (5 terms).  Only n < 2 is rejected.
#' length(quantum_hamiltonian_ising_1d(3.7)$pauli_terms)     # 5
#' try(quantum_hamiltonian_ising_1d(1))
#' @export
quantum_hamiltonian_ising_1d <- function(n_qubits, J = 1, h = 1) {
  stopifnot(n_qubits >= 2L)
  n <- as.integer(n_qubits)
  terms <- list()
  # ZZ nearest-neighbour couplings
  for (i in seq_len(n - 1L)) {
    s <- strrep("I", n)
    substr(s, n - i + 1L, n - i + 1L) <- "Z"
    substr(s, n - i,     n - i)       <- "Z"
    terms[[s]] <- -J
  }
  # Transverse field
  for (i in seq_len(n)) {
    s <- strrep("I", n)
    substr(s, n - i + 1L, n - i + 1L) <- "X"
    terms[[s]] <- -h
  }
  quantum_hamiltonian(unlist(terms), n_qubits = n)
}

#' Toy organo-mineral Hamiltonian (4-qubit Fe + ligand coupling)
#'
#' A deliberately minimalist representation of a clay-humus or iron-
#' oxide coordination complex, sized for classical simulation on a
#' laptop and for a meaningful walk-through of
#' [quantum_vqe_fit()] in the Pillar 6 vignette. Four qubits are
#' partitioned as two metal-centre states (left pair) and two
#' ligand states (right pair), with on-site, same-sector exchange
#' and cross-sector hopping / tunnelling terms:
#'
#' \deqn{
#'   H = -\,\varepsilon_\mathrm{Fe}\,(Z_3 + Z_2) \;
#'       -\,\varepsilon_\mathrm{L}\,(Z_1 + Z_0) \;
#'       +\,J_\mathrm{Fe}\,Z_3 Z_2 \;
#'       +\,J_\mathrm{L}\,Z_1 Z_0 \;
#'       +\,t\,(X_3 X_0 + X_2 X_1).
#' }
#'
#' The default parameters \eqn{(\varepsilon_\mathrm{Fe},
#' \varepsilon_\mathrm{L}, J_\mathrm{Fe}, J_\mathrm{L}, t) =
#' (0.5, 0.3, 0.4, 0.2, 0.25)} give a non-trivial entangled ground
#' state.
#'
#' @param eps_fe,eps_l Numeric on-site energies for the Fe-like and
#'   ligand-like sub-sectors.
#' @param j_fe,j_l Numeric same-sector Z-Z exchange couplings.
#' @param t Numeric cross-sector X-X hopping amplitude.
#' @return An `edaphos_quantum_hamiltonian` with 4 qubits.
#' @examplesIf interactive() && requireNamespace("reticulate", quietly = TRUE) && reticulate::py_module_available("qiskit_algorithms")
#' om <- quantum_hamiltonian_organo_mineral()
#' om                                  # 4 qubits, 8 Pauli terms
#'
#' # Switch the hopping off and the Hamiltonian is diagonal, i.e. a
#' # classical Ising energy over z in {-1, +1}^4 that you can
#' # minimise by hand.  Both routes give -1, all four spins up.
#' g <- expand.grid(z3 = c(1, -1), z2 = c(1, -1),
#'                  z1 = c(1, -1), z0 = c(1, -1))
#' min(-0.5 * (g$z3 + g$z2) - 0.3 * (g$z1 + g$z0) +
#'      0.4 * g$z3 * g$z2 + 0.2 * g$z1 * g$z0)                  # -1
#' quantum_vqe_exact(quantum_hamiltonian_organo_mineral(t = 0))  # -1
#'
#' # `t` is what makes the cluster quantum: Fe-ligand tunnelling
#' # buys 0.215809 Ha of extra binding at the default t = 0.25 and
#' # the ground state stops being a product state.  With t = 0 there
#' # is nothing here a VQE could tell you that expand.grid() cannot.
#' round(quantum_vqe_exact(om), 6)                     # -1.215809
#' round(quantum_vqe_exact(om) - (-1), 6)              # -0.215809
#'
#' # Why this is a harder target than quantum_hamiltonian_h2(): the
#' # first excited state sits only 0.125771 Ha above the ground
#' # state and is doubly degenerate, so a fit must beat that before
#' # "ground state" means anything.  H2's gap is 0.6127.
#' lv <- sort(Re(eigen(om$op$to_matrix(), only.values = TRUE)$values))
#' round(lv[1:4], 6)   # -1.215809 -1.090038 -1.090038 -0.795228
#' round(lv[2] - lv[1], 6)                             # 0.125771
#'
#' # Judged that way the default fit fails.  Twenty COBYLA restarts
#' # of the EXACT statevector VQE -- no shot noise at all, about 1 s
#' # a run -- spanned 0.031 to 0.123 Ha off: a quarter to nearly all
#' # of the spectral gap, with not one run converging.  Read `gap`
#' # against `lv[2] - lv[1]`, never against the energy, and never
#' # report a single run.
#' gaps <- replicate(5, quantum_vqe_fit(om, max_iter = 400L)$gap)
#' round(range(gaps), 4)
#' round(range(gaps) / (lv[2] - lv[1]), 2)
#'
#' # Reaching the ground state takes a deeper ansatz and far more
#' # iterations: reps = 3 with max_iter = 2000 (about 6 s a run)
#' # brought five restarts down to a 0.0000-0.0450 Ha spread.
#' round(quantum_vqe_fit(om, ansatz_reps = 3L, max_iter = 2000L)$gap, 4)
#' @export
quantum_hamiltonian_organo_mineral <- function(eps_fe = 0.5, eps_l = 0.3,
                                                j_fe   = 0.4, j_l   = 0.2,
                                                t      = 0.25) {
  quantum_hamiltonian(c(
    "ZIII" = -eps_fe,  # Fe site 3
    "IZII" = -eps_fe,  # Fe site 2
    "IIZI" = -eps_l,   # ligand site 1
    "IIIZ" = -eps_l,   # ligand site 0
    "ZZII" =  j_fe,    # Fe-Fe exchange
    "IIZZ" =  j_l,     # ligand-ligand exchange
    "XIIX" =  t,       # Fe(3) - L(0) hopping
    "IXXI" =  t        # Fe(2) - L(1) hopping
  ), n_qubits = 4L)
}

#' @export
print.edaphos_quantum_hamiltonian <- function(x, ...) {
  cat("<edaphos_quantum_hamiltonian>\n")
  cat(sprintf("  n_qubits = %d   n_terms = %d\n",
              x$n_qubits, length(x$pauli_terms)))
  cat("  Pauli terms (top 8 by |coef|):\n")
  ord <- order(abs(x$pauli_terms), decreasing = TRUE)
  show <- utils::head(ord, 8L)
  for (i in show) {
    cat(sprintf("    %-16s  % .6f\n",
                names(x$pauli_terms)[i], x$pauli_terms[i]))
  }
  if (length(x$pauli_terms) > 8L) {
    cat(sprintf("    ... %d more term(s)\n",
                length(x$pauli_terms) - 8L))
  }
  invisible(x)
}

# ---- Exact reference --------------------------------------------------------

#' Exact ground-state energy via classical diagonalisation
#'
#' Runs Qiskit's `NumPyMinimumEigensolver` (dense diagonalisation of
#' the Hamiltonian matrix) and returns the exact ground-state
#' eigenvalue. Works for any Hamiltonian up to ~12 qubits before
#' memory becomes the limit.
#'
#' @param hamiltonian An `edaphos_quantum_hamiltonian`.
#' @return A numeric scalar — the ground-state energy.
#' @examplesIf interactive() && requireNamespace("reticulate", quietly = TRUE) && reticulate::py_module_available("qiskit_algorithms")
#' h2 <- quantum_hamiltonian_h2()
#'
#' # This is the yardstick.  `$exact` inside an edaphos_quantum_vqe
#' # object is literally this call and `$gap` is |energy - exact|; a
#' # VQE energy means nothing except read next to it.
#' round(quantum_vqe_exact(h2), 6)                      # -1.857275
#'
#' # Dense diagonalisation, so cost is 2^n.  n = 14 (a 16384-square
#' # operator) still returns in about 0.2 s; memory, not time, is
#' # the wall shortly above that.
#' system.time(quantum_vqe_exact(quantum_hamiltonian_ising_1d(14)))
#'
#' # "Exact" is not bit-reproducible: repeated calls scatter by a
#' # few times 1e-15 (H2) up to 6e-14 (a 10-qubit chain).  That is
#' # six orders below the best VQE gap below, so it never matters
#' # numerically -- but do not reach for identical() on it.
#' v <- replicate(8, quantum_vqe_exact(h2))
#' diff(range(v))                       # order 1e-15, not 0
#' isTRUE(all(v == v[1]))               # FALSE
#'
#' # 1) Exact statevector back end.  No sampling noise whatever, so
#' #    the gap is pure optimiser error -- and wildly variable across
#' #    restarts: 1e-9 to 1.5e-3 in one sweep of eight, median 3e-8,
#' #    because the ansatz start point is random (see the caveat at
#' #    the end).  Quote the median of restarts, not one run.
#' fit <- quantum_vqe_fit(h2, backend = "aer_statevector")
#' c(energy = fit$energy, exact = fit$exact, gap = fit$gap)
#'
#' # 2) Shot-based Aer with SPSA -- the honest simulation.  4096
#' #    shots put a 1/sqrt(4096) = 0.0156 Ha standard error on every
#' #    energy the optimiser sees, and the gap then runs 0.002-0.034
#' #    Ha: about five orders worse than the median of (1), none of
#' #    it physics.  SPSA, not COBYLA, because the cost function is
#' #    now stochastic.
#' fs <- quantum_vqe_fit(h2, backend = "aer_shots", shots = 4096L,
#'                       optimizer = "SPSA", max_iter = 60L)
#' c(gap = fs$gap, shot_se = 1 / sqrt(4096))
#'
#' # The trap: min(fs$history) is the luckiest of ~171 noisy draws,
#' # not a variational bound.  It came out BELOW the exact energy in
#' # 3 of 6 runs, which is physically impossible and diagnoses noise
#' # rather than success; even fs$energy did so twice in eleven.
#' # Report `energy`, judge it by `gap`, and treat any gap smaller
#' # than shot_se as luck rather than convergence.
#' c(min_history = min(fs$history), exact = fs$exact,
#'   n_evals = length(fs$history))
#'
#' # 3) Real hardware.  quantum_ibmq_available() is an offline probe
#' #    (reticulate + qiskit_ibm_runtime + IBMQ_TOKEN) that touches
#' #    no network.  `mitigation` is live only here: "m3" maps to IBM
#' #    resilience_level 1, "zne" to 2; both Aer back ends ignore it
#' #    and "aer_shots" says so out loud.  `ibmq_backend = NULL`
#' #    picks the least-busy operational device.  Run (1) first and
#' #    treat its gap as the floor device error sits on top of.
#' if (quantum_ibmq_available()) {
#'   fq <- quantum_vqe_fit(h2, backend = "ibmq",
#'                         ibmq_backend = "ibm_brisbane",
#'                         shots = 4096L, mitigation = "m3",
#'                         optimizer = "SPSA", max_iter = 50L)
#'   c(hardware = fq$gap, exact_sim = fit$gap)
#' }
#'
#' # Reproducibility: `seed` seeds the generator qiskit-algorithms draws
#' # the initial point and SPSA's perturbations from and, on "aer_shots",
#' # the simulator's shot noise, so `$energy` repeats to the last bit.
#' # (`$gap` wobbles at 1e-15 because `exact` does.) On "ibmq" hardware
#' # noise is not seedable. An explicit `initial_point` also fixes the start.
#' a <- quantum_vqe_fit(h2, seed = 1L)$energy
#' b <- quantum_vqe_fit(h2, seed = 1L)$energy
#' identical(a, b)             # TRUE
#' @export
quantum_vqe_exact <- function(hamiltonian) {
  .qk_require()
  stopifnot(inherits(hamiltonian, "edaphos_quantum_hamiltonian"))
  exact  <- .qk_env$qa$NumPyMinimumEigensolver()
  result <- exact$compute_minimum_eigenvalue(operator = hamiltonian$op)
  Re(as.complex(result$eigenvalue))
}

# ---- VQE fit ----------------------------------------------------------------

.qk_optimizer <- function(name, max_iter) {
  name <- toupper(name)
  if (!(length(name) == 1L &&
        name %in% c("COBYLA", "SPSA", "SLSQP", "L-BFGS-B")))
    stop("Unknown optimizer: ", name, call. = FALSE)
  switch(
    name,
    COBYLA = .qk_env$qo$COBYLA(maxiter = as.integer(max_iter)),
    SPSA   = .qk_env$qo$SPSA(maxiter  = as.integer(max_iter)),
    SLSQP  = .qk_env$qo$SLSQP(maxiter = as.integer(max_iter)),
    `L-BFGS-B` = .qk_env$qo$L_BFGS_B(maxiter = as.integer(max_iter))
  )
}

# Build the Qiskit EstimatorV2-compatible primitive that VQE will
# call to evaluate <ansatz(theta) | H | ansatz(theta)> at each
# optimiser step.
#
# `shots`      Integer -- number of circuit shots to request when the
#              backend is shot-based. Converted to Qiskit's
#              `default_precision = 1 / sqrt(shots)` convention. Ignored
#              for the analytic statevector backend.
# `mitigation` One of "none", "m3" (readout mitigation), "zne" (zero-
#              noise extrapolation). Maps to `resilience_level`
#              {0, 1, 2} of the IBM runtime EstimatorV2. Silently a
#              no-op on "aer_statevector"; emits a note on
#              "aer_shots" because qiskit-aer's primitive does not
#              apply hardware-oriented mitigation.
# `ibmq_backend` Character -- name of the target IBM Quantum backend.
#              Consulted only when `backend = "ibmq"`.
.qk_estimator <- function(backend, shots = NULL,
                            mitigation = "none",
                            ibmq_backend = NULL,
                            seed = NULL) {
  backend <- tolower(backend)
  if (backend == "aer_statevector") {
    return(.qk_env$qp$StatevectorEstimator())
  }
  if (backend == "aer_shots") {
    .qk_require_aer()
    shots <- if (is.null(shots)) 4096L else as.integer(shots)
    precision <- 1 / sqrt(as.numeric(shots))
    opts <- reticulate::dict(default_precision = precision)
    # The estimator draws its shot noise from a generator seeded by
    # run_options$seed_simulator; without it every run differs whatever
    # `seed` the caller passed.
    if (!is.null(seed))
      opts["run_options"] <- reticulate::dict(seed_simulator = as.integer(seed))
    if (!identical(mitigation, "none")) {
      message("note: `mitigation` is a no-op on backend 'aer_shots' ",
              "(qiskit-aer's primitive has no hardware mitigation). ",
              "Use backend = 'ibmq' to activate M3 / ZNE.")
    }
    return(.qk_env$ae$EstimatorV2(options = opts))
  }
  if (backend == "ibmq") {
    # Delegated to quantum_ibmq.R so that every IBM Quantum Runtime
    # call lives in one place.
    return(.ibmq_estimator(shots = shots,
                            mitigation = mitigation,
                            backend_name = ibmq_backend))
  }
  stop("Unknown backend '", backend,
       "'. Expected one of 'aer_statevector', 'aer_shots', 'ibmq'.",
       call. = FALSE)
}

# Standard basis gate set for transpiling the ansatz. IBM's heavy-hex
# processors speak (cx, x, rz, sx, id, u); Aer accepts the same.
.qk_default_basis_gates <- c("id", "rz", "sx", "x", "cx", "u")

# Transpile a QuantumCircuit to `basis_gates` preserving parameter
# bindings so VQE can still iterate over theta. `backend` is only
# needed when the caller wants backend-aware optimisation; for the
# analytic statevector path we skip transpilation entirely.
.qk_transpile_ansatz <- function(ansatz, basis_gates = .qk_default_basis_gates,
                                   optimization_level = 1L,
                                   backend = NULL) {
  args <- list(ansatz, basis_gates = basis_gates,
               optimization_level = as.integer(optimization_level))
  if (!is.null(backend)) args$backend <- backend
  do.call(.qk_env$qk$transpile, args)
}

#' Variational Quantum Eigensolver (Pillar 6 main entry point)
#'
#' Runs the Peruzzo et al. 2014 VQE on the supplied Hamiltonian with
#' a hardware-efficient `EfficientSU2` ansatz (Kandala et al. 2017) and
#' a classical optimiser (default COBYLA). The optimisation trajectory
#' is captured by a callback so the energy curve can be plotted or
#' audited after the fact.
#'
#' Three execution back ends are supported as of **v0.9.0**:
#'
#' \describe{
#'   \item{`"aer_statevector"` (default)}{Exact noiseless statevector
#'     simulation via `qiskit.primitives.StatevectorEstimator`. The
#'     ansatz is not transpiled. Deterministic; limited by memory to
#'     roughly 24 qubits.}
#'   \item{`"aer_shots"`}{Shot-based simulation via
#'     `qiskit_aer.primitives.EstimatorV2`. Each energy evaluation is
#'     estimated from `shots` circuit executions and therefore carries
#'     a finite-sample noise of order `1/sqrt(shots)`. The ansatz is
#'     transpiled to the standard `\{id, rz, sx, x, cx, u\}` basis
#'     gate set so that the Aer primitive can dispatch it.}
#'   \item{`"ibmq"`}{Real hardware via `qiskit_ibm_runtime.EstimatorV2`
#'     inside a Runtime `Session`. Requires the `qiskit-ibm-runtime`
#'     Python package and an `IBMQ_TOKEN` environment variable. Supports
#'     two mitigation strategies (Kim et al. 2023, see References):
#'     \itemize{
#'       \item `mitigation = "m3"` — Matrix-free Measurement
#'         Mitigation (TREX + M3 readout correction), mapped to
#'         IBM runtime `resilience_level = 1`;
#'       \item `mitigation = "zne"` — Zero-Noise Extrapolation over
#'         gate-folding noise scales, mapped to IBM runtime
#'         `resilience_level = 2`.
#'     }
#'   }
#' }
#'
#' @param hamiltonian An `edaphos_quantum_hamiltonian`.
#' @param ansatz_reps Integer — number of `EfficientSU2` repetition
#'   blocks. More blocks increase expressivity at the cost of more
#'   variational parameters.
#' @param optimizer Character — one of `"COBYLA"` (default), `"SPSA"`,
#'   `"SLSQP"`, `"L-BFGS-B"`. Shot-based and hardware runs strongly
#'   prefer `"SPSA"` because it is robust to stochastic cost-function
#'   evaluations (Spall 1998).
#' @param max_iter Integer — maximum classical-optimiser iterations.
#' @param backend Character — one of `"aer_statevector"` (default,
#'   exact), `"aer_shots"` (shot-based simulation), `"ibmq"` (real
#'   IBM Quantum hardware). See Details.
#' @param shots Integer — number of circuit shots per energy
#'   evaluation. Ignored when `backend = "aer_statevector"`. Defaults
#'   to `4096` for `"aer_shots"` and `"ibmq"` when left `NULL`.
#' @param mitigation Character — one of `"none"` (default), `"m3"`,
#'   `"zne"`. Controls hardware error mitigation; see Details.
#' @param ibmq_backend Character — name of the target IBM Quantum
#'   backend (e.g. `"ibm_brisbane"`, `"ibm_sherbrooke"`) when
#'   `backend = "ibmq"`. If `NULL`, the least-busy operational
#'   backend available to the account is selected automatically.
#' @param seed Optional integer. Seeds NumPy, the qiskit-algorithms
#'   generator (random initial point, SPSA perturbations) and, on
#'   `"aer_shots"`, the simulator's shot noise, so a run repeats exactly.
#'   On `"aer_shots"` Aer re-seeds that noise at every energy evaluation,
#'   so a seeded run adds the same noise draw each time -- a fixed offset
#'   of size about `1 / sqrt(shots)` -- rather than fresh noise; leave
#'   `seed = NULL` to study the optimiser under varying shot noise. Real
#'   hardware (`"ibmq"`) cannot be seeded.
#' @param initial_point Optional numeric vector — custom starting
#'   ansatz parameters. Defaults to Qiskit's random initial point.
#'
#' @return An `edaphos_quantum_vqe` object with:
#' \describe{
#'   \item{energy}{Ground-state energy estimate.}
#'   \item{exact}{Numerically exact ground-state energy, for
#'     reference.}
#'   \item{gap}{Absolute difference `|energy - exact|`.}
#'   \item{parameters}{Numeric vector of optimal ansatz parameters.}
#'   \item{history}{Numeric vector of energy values, one per
#'     optimiser iteration (via callback).}
#'   \item{n_iter}{Integer iteration count.}
#'   \item{shots, mitigation}{Echo of the execution configuration.}
#'   \item{hamiltonian,ansatz,optimizer,backend}{Configuration echo.}
#' }
#' @references
#' Peruzzo, A. et al. (2014). A variational eigenvalue solver on a
#' photonic quantum processor. *Nature Communications* **5**, 4213.
#'
#' Kandala, A. et al. (2017). Hardware-efficient variational quantum
#' eigensolver for small molecules and quantum magnets. *Nature*
#' **549**, 242–246.
#'
#' Kim, Y. et al. (2023). Evidence for the utility of quantum
#' computing before fault tolerance. *Nature* **618**, 500–505.
#'
#' Spall, J. C. (1998). Implementation of the simultaneous
#' perturbation algorithm for stochastic optimisation. *IEEE
#' Transactions on Aerospace and Electronic Systems* **34**, 817–823.
#'
#' @examplesIf interactive() && requireNamespace("reticulate", quietly = TRUE) && reticulate::py_module_available("qiskit_algorithms")
#' ham <- quantum_hamiltonian_h2()
#'
#' # 1) Exact noiseless reference (fast).
#' fit <- quantum_vqe_fit(ham, backend = "aer_statevector", seed = 1L)
#'
#' # 2) Shot-based simulation with SPSA (honest to finite sampling).
#' fit_s <- quantum_vqe_fit(ham, backend = "aer_shots",
#'                           shots = 4096L, optimizer = "SPSA",
#'                           max_iter = 100L, seed = 1L)
#'
#' # 3) Real IBM Quantum hardware with M3 readout mitigation.
#' if (quantum_ibmq_available()) {
#'   fit_q <- quantum_vqe_fit(ham, backend = "ibmq",
#'                             shots = 4096L,
#'                             mitigation = "m3",
#'                             ibmq_backend = "ibm_brisbane",
#'                             optimizer = "SPSA",
#'                             max_iter = 50L)
#' }
#' @export
quantum_vqe_fit <- function(hamiltonian,
                             ansatz_reps = 2L,
                             optimizer   = c("COBYLA", "SPSA",
                                             "SLSQP", "L-BFGS-B"),
                             max_iter    = 200L,
                             backend     = c("aer_statevector",
                                             "aer_shots",
                                             "ibmq"),
                             shots       = NULL,
                             mitigation  = c("none", "m3", "zne"),
                             ibmq_backend = NULL,
                             seed        = NULL,
                             initial_point = NULL) {
  .qk_require()
  stopifnot(inherits(hamiltonian, "edaphos_quantum_hamiltonian"))
  optimizer  <- match.arg(optimizer)
  backend    <- match.arg(backend)
  mitigation <- match.arg(mitigation)
  if (!is.null(seed)) {
    np <- reticulate::import("numpy", delay_load = FALSE)
    np$random$seed(as.integer(seed))
    # qiskit-algorithms draws VQE's random initial point and SPSA's
    # perturbations from its own generator, not numpy's global one; seeding
    # only numpy left both unseeded.
    ag <- reticulate::import("qiskit_algorithms.utils", delay_load = FALSE)
    ag$algorithm_globals$random_seed <- as.integer(seed)
  }

  # Hardware-efficient ansatz. We use the function form introduced in
  # Qiskit 2.1 (the class form `EfficientSU2` was deprecated).
  ansatz <- .qk_env$ql$efficient_su2(num_qubits = hamiltonian$n_qubits,
                                      reps = as.integer(ansatz_reps))

  # Non-statevector back ends need a transpiled circuit that speaks
  # the basis gate set of the target simulator / hardware.
  if (backend != "aer_statevector") {
    ansatz <- .qk_transpile_ansatz(ansatz)
  }

  estimator <- .qk_estimator(backend,
                              shots        = shots,
                              mitigation   = mitigation,
                              ibmq_backend = ibmq_backend,
                              seed         = seed)
  opt <- .qk_optimizer(optimizer, max_iter)

  # Capture the optimisation trajectory via the VQE callback.
  history <- new.env(parent = emptyenv())
  history$energies <- numeric(0)
  callback <- function(eval_count, params, mean, std) {
    history$energies <- c(history$energies, as.numeric(mean))
    invisible(NULL)
  }

  vqe_args <- list(
    estimator = estimator,
    ansatz    = ansatz,
    optimizer = opt,
    callback  = callback
  )
  if (!is.null(initial_point)) {
    vqe_args$initial_point <- reticulate::r_to_py(as.numeric(initial_point))
  }
  vqe <- do.call(.qk_env$qa$VQE, vqe_args)

  result  <- vqe$compute_minimum_eigenvalue(operator = hamiltonian$op)
  energy  <- Re(as.complex(result$eigenvalue))
  params  <- as.numeric(result$optimal_point)
  n_iter  <- tryCatch(as.integer(result$cost_function_evals),
                       error = function(e) NA_integer_)
  exact   <- quantum_vqe_exact(hamiltonian)

  structure(
    list(
      hamiltonian  = hamiltonian,
      ansatz_reps  = as.integer(ansatz_reps),
      optimizer    = optimizer,
      backend      = backend,
      shots        = shots,
      mitigation   = mitigation,
      ibmq_backend = ibmq_backend,
      energy       = energy,
      exact        = exact,
      gap          = abs(energy - exact),
      parameters   = params,
      history      = history$energies,
      n_iter       = n_iter
    ),
    class = "edaphos_quantum_vqe"
  )
}

#' @export
print.edaphos_quantum_vqe <- function(x, ...) {
  cat("<edaphos_quantum_vqe>\n")
  cat(sprintf("  Hamiltonian : %d qubits / %d Pauli terms\n",
              x$hamiltonian$n_qubits, length(x$hamiltonian$pauli_terms)))
  cat(sprintf("  ansatz      : EfficientSU2(reps = %d)\n", x$ansatz_reps))
  cat(sprintf("  optimizer   : %s    backend : %s\n",
              x$optimizer, x$backend))
  shot_desc <- if (is.null(x$shots)) "-" else format(as.integer(x$shots))
  mit_desc  <- x$mitigation %||% "none"
  cat(sprintf("  shots       : %s    mitigation : %s\n",
              shot_desc, mit_desc))
  if (!is.null(x$ibmq_backend) && nzchar(x$ibmq_backend)) {
    cat(sprintf("  ibmq backend: %s\n", x$ibmq_backend))
  }
  cat(sprintf("  n params    : %d   n iter : %s\n",
              length(x$parameters),
              if (is.na(x$n_iter)) "-" else format(x$n_iter)))
  cat(sprintf("  energy      : %.6f\n", x$energy))
  cat(sprintf("  exact       : %.6f\n", x$exact))
  cat(sprintf("  gap         : %.3e\n", x$gap))
  invisible(x)
}
