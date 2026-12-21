# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::OrganizationDetail, feature_category: :organization do
  describe 'associations' do
    it { is_expected.to belong_to(:organization).inverse_of(:organization_detail) }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:organization) }
    it { is_expected.to validate_length_of(:description).is_at_most(1024) }

    describe 'state_metadata' do
      let(:organization_detail) { create(:organization_detail) }

      it 'validates json_schema when state_metadata changes' do
        organization_detail.state_metadata = { invalid_key: 'value' }

        expect(organization_detail).not_to be_valid
        expect(organization_detail.errors[:state_metadata]).to be_present
      end

      it 'does not validate json_schema when state_metadata is unchanged' do
        # Simulate invalid data already in the database
        organization_detail.update_column(:state_metadata, { invalid_key: 'value' })
        organization_detail.reload

        # Update a different attribute
        organization_detail.description = 'New description'

        expect(organization_detail).to be_valid
      end
    end
  end

  describe 'jsonb_accessor for ID fields' do
    let(:organization_detail) { create(:organization_detail) }
    # IDs on a cell start far above the 4-byte integer range
    let(:cell_id) { 9_000_000_000_001 }

    where(:field) do
      [
        :last_changed_by_user_id,
        :soft_deletion_scheduled_by_user_id,
        :confirmed_by_user_id
      ]
    end

    with_them do
      it 'stores and loads an ID above the 4-byte integer range' do
        organization_detail.update!(field => cell_id)

        expect(organization_detail.reload.public_send(field)).to eq(cell_id)
      end
    end

    it 'loads an ID above the 4-byte integer range that is already stored' do
      organization_detail.update_column(:state_metadata, { 'confirmed_by_user_id' => cell_id })

      expect(organization_detail.reload.confirmed_by_user_id).to eq(cell_id)
    end
  end

  it_behaves_like Avatarable do
    let(:model) { create(:organization_detail) }
  end

  describe '#description_html' do
    let_it_be(:model) { create(:organization_detail, description: '### Foo **Bar**') }
    let(:expected_description) { ' Foo <strong>Bar</strong> ' }

    subject { model.description_html }

    it { is_expected.to eq_no_sourcepos(expected_description) }
  end

  context 'with uploads' do
    it_behaves_like 'model with uploads', false do
      let(:model_object) { create(:organization_detail) }
      let(:upload_attribute) { :avatar }
      let(:uploader_class) { AttachmentUploader }
    end
  end

  describe '#uploads_sharding_key' do
    it 'returns organization_id' do
      organization_detail = build_stubbed(:organization_detail)

      expect(organization_detail.uploads_sharding_key).to eq(organization_id: organization_detail.organization_id)
    end
  end
end
