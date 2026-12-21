# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['UploadRegistry'], feature_category: :geo_replication do
  include GraphqlHelpers
  include ::EE::GeoHelpers

  it_behaves_like 'a Geo registry type'

  it 'has the expected fields (other than those included in RegistryType)' do
    expected_fields = %i[file_id]

    expect(described_class).to have_graphql_fields(*expected_fields).at_least
  end

  describe '#data_management_details_path', :enable_admin_mode do
    let_it_be(:admin) { create(:user, :admin) }

    context 'with a legacy registry' do
      let(:registry) { create(:geo_upload_registry) }

      it 'builds the path from the legacy replicator' do
        expect(resolve_field(:data_management_details_path, registry, current_user: admin))
          .to eq("/admin/data_management/uploads/#{registry.file_id}")
      end
    end

    context 'with a partition registry row' do
      let_it_be(:partition_registry) { create(:geo_project_upload_registry) }

      before do
        stub_current_geo_node(create(:geo_node))
        stub_feature_flags(geo_upload_replication: false)
      end

      it 'builds the path from the partition replicator' do
        row = Geo::UploadPartitionRegistriesFinder.new(admin, {}).execute.first

        expect(resolve_field(:data_management_details_path, row, current_user: admin))
          .to eq("/admin/data_management/geo_project_uploads/#{partition_registry.model_record_id}")
      end
    end

    context 'without a model record ID' do
      let(:registry) { build(:geo_upload_registry, file_id: nil) }

      it 'returns nil' do
        expect(resolve_field(:data_management_details_path, registry, current_user: admin)).to be_nil
      end
    end
  end

  describe '#links', :enable_admin_mode do
    let_it_be(:admin) { create(:user, :admin) }

    context 'with a legacy registry' do
      let(:registry) { create(:geo_upload_registry) }

      it 'returns the view link of the upload owner' do
        project = registry.upload.model

        expect(resolve_field(:links, registry, current_user: admin)).to include(
          a_hash_including(type: 'view_model', link: "/admin/projects/#{project.full_path}")
        )
      end
    end

    context 'with a partition registry row' do
      let_it_be(:partition_registry) { create(:geo_project_upload_registry) }

      before do
        stub_current_geo_node(create(:geo_node))
        stub_feature_flags(geo_upload_replication: false)
      end

      it 'returns the view link of the partition upload owner' do
        row = Geo::UploadPartitionRegistriesFinder.new(admin, {}).execute.first
        project = Geo::ProjectUpload.find(partition_registry.model_record_id).model

        expect(resolve_field(:links, row, current_user: admin)).to include(
          a_hash_including(type: 'view_model', link: "/admin/projects/#{project.full_path}")
        )
      end
    end

    context 'without a model record ID' do
      let(:registry) { build(:geo_upload_registry, file_id: nil) }

      before do
        stub_current_geo_node(create(:geo_node))
      end

      it 'returns only the troubleshooting link' do
        expect(resolve_field(:links, registry, current_user: admin).pluck(:type)).to eq(['troubleshooting'])
      end
    end
  end
end
