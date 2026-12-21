# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::SecurityOrchestration::SecurityPolicyLimitsResolver, feature_category: :security_policy_management do
  include GraphqlHelpers

  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  subject(:resolved) { resolve(described_class, obj: namespace, ctx: { current_user: user }) }

  specify do
    expect(described_class).to have_nullable_graphql_type(Types::SecurityOrchestration::SecurityPolicyLimitsType)
  end

  context 'when the namespace is a group' do
    let(:namespace) { group }

    it { is_expected.to eq(group) }
  end

  context 'when the namespace is a project namespace' do
    let(:namespace) { project.project_namespace }

    it 'returns the project, not the project namespace' do
      expect(resolved).to eq(project)
    end
  end

  context 'when the namespace is a personal namespace' do
    let(:namespace) { user.namespace }

    it { is_expected.to be_nil }
  end
end
