# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Sbom::SyncProjectArchivedStatusWorker, feature_category: :dependency_management do
  let_it_be(:project) { create(:project, :archived) }
  let_it_be(:occurrence) { create(:sbom_occurrence, archived: false, project: project) }

  let(:job_args) { project.id }

  it_behaves_like 'worker with data consistency', described_class, data_consistency: :always

  it 'deduplicates until executed and reruns once, so the newest archive state wins', :aggregate_failures do
    expect(described_class.get_deduplicate_strategy).to eq(:until_executed)
    expect(described_class.get_deduplication_options).to include(if_deduplicated: :reschedule_once, ttl: 3.hours)
  end

  it 'has a concurrency limit' do
    expect(described_class.get_concurrency_limit).to eq(25)
  end

  it 'defers on the gitlab_sec database health signal for sbom_occurrences' do
    expect(described_class.database_health_check_attrs).to include(
      gitlab_schema: :gitlab_sec, tables: [:sbom_occurrences], delay_by: 1.minute
    )
  end

  it_behaves_like 'an idempotent worker' do
    it 'sets the archived status of the project occurrences' do
      expect { perform_idempotent_work }.to change { occurrence.reload.archived }.from(false).to(true)
    end
  end
end
