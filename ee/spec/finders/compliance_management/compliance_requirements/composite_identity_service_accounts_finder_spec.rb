# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::ComplianceRequirements::CompositeIdentityServiceAccountsFinder, feature_category: :compliance_management do
  let_it_be(:project) { create(:project) }
  let_it_be(:other_project) { create(:project) }

  let_it_be(:composite_service_account) { create(:user, :ai_service_account, developer_of: project) }

  before_all do
    project.add_developer(create(:user, :service_account))
    other_project.add_developer(create(:user, :ai_service_account))
  end

  describe '#execute' do
    subject(:service_accounts) { described_class.new(project).execute }

    it 'returns only the composite identity service accounts authorized on the project' do
      expect(service_accounts).to contain_exactly(composite_service_account)
    end
  end
end
