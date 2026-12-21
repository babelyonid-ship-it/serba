# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ProjectMemoryPolicy, feature_category: :duo_agent_platform do
  include_context 'with project memory access'

  let_it_be(:memory) { create(:ai_project_memory, project: project, user: user) }

  subject { described_class.new(current_user, memory) }

  it { expect(described_class).to delegate_to(ProjectPolicy) }
  it { expect_allowed(:read_ai_project_memory) }

  # The project delegation denies an anonymous caller before the rule below runs, so reach the conditions directly.
  it 'passes no condition without a user', :aggregate_failures do
    policy = described_class.new(nil, memory)

    expect(policy.condition(:own_memory)).not_to be_pass
    expect(policy.condition(:service_account_acting_for_author)).not_to be_pass
  end

  context 'when the user is another member of the project' do
    let(:current_user) do
      create(:user, developer_of: project).tap do |member|
        create(:gitlab_subscription_user_add_on_assignment, user: member, add_on_purchase: add_on_purchase)
      end
    end

    it { expect_disallowed(:read_ai_project_memory) }
  end

  context 'when the caller is a composite identity service account', :request_store do
    include_context 'with a composite identity acting for the user'

    let(:current_user) { service_account }

    it { expect_allowed(:read_ai_project_memory) }

    context 'when it acts for another user' do
      let(:memory) { create(:ai_project_memory, project: project, user: create(:user, developer_of: project)) }

      it { expect_disallowed(:read_ai_project_memory) }
    end
  end
end
