# frozen_string_literal: true

require_relative "lib/gitlab/database/upgrade_estimate/version"

Gem::Specification.new do |spec|
  spec.name = "gitlab-database-upgrade_estimate"
  spec.version = Gitlab::Database::UpgradeEstimate::VERSION
  spec.authors = ["group::self-managed database"]
  spec.email = ["engineering@gitlab.com"]

  spec.summary = "Estimates the database migration time of a GitLab upgrade"
  spec.description = "Estimates, before an upgrade, how long the index builds of the pending " \
    "database migrations take on a self-managed GitLab instance."
  spec.homepage = "https://gitlab.com/gitlab-org/gitlab/-/tree/master/gems/gitlab-database-upgrade_estimate"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files = Dir['lib/**/*.rb']
  spec.require_paths = ["lib"]

  spec.add_development_dependency "gitlab-styles", "~> 15.0"
  spec.add_development_dependency "rspec", "~> 3.0"
end
