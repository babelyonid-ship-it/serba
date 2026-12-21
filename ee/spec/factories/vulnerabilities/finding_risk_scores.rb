# frozen_string_literal: true

FactoryBot.define do
  factory :vulnerability_finding_risk_score, class: 'Vulnerabilities::FindingRiskScore' do
    finding { association(:vulnerabilities_finding, **@overrides.slice(:project).compact) }
    project { finding.project }
    risk_score { Vulnerabilities::RiskScore.from_finding(finding).score }
  end
end
