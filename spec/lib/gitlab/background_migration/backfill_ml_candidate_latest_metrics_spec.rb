# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::BackgroundMigration::BackfillMlCandidateLatestMetrics, feature_category: :mlops do
  let(:organizations) { table(:organizations) }
  let(:namespaces) { table(:namespaces) }
  let(:projects) { table(:projects) }
  let(:ml_experiments) { table(:ml_experiments) }
  let(:ml_candidates) { table(:ml_candidates) }
  let(:ml_candidate_metrics) { table(:ml_candidate_metrics) }
  let(:ml_candidate_latest_metrics) { table(:ml_candidate_latest_metrics) }

  let(:organization) { organizations.create!(name: 'Org', path: 'org') }
  let(:namespace) { namespaces.create!(name: 'Group', path: 'group', organization_id: organization.id) }
  let(:project_namespace) { namespaces.create!(name: 'Project', path: 'project', organization_id: organization.id) }
  let(:project) do
    projects.create!(namespace_id: namespace.id, project_namespace_id: project_namespace.id,
      organization_id: organization.id)
  end

  let(:experiment) { ml_experiments.create!(name: 'experiment', iid: 1, project_id: project.id) }

  let!(:run) { create_run }
  let!(:other_run) { create_run }
  let!(:run_without_metrics) { create_run }

  let!(:old_loss) { create_metric(run, 'loss', 0.9) }
  let!(:new_loss) { create_metric(run, 'loss', 0.5) }
  let!(:accuracy) { create_metric(run, 'accuracy', 0.7) }
  let!(:null_accuracy) { create_metric(run, 'accuracy', nil) }
  let!(:null_only) { create_metric(run, 'null_only', nil) }
  let!(:other_loss) { create_metric(other_run, 'loss', 0.3) }

  def perform_migration
    described_class.new(
      start_cursor: [ml_candidates.minimum(:id)],
      end_cursor: [ml_candidates.maximum(:id)],
      batch_table: :ml_candidates,
      batch_column: :id,
      sub_batch_size: 2,
      pause_ms: 0,
      connection: ApplicationRecord.connection
    ).perform
  end

  def create_run
    ml_candidates.create!(experiment_id: experiment.id, project_id: project.id, eid: SecureRandom.uuid)
  end

  def create_metric(run, name, value)
    ml_candidate_metrics.create!(candidate_id: run.id, project_id: project.id, name: name, value: value, step: 1,
      tracked_at: 1)
  end

  def latest_rows
    ml_candidate_latest_metrics.order(:candidate_id, :name).pluck(:candidate_id, :name, :metric_id, :value)
  end

  it 'stores the newest metric with a value of each name of each run', :aggregate_failures do
    perform_migration

    expect(latest_rows).to eq([
      [run.id, 'accuracy', accuracy.id, 0.7],
      [run.id, 'loss', new_loss.id, 0.5],
      [other_run.id, 'loss', other_loss.id, 0.3]
    ])
    expect(ml_candidate_latest_metrics.find_by(metric_id: new_loss.id)).to have_attributes(
      project_id: project.id, experiment_id: experiment.id, step: 1, tracked_at: 1
    )
  end

  it 'replaces a row that holds an older metric and syncs its experiment' do
    other_experiment = ml_experiments.create!(name: 'other', iid: 2, project_id: project.id)
    ml_candidate_latest_metrics.create!(candidate_id: run.id, project_id: project.id,
      experiment_id: other_experiment.id, metric_id: old_loss.id, name: 'loss', value: 0.9)

    perform_migration

    expect(ml_candidate_latest_metrics.find_by(candidate_id: run.id, name: 'loss'))
      .to have_attributes(metric_id: new_loss.id, experiment_id: experiment.id)
  end

  it 'keeps a row that holds a newer metric' do
    newer_metric_id = non_existing_record_id
    ml_candidate_latest_metrics.create!(candidate_id: run.id, project_id: project.id, experiment_id: experiment.id,
      metric_id: newer_metric_id, name: 'loss', value: 0.1)

    perform_migration

    expect(ml_candidate_latest_metrics.find_by(candidate_id: run.id, name: 'loss'))
      .to have_attributes(metric_id: newer_metric_id, value: 0.1)
  end

  it 'reads the runs with a key share lock' do
    recorder = ActiveRecord::QueryRecorder.new { perform_migration }

    expect(recorder.log).to include(a_string_matching(/FROM "ml_candidates" .* FOR KEY SHARE\)/m))
  end

  it 'gives the same rows when it runs again' do
    perform_migration

    expect { perform_migration }.not_to change { latest_rows }
  end
end
