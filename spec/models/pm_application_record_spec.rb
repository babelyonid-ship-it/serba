# frozen_string_literal: true

require 'spec_helper'

RSpec.describe PmApplicationRecord, feature_category: :software_composition_analysis do
  context 'when pm is not configured' do
    before do
      skip 'pm is configured' if Gitlab::Database.has_config?(:pm)
    end

    it 'connects PMDB models to the main database', :aggregate_failures do
      expect(described_class.connection_db_config.name).to eq('main')
      expect(PackageMetadata::ApplicationRecord.connection_db_config.name).to eq('main')
    end

    it 'keeps gitlab_pm on the main connection' do
      expect(Gitlab::Database.gitlab_schemas_for_connection(ApplicationRecord.connection)).to include(:gitlab_pm)
    end
  end

  context 'when pm is configured' do
    before do
      skip 'pm is not configured' unless Gitlab::Database.has_config?(:pm)
    end

    it 'connects PMDB models to the pm database', :aggregate_failures do
      expect(described_class.connection_db_config.name).to eq('pm')
      expect(PackageMetadata::ApplicationRecord.connection_db_config.name).to eq('pm')
    end

    it 'moves gitlab_pm from the main connection to the pm connection', :aggregate_failures do
      skip_if_shared_database(:pm)

      expect(Gitlab::Database.gitlab_schemas_for_connection(ApplicationRecord.connection)).not_to include(:gitlab_pm)
      expect(Gitlab::Database.gitlab_schemas_for_connection(described_class.connection)).to include(:gitlab_pm)
    end
  end
end
