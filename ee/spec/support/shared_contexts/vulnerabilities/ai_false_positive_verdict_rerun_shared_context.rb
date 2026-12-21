# frozen_string_literal: true

# Removing an AI false positive verdict adds a dismissed flag with a higher id. Detection running
# again updates the original AI flag in place, so the current flag has the newer updated_at but
# the lower id.
RSpec.shared_context 'with an AI false positive verdict changed after its removal' do
  let(:likely_false_positive_score) { 85 }
  let(:likely_true_positive_score) { 30 }

  # @note The flag services write to the vulnerability's current finding, which is also its only finding here.
  def create_vulnerability_with_finding(project)
    finding = create(:vulnerabilities_finding, project: project)

    create(:vulnerability, project: project, vulnerability_finding: finding, findings: [finding])
  end

  def rerun_ai_verdict_after_removal(vulnerability, first_score:, rerun_score:)
    stub_licensed_features(security_dashboard: true)

    report_verdict(vulnerability, first_score)
    travel(1.minute)
    remove_verdict(vulnerability)
    travel(1.minute)
    report_verdict(vulnerability, rerun_score)
  end

  def report_verdict(vulnerability, score)
    user = create(:user, developer_of: vulnerability.project)
    params = { confidence_score: score, description: 'AI verdict' }

    Vulnerabilities::Flags::UpdateAiDetectionService.new(user, vulnerability, params).execute.tap do |result|
      expect(result).to be_success
    end.payload[:flag]
  end

  def remove_verdict(vulnerability)
    user = create(:user, maintainer_of: vulnerability.project)

    expect(Vulnerabilities::Flags::DismissFalsePositiveService.new(user, vulnerability).execute).to be_success
  end
end
