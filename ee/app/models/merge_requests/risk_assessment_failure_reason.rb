# frozen_string_literal: true

module MergeRequests
  module RiskAssessmentFailureReason
    extend DeclarativeEnum

    key :failure_reason
    name 'MergeRequestRiskAssessmentFailureReason'
    description 'Reason a merge request risk assessment failed.'

    define do
      too_many_areas value: 1, description: N_('More areas apply to the merge request than can be assessed.')
      no_matching_areas value: 2, description: N_('No valid area applies to the merge request.')
      session_failed value: 3, description: N_('The GitLab Duo session failed.')
      session_stopped value: 4, description: N_('The GitLab Duo session was stopped.')
      no_results value: 5, description: N_('The GitLab Duo session finished without results.')
    end
  end
end
