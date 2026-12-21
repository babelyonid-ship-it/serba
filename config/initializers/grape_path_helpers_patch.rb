# frozen_string_literal: true

# grape-path-helpers builds its table of `api_v4_*_path` helpers once per process, from the
# API classes loaded at that moment, and keeps it across code reloads. In development the
# REST API loads on the first API request (API::LazyMount). A web page that calls such a
# helper before that would store an empty table, and every helper would raise
# NoMethodError until the process restarts. Load the API before the table is built.
#
# Behaviour is pinned by spec/initializers/grape_path_helpers_patch_spec.rb.
module GrapePathHelpersPatch
  def decorated_routes_by_helper_name
    # rubocop:disable Gitlab/ModuleWithInstanceVariables -- the ivar is grape-path-helpers' own
    ::API::API unless @decorated_routes_by_helper_name # rubocop:disable Lint/Void -- referenced for its load side effect
    # rubocop:enable Gitlab/ModuleWithInstanceVariables

    super
  end
end

Grape::API::Instance.singleton_class.prepend(GrapePathHelpersPatch)
