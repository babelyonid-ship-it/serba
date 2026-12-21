# frozen_string_literal: true

require 'spec_helper'
require_migration!

RSpec.describe RemoveImportIssuesCsvWorkerJobInstances, :migration, feature_category: :team_planning do
  describe '#up' do
    it 'removes the jobs of the deprecated ImportIssuesCsvWorker' do
      expect_next_instance_of(described_class) do |migration|
        expect(migration).to receive(:sidekiq_remove_jobs).with(job_klasses: %w[ImportIssuesCsvWorker])
      end

      migrate!
    end
  end
end
