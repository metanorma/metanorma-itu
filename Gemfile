source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}" }

gemspec

gem "canon", "~> 0.3"
gem "debug"
gem "guard", "~> 2.14"
gem "guard-rspec", "~> 4.7"
gem "kaleidl", "~> 0.1"
gem "metanorma", github: "metanorma/metanorma", branch: "feat/mxg-stack"
gem "metanorma-iso", github: "metanorma/metanorma-iso",
    branch: "feat/ceradoc-metadata-front-end"
gem "openssl"
gem "rake", "~> 13.0"
gem "rspec", "~> 3.6"
gem "rubocop", "~> 1"
gem "rubocop-performance"
gem "sassc-embedded", "~> 1"
gem "simplecov", "~> 0.15"
gem "timecop", "~> 0.9"
gem "webmock"

group :development, :test do
  gem "rubocop-rake"
  gem "rubocop-rspec"
end

eval_gemfile("Gemfile.devel") rescue nil
