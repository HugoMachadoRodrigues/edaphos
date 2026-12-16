Hugo Machado Rodrigues
Range Cattle Research and Education Center
Institute of Food and Agricultural Sciences, University of Florida
Ona, Florida, USA
rodrigues.h@ufl.edu

16 December 2026

The Editors
Environmental Modelling & Software
Elsevier

Dear Editors,

I submit the research article "edaphos: a reproducible R framework for frontier digital soil mapping methods with unified uncertainty calibration" for consideration in Environmental Modelling & Software.

Digital soil mapping now borrows causal inference, physics-informed and generative deep learning, graph networks and quantum kernels, but these methods are rarely compared under one protocol, their uncertainty is rarely checked, and their results are rarely reproducible. The paper presents an open-source R framework that implements ten such method families behind one predictive-posterior class, so that their accuracy and their uncertainty are scored with the same proper and diagnostic measures, and in which the tables and reported results are computed from result data distributed with the software.

Applied to soil organic carbon profiles from the World Soil Information Service over the Brazilian Cerrado, the framework gives a deflationary answer. On spatially blocked folds with a 68 km buffer, ordinary least squares on covariates selected by a pedogenetic directed acyclic graph is the most accurate of six methods and among the best calibrated; a graph attention network tuned by nested cross-validation does not beat a tuned random forest. A mechanistic depth equation predicts a held-out deepest horizon with a median absolute error of 0.76 g/kg over 1,105 profiles, but ten profiles with buried organic horizons carry 99% of its squared error. Backdoor adjustment yields associations with sensitivity bounds rather than identified effects, embeddings from a contrastive encoder fail as instruments, and the best local language model, scored against an expert-reviewed reading of 260 abstracts, recovers about half of the causal claims while most of its proposals are wrong. The paper reports these negative results in full rather than setting them aside.

I believe the paper suits Environmental Modelling & Software because it documents open environmental software together with a quantitative evaluation of the methods it implements, and because its subject is how modelling methods should be evaluated before they are trusted in an environmental application: on a common protocol, with calibrated uncertainty, against the simplest defensible baseline, and with software that lets anyone re-run the comparison on their own data. Those lessons apply beyond soils.

The research is fully open. All data analysed are public and retrieved from their original sources by scripts supplied with the manuscript; the soil-profile records are not redistributed because they carry per-record licences. The software is released under the MIT licence at https://github.com/HugoMachadoRodrigues/edaphos and the version the manuscript describes, 2.1.5, is archived on Zenodo under https://doi.org/10.5281/zenodo.25297790, version 2.0.0 is under review at CRAN, and the expert-reviewed gold standard used to score the language models is archived under CC BY 4.0 at https://doi.org/10.5281/zenodo.25018184.

The manuscript is original, has not been published, and is not under consideration elsewhere. I am the sole author and approve the submission. I developed edaphos, which is free and open-source software from which I receive no income, and I declare no other competing interests. The research received no specific funding.

Thank you for considering this submission.

Yours sincerely,

Hugo Machado Rodrigues
