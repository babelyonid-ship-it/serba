# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::Organizations::ProjectsResolver, feature_category: :organization do
  include GraphqlHelpers

  describe '#resolve' do
    let_it_be(:user) { create(:user) }
    let_it_be(:organization) { create(:organization) }
    let_it_be(:project) { create(:project, :private, organization: organization, developers: user) }

    let(:args) { {} }

    subject(:result) do
      resolve(described_class, obj: organization, args: args, ctx: { current_user: user }).items
    end

    it 'uses Organizations::ProjectsFinder scoped to the organization without the linked group' do
      expect(::Organizations::ProjectsFinder).to receive(:new)
        .with(a_hash_including(
          current_user: user,
          params: a_hash_including(organization: organization, include_linked_group: false)
        ))
        .and_call_original

      expect(result).to contain_exactly(project)
    end

    context 'when include_linked_group is true' do
      let(:args) { { include_linked_group: true } }

      it 'passes include_linked_group: true to the finder' do
        expect(::Organizations::ProjectsFinder).to receive(:new)
          .with(a_hash_including(params: a_hash_including(organization: organization, include_linked_group: true)))
          .and_call_original

        expect(result).to contain_exactly(project)
      end
    end
  end
end
