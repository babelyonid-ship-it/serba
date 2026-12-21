# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mutations::CustomEmoji::Destroy, feature_category: :code_review_workflow do
  include GraphqlHelpers
  let_it_be(:group) { create(:group) }
  let_it_be(:current_user) { create(:user) }
  let_it_be_with_reload(:custom_emoji) { create(:custom_emoji, group: group) }

  let(:args) { { id: custom_emoji.to_global_id } }
  let(:mutation) { described_class.new(object: nil, context: query_context, field: nil) }

  context 'for field tests' do
    subject { described_class }

    it { is_expected.to have_graphql_arguments(:clientMutationId, :id) }
    it { is_expected.to have_graphql_field(:custom_emoji) }
  end

  shared_examples 'does not delete custom emoji' do
    it 'raises exception' do
      expect { subject }
        .to raise_error(Gitlab::Graphql::Errors::ResourceNotAvailable)
    end
  end

  shared_examples 'deletes custom emoji' do
    it 'returns deleted custom emoji' do
      result = subject

      expect(result[:custom_emoji][:name]).to eq(custom_emoji.name)
    end
  end

  describe '#resolve' do
    subject { mutation.resolve(**args) }

    context 'for users who cannot delete' do
      context 'when user has no permissions' do
        it_behaves_like 'does not delete custom emoji'
      end

      context 'when the user is developer and not the owner of custom emoji' do
        before_all do
          group.add_developer(current_user)
        end

        it_behaves_like 'does not delete custom emoji'
      end
    end

    context 'for users who can delete' do
      context 'when user is maintainer' do
        before_all do
          group.add_maintainer(current_user)
        end

        it_behaves_like 'deletes custom emoji'
      end

      context 'when user is owner' do
        before_all do
          group.add_owner(current_user)
        end

        it_behaves_like 'deletes custom emoji'
      end

      context 'when user is developer and creator of the emoji' do
        before_all do
          group.add_developer(current_user)
        end

        before do
          custom_emoji.update_attribute(:creator, current_user)
        end

        it_behaves_like 'deletes custom emoji'
      end
    end
  end
end
