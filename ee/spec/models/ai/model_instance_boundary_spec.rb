# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ModelInstanceBoundary, feature_category: :ai_abstraction_layer do
  let_it_be(:organization) { create(:organization) }

  describe 'associations' do
    it { is_expected.to belong_to(:organization).required }
  end

  describe '.for_current_organization' do
    before do
      allow(Ai::Setting).to receive(:for_current_or_default_organization)
        .and_return(Ai::Setting.new(organization: organization))
    end

    it 'returns an unsaved, empty boundary when the organization has no row and does not create one' do
      boundary = nil

      expect { boundary = described_class.for_current_organization }.not_to change { described_class.count }

      expect(boundary).to be_new_record
      expect(boundary).to have_attributes(organization_id: organization.id, policy_version: 0, blocked_families: [])
    end

    it "returns the organization's row and no other" do
      create(:ai_model_instance_boundary)
      row = create(:ai_model_instance_boundary, organization: organization)

      expect(described_class.for_current_organization).to eq(row)
    end
  end

  describe '.delete_for_organization' do
    it "deletes the organization's row and no other" do
      create(:ai_model_instance_boundary, organization: organization)
      other_row = create(:ai_model_instance_boundary)

      described_class.delete_for_organization(organization)

      expect(described_class.all).to contain_exactly(other_row)
    end
  end

  describe '#set_by' do
    it 'is the instance label' do
      expect(build(:ai_model_instance_boundary).set_by).to eq('instance')
    end
  end

  describe '#instance_level?' do
    it 'is true' do
      expect(build(:ai_model_instance_boundary).instance_level?).to be(true)
    end
  end

  describe 'validations' do
    it 'allows one row per organization' do
      create(:ai_model_instance_boundary, organization: organization)

      expect(build(:ai_model_instance_boundary, organization: organization)).not_to be_valid
    end

    it 'checks its lists as a group or project boundary does' do
      boundary = build(:ai_model_instance_boundary, excluded_developer_countries: %w[cn CHN])

      expect(boundary).not_to be_valid
      expect(boundary.excluded_developer_countries).to eq(%w[CN CHN])
    end

    it 'counts each save' do
      boundary = build(:ai_model_instance_boundary, organization: organization)

      boundary.replace_lists(excluded_developer_countries: ['CN'], blocked_families: [], blocked_providers: [],
        blocked_models: [])

      expect(boundary.reload).to have_attributes(policy_version: 1, excluded_developer_countries: ['CN'])
    end
  end
end
