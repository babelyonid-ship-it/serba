# frozen_string_literal: true

# Shared gating for the organization Artifact Registry controllers. An unconfigured base URL,
# a missing feature, and a forbidden organization are indistinguishable: all 404.
# The predicate lives in EE::Organizations::OrganizationHelper, which Organizations::ApplicationController includes.
module ArtifactRegistryGating
  extend ActiveSupport::Concern

  included do
    before_action :ensure_artifact_registry_available!
  end

  private

  def ensure_artifact_registry_available!
    return if artifact_registry_available?(organization)

    render_404
  end
end
