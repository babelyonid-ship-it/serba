# Gitlab::Database::UpgradeEstimate

Estimates, before an upgrade, how long the index builds of the pending database
migrations take on a self-managed GitLab instance.

The gem has no Rails dependency, so that the estimate can also run outside a GitLab
installation.

This gem is in development. The plan and the status are in
[epic 25405](https://gitlab.com/groups/gitlab-org/-/epics/25405).

## Development

```shell
cd gems/gitlab-database-upgrade_estimate
bundle install
bundle exec rspec
bundle exec rubocop
```
