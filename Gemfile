source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec
gem "metanorma-mirror", "~> 1.0"

gem "metanorma-core", github: "metanorma/metanorma-core", branch: "feat/flavor-table"
# main carries the CitationStyle port: no lib/relaton load paths, so the
# relaton-render facade autoload cannot be stolen at boot
gem "metanorma-iso", github: "metanorma/metanorma-iso", branch: "main"

# TEMPORARY: cross-PR branch pins so CI can resolve the in-flight
# metanorma-standoc namespace rename (Metanorma::Standoc::Document)
# and the pubid-2 / relaton-bib 2.2 / metanorma-document 0.5 chain.
# Revert each pin once the corresponding PR merges:
#   - https://github.com/metanorma/metanorma-standoc/pull/1232
#   - https://github.com/metanorma/metanorma-document/pull/45
gem "metanorma-standoc", github: "metanorma/metanorma-standoc", branch: "main"
# released metanorma-utils 2.0.7 predates GcBudget (utils main carries it)
gem "metanorma-utils", github: "metanorma/metanorma-utils", branch: "main"
gem "metanorma-document", github: "metanorma/metanorma-document", branch: "main"
gem "isodoc", github: "metanorma/isodoc", branch: "main"
# Pin relaton: Its VERSION is the cache grammar_hash and it ships the ITU
# scraper. A floating `>= 3.0.0.pre.alpha.1` (via metanorma-document) lets
# CI resolve a newer pre-release, which wipes the vendored spec cache and
# rewrites fixtures against live www.itu.int.
gem "relaton", "~> 3.1.8"
gem "pubid", "~> 2.0" # 2.0.0 released; the git source now carries the 2.1 pre line

# kaleidl loads the LADL label-style profile carried as data under lib/
# (metanorma-document#215 item 5); dev-bundle test dependency only
gem "kaleidl", "~> 0.1"

eval_gemfile("Gemfile.devel") rescue nil
