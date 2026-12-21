# frozen_string_literal: true

require 'spec_helper'

# rubocop:disable RSpec/FactoryBot/AvoidCreate -- The skipped objects count is a query, so records must be saved.
RSpec.describe Import::Sync::GithubUpdatesStatusPresenter, feature_category: :importers do
  describe '#to_h' do
    subject(:status) { described_class.new(repository).to_h }

    let_it_be(:project) { create(:project, import_type: 'github') }
    let_it_be(:repository) { create(:import_sync_repository, project: project, authority_state: :provider_canonical) }

    let(:skipper_source) { Import::Sync::Repositories::WorkItems::RejectedObjectSkipper.name }

    it 'returns no skipped objects when none were skipped' do
      expect(status[:skipped_objects_count]).to eq(0)
    end

    it 'counts only the GitHub objects that sync skipped for the project' do
      create_list(:import_failure, 2, :github_import_failure, project: project, source: skipper_source)
      create(:import_failure, :github_import_failure, project: project)
      create(:import_failure, :github_import_failure, source: skipper_source)

      expect(status[:skipped_objects_count]).to eq(2)
    end

    it 'counts by the source that the partial index covers' do
      index = ImportFailure.connection.indexes(:import_failures)
        .find { |index| index.name == 'index_import_failures_on_project_id_for_github_sync_skips' }

      expect(index.where).to include("'#{skipper_source}'")
    end
  end
end
# rubocop:enable RSpec/FactoryBot/AvoidCreate
