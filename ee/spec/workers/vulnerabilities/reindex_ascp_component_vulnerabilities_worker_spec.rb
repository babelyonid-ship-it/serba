# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Vulnerabilities::ReindexAscpComponentVulnerabilitiesWorker,
  feature_category: :vulnerability_management do
  let_it_be(:component) { create(:security_ascp_component) }
  let_it_be(:project) { component.project }
  let_it_be(:findings) { create_list(:vulnerabilities_finding, 3, :detected, project: project) }
  let_it_be(:finding_without_vulnerability) { create(:vulnerabilities_finding, project: project) }
  let_it_be(:other_component_finding) { create(:vulnerabilities_finding, :detected, project: project) }

  let(:component_id) { component.id }

  let(:worker) { described_class.new }

  subject(:perform) { worker.perform(component_id) }

  before_all do
    [*findings, finding_without_vulnerability].each do |finding|
      create(:vulnerability_finding_ascp_component_link, project: project,
        vulnerability_finding: finding, ascp_component: component)
    end

    create(:vulnerability_finding_ascp_component_link, project: project, vulnerability_finding: other_component_finding)
  end

  before do
    stub_ee_application_setting(elasticsearch_indexing: true)
  end

  it_behaves_like 'an idempotent worker' do
    let(:job_args) { [component_id] }
  end

  it 're-indexes the vulnerabilities linked to the component, in batches', :aggregate_failures do
    stub_const("#{described_class}::BATCH_SIZE", 2)

    expect(Vulnerabilities::EsHelper).to receive(:sync_elasticsearch)
      .with(match_array(findings.first(2).map(&:vulnerability_id))).ordered
    expect(Vulnerabilities::EsHelper).to receive(:sync_elasticsearch)
      .with([findings.last.vulnerability_id]).ordered
    expect(worker).to receive(:log_extra_metadata_on_done).with(:batches_processed, 2)
    expect(worker).to receive(:log_extra_metadata_on_done).with(:continuation_enqueued, false)

    perform
  end

  it 'starts from the given link' do
    expect(Vulnerabilities::EsHelper).to receive(:sync_elasticsearch).once
      .with([findings.last.vulnerability_id])

    worker.perform(component_id, findings.last.ascp_component_link.id)
  end

  context 'when the job runs out of time' do
    before do
      allow_next_instance_of(Gitlab::Metrics::RuntimeLimiter) do |limiter|
        allow(limiter).to receive(:over_time?).and_return(true)
      end
    end

    it 'schedules a job for the links after the batch it re-indexed', :aggregate_failures do
      stub_const("#{described_class}::BATCH_SIZE", 2)

      expect(Vulnerabilities::EsHelper).to receive(:sync_elasticsearch).once
        .with(match_array(findings.first(2).map(&:vulnerability_id)))
      expect(described_class).to receive(:perform_async)
        .with(component_id, findings.second.ascp_component_link.id + 1)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:batches_processed, 1)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:continuation_enqueued, true)

      perform
    end

    it 'does not schedule a job after a short batch, which is the last one' do
      expect(described_class).not_to receive(:perform_async)

      perform
    end
  end

  context 'when the component has no links' do
    let_it_be(:empty_component) { create(:security_ascp_component, project: project) }

    let(:component_id) { empty_component.id }

    it 'reads once and does not re-index', :aggregate_failures do
      expect(Vulnerabilities::EsHelper).not_to receive(:sync_elasticsearch)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:batches_processed, 0)
      expect(worker).to receive(:log_extra_metadata_on_done).with(:continuation_enqueued, false)

      perform
    end
  end

  context 'when the linked findings have no vulnerability' do
    let_it_be(:other_component) { create(:security_ascp_component, project: project) }

    let(:component_id) { other_component.id }

    before_all do
      create(:vulnerability_finding_ascp_component_link, project: project, ascp_component: other_component)
    end

    it 'does not re-index' do
      expect(Vulnerabilities::EsHelper).not_to receive(:sync_elasticsearch)

      perform
    end
  end

  context 'when the component no longer exists' do
    let(:component_id) { non_existing_record_id }

    it 'does not re-index' do
      expect(Vulnerabilities::EsHelper).not_to receive(:sync_elasticsearch)

      perform
    end
  end

  context 'when Elasticsearch indexing is disabled' do
    before do
      stub_ee_application_setting(elasticsearch_indexing: false)
    end

    it 'does not re-index' do
      expect(Vulnerabilities::EsHelper).not_to receive(:sync_elasticsearch)

      perform
    end
  end
end
