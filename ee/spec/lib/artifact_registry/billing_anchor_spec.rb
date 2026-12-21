# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ArtifactRegistry::BillingAnchor, feature_category: :artifact_registry do
  describe '.resolve' do
    subject(:resolve) { described_class.resolve(organization) }

    let_it_be(:organization) { create(:organization) }

    context 'when the organization has no top-level group' do
      it 'returns a no_billing_anchor error', :aggregate_failures do
        expect(resolve).to be_error
        expect(resolve.reason).to eq(:no_billing_anchor)
        expect(resolve.message).to eq(s_('ArtifactRegistry|Organization has no top-level groups.'))
      end
    end

    context 'when the organization has one top-level group' do
      let_it_be(:group) { create(:group, organization: organization) }

      before_all do
        create(:group, parent: group, organization: organization)
      end

      it 'returns that group, ignoring subgroups', :aggregate_failures do
        expect(resolve).to be_success
        expect(resolve.payload[:group]).to eq(group)
      end

      context 'when the organization has a second top-level group' do
        before do
          create(:group, organization: organization)
        end

        it 'returns a multiple_billing_anchors error', :aggregate_failures do
          expect(resolve).to be_error
          expect(resolve.reason).to eq(:multiple_billing_anchors)
          expect(resolve.message).to eq(s_('ArtifactRegistry|Organization has more than one top-level group.'))
        end
      end
    end
  end

  describe '.top_level_group' do
    using RSpec::Parameterized::TableSyntax

    subject(:top_level_group) { described_class.top_level_group(anchor) }

    let_it_be(:group) { create(:group) }
    let_it_be(:subgroup) { create(:group, parent: group) }

    let(:anchor) { Struct.new(:billing_entity_type, :billing_entity_id).new(billing_entity_type, billing_entity_id) }

    context 'when the anchor names a top-level group' do
      let(:billing_entity_type) { 'top_level_group' }
      let(:billing_entity_id) { group.id }

      it { is_expected.to eq(group) }
    end

    context 'when the anchor names no usable top-level group' do
      where(:case_name, :billing_entity_type, :billing_entity_id) do
        'a subgroup'           | 'top_level_group' | ref(:subgroup_id)
        'a missing group'      | 'top_level_group' | ref(:missing_id)
        'another entity type'  | 'organization'    | ref(:group_id)
        'no billing entity ID' | 'top_level_group' | nil
      end

      let(:subgroup_id) { subgroup.id }
      let(:missing_id) { non_existing_record_id }
      let(:group_id) { group.id }

      with_them do
        it { is_expected.to be_nil }
      end
    end
  end
end
