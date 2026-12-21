# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::CreateMergeRequestWorker,
  feature_category: :dependency_management do
  let_it_be(:project) { create(:project) }
  let_it_be(:vulnerability) { create(:vulnerability, :with_finding, project: project) }

  let_it_be(:pipeline) do
    create(:ci_pipeline, :success,
      project: project,
      source: :dependency_management_security_update
    )
  end

  let_it_be(:build) { create(:ci_build, :success, pipeline: pipeline) }

  let(:event) do
    Ci::PipelineFinishedEvent.new(data: {
      pipeline_id: pipeline.id,
      status: 'success',
      source: 'dependency_management_security_update',
      partition_id: pipeline.partition_id
    })
  end

  let(:vulnerability_id) { vulnerability.id.to_s }

  subject(:handle_event) { described_class.new.handle_event(event) }

  it_behaves_like 'subscribes to event'

  describe '#handle_event' do
    before do
      stub_licensed_features(dependency_scanning: true)

      allow(Ci::Pipeline).to receive(:find_by_id).and_call_original
      allow(Ci::Pipeline).to receive(:find_by_id).with(pipeline.id).and_return(pipeline)
      allow(pipeline).to receive(:find_job_with_archive_artifacts)
        .with('workload')
        .and_return(build)
      allow(build).to receive(:variables).and_return(
        Gitlab::Ci::Variables::Collection.new([
          { key: 'DEPENDENCY_MANAGEMENT_VULNERABILITY_ID', value: vulnerability_id }
        ])
      )
    end

    context 'when the pipeline succeeded and vulnerability exists' do
      it 'calls CreateMergeRequestService with correct arguments' do
        expect_next_instance_of(
          DependencyManagement::SecurityUpdate::CreateMergeRequestService,
          project: project, pipeline: pipeline, vulnerability: vulnerability
        ) do |service|
          expect(service).to receive(:execute)
            .and_return(ServiceResponse.success(payload: { merge_request: build_stubbed(:merge_request) }))
        end

        handle_event
      end

      it 'leaves the claim to the service' do
        allow(DependencyManagement::SecurityUpdate::CreateMergeRequestService).to receive(:new)
          .and_return(instance_double(DependencyManagement::SecurityUpdate::CreateMergeRequestService,
            execute: ServiceResponse.success(payload: { merge_request: build_stubbed(:merge_request) })))
        expect(DependencyManagement::SecurityUpdate::BatchCreateMergeRequestService).not_to receive(:release_claim)

        handle_event
      end
    end

    context 'when the service skips a user-dismissed remediation' do
      it 'does not raise (no merge request in the payload)' do
        expect_next_instance_of(
          DependencyManagement::SecurityUpdate::CreateMergeRequestService,
          project: project, pipeline: pipeline, vulnerability: vulnerability
        ) do |service|
          expect(service).to receive(:execute).and_return(ServiceResponse.success(payload: { skipped: true }))
        end

        expect { handle_event }.not_to raise_error
      end
    end

    context 'when the pipeline is not a dependency_management_security_update source' do
      let(:pipeline) { create(:ci_pipeline, :success, project: project, source: :push) }

      it 'does not call the service' do
        expect(DependencyManagement::SecurityUpdate::CreateMergeRequestService).not_to receive(:new)

        handle_event
      end
    end

    context 'when the pipeline failed' do
      let(:pipeline) do
        create(:ci_pipeline, :failed,
          project: project,
          source: :dependency_management_security_update
        )
      end

      it 'does not call the service' do
        expect(DependencyManagement::SecurityUpdate::CreateMergeRequestService).not_to receive(:new)

        handle_event
      end
    end

    context 'when the pipeline does not exist' do
      let(:event) do
        Ci::PipelineFinishedEvent.new(data: {
          pipeline_id: non_existing_record_id,
          status: 'success',
          source: 'dependency_management_security_update',
          partition_id: pipeline.partition_id
        })
      end

      it 'does not call the service' do
        expect(DependencyManagement::SecurityUpdate::CreateMergeRequestService).not_to receive(:new)

        handle_event
      end
    end

    context 'when job containing artificat does not exist' do
      before do
        allow(pipeline).to receive(:find_job_with_archive_artifacts)
          .with('workload')
          .and_return(nil)
      end

      it 'does not call the service' do
        expect(DependencyManagement::SecurityUpdate::CreateMergeRequestService).not_to receive(:new)

        handle_event
      end

      it 'logs an error' do
        expect(Gitlab::AppLogger).to receive(:error).with(
          hash_including(
            message: 'DependencyManagement::SecurityUpdate::CreateMergeRequestWorker: job producing artifact not found',
            pipeline_id: pipeline.id,
            project_id: project.id
          )
        )

        handle_event
      end

      it 'releases the claim of a batch workload' do
        expect(DependencyManagement::SecurityUpdate::BatchCreateMergeRequestService)
          .to receive(:release_claim).with(pipeline, reason: :artifact_missing)

        handle_event
      end
    end

    context 'when the vulnerability_id variable is missing' do
      let(:vulnerability_id) { nil }

      it 'does not call the service' do
        expect(DependencyManagement::SecurityUpdate::CreateMergeRequestService).not_to receive(:new)

        handle_event
      end
    end

    context 'with a batch workload' do
      let(:batch_service) { DependencyManagement::SecurityUpdate::BatchCreateMergeRequestService }
      let(:result) { ServiceResponse.success(payload: { merge_request: build_stubbed(:merge_request) }) }
      let(:raw_pairs) { [{ occurrence_id: non_existing_record_id, vulnerability_id: vulnerability.id }].to_json }

      before do
        allow(build).to receive(:variables).and_return(
          Gitlab::Ci::Variables::Collection.new([{ key: 'DEPENDENCY_MANAGEMENT_REMEDIATIONS', value: raw_pairs }])
        )
        allow(Gitlab::AppLogger).to receive(:info)
        allow(Gitlab::AppLogger).to receive(:error)
      end

      it 'hands the pairs to the batch service, and does not call the single-dependency service', :aggregate_failures do
        expect(batch_service).to receive(:new)
          .with(project: project, pipeline: pipeline, raw_remediations: raw_pairs)
          .and_return(instance_double(batch_service, execute: result))
        expect(DependencyManagement::SecurityUpdate::CreateMergeRequestService).not_to receive(:new)

        handle_event
      end

      it 'does not back off the batch' do
        allow(batch_service).to receive(:new).and_return(instance_double(batch_service, execute: result))
        expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).not_to receive(:back_off)

        handle_event
      end

      it 'looks up the workload job once' do
        allow(batch_service).to receive(:new).and_return(instance_double(batch_service, execute: result))

        handle_event

        expect(pipeline).to have_received(:find_job_with_archive_artifacts).once
      end

      it 'logs a successful result at info level, with no error message', :aggregate_failures do
        allow(batch_service).to receive(:new).and_return(instance_double(batch_service, execute: result))

        handle_event

        expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
          'message' => 'DependencyManagement: batch merge request result',
          'result_status' => :success,
          'merge_request_id' => result.payload[:merge_request].id
        ))
        expect(Gitlab::AppLogger).not_to have_received(:info).with(hash_including('error_message'))
      end

      it 'says in the log when the batch was skipped' do
        allow(batch_service).to receive(:new)
          .and_return(instance_double(batch_service, execute: ServiceResponse.success(payload: { skipped: true })))

        handle_event

        expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
          'message' => 'DependencyManagement: batch merge request result', 'skipped' => true
        ))
      end

      it 'logs a failed result at error level' do
        allow(batch_service).to receive(:new)
          .and_return(instance_double(batch_service, execute: ServiceResponse.error(message: 'none')))

        handle_event

        expect(Gitlab::AppLogger).to have_received(:error).with(hash_including(
          'message' => 'DependencyManagement: batch merge request result',
          'result_status' => :error,
          'error_message' => 'none'
        ))
      end

      context 'when it names no pairs' do
        let(:raw_pairs) { '[]' }

        it 'still hands it to the batch service, which releases the claim' do
          expect(batch_service).to receive(:new).with(hash_including(raw_remediations: '[]'))
            .and_return(instance_double(batch_service, execute: ServiceResponse.error(message: 'none')))
          expect(DependencyManagement::SecurityUpdate::CreateMergeRequestService).not_to receive(:new)

          handle_event
        end
      end
    end

    context 'when a workload pipeline did not succeed' do
      let(:source_ref) { DependencyManagement::SecurityUpdate::BatchRequest.source_ref_for('bundler', 'Gemfile.lock') }
      let(:variables) do
        [
          { key: 'DEPENDENCY_MANAGEMENT_REMEDIATIONS', value: '[]' },
          { key: 'DEPENDENCY_MANAGEMENT_SOURCE_REF', value: source_ref }
        ]
      end

      let(:pipeline) { create(:ci_pipeline, :failed, project: project, source: :dependency_management_security_update) }

      before do
        create(:ci_build, :failed, pipeline: pipeline, name: 'workload')
        allow_next_found_instance_of(Ci::Build) do |job|
          allow(job).to receive(:variables).and_return(Gitlab::Ci::Variables::Collection.new(variables))
        end
        allow(Gitlab::AppLogger).to receive(:info)
        allow(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:source_refs).and_return([source_ref])
      end

      it 'releases the claim of a batch workload and logs it', :aggregate_failures do
        expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:release).with(project, source_ref)
        expect(DependencyManagement::SecurityUpdate::BatchCreateMergeRequestService).not_to receive(:new)

        handle_event

        expect(Gitlab::AppLogger).to have_received(:info).with(hash_including(
          Labkit::Fields::CLASS_NAME => 'DependencyManagement::SecurityUpdate::BatchCreateMergeRequestService',
          message: 'DependencyManagement: released the claim of a batch workload the service did not process',
          pipeline_status: 'failed',
          claim_release_reason: :pipeline_unsuccessful
        ))
      end

      it 'backs off the batch' do
        expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:back_off).with(project, source_ref)

        handle_event
      end

      context 'when the project holds no claim' do
        before do
          allow(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:source_refs).and_return([])
        end

        it 'reads no job and releases nothing', :aggregate_failures do
          expect(pipeline).not_to receive(:builds)
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).not_to receive(:release)

          handle_event
        end
      end

      context 'when the pipeline was canceled' do
        let(:pipeline) do
          create(:ci_pipeline, :canceled, project: project, source: :dependency_management_security_update)
        end

        it 'releases the claim and backs off the batch', :aggregate_failures do
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:release).with(project, source_ref)
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:back_off).with(project, source_ref)

          handle_event
        end
      end

      context 'when the pipeline was skipped' do
        let(:pipeline) do
          create(:ci_pipeline, :skipped, project: project, source: :dependency_management_security_update)
        end

        it 'releases the claim without backing off the batch', :aggregate_failures do
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).to receive(:release).with(project, source_ref)
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).not_to receive(:back_off)

          handle_event
        end
      end

      context 'when it is a single-dependency workload' do
        let(:variables) do
          [
            { key: 'DEPENDENCY_MANAGEMENT_VULNERABILITY_ID', value: vulnerability.id.to_s },
            { key: 'DEPENDENCY_MANAGEMENT_SOURCE_REF', value: 'dependency-management/bundler/rack' }
          ]
        end

        it 'neither releases nor backs off anything', :aggregate_failures do
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).not_to receive(:release)
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).not_to receive(:back_off)

          handle_event
        end
      end

      context 'when the source ref is not a batch branch' do
        let(:source_ref) { 'main' }

        it 'releases nothing' do
          expect(DependencyManagement::SecurityUpdate::WorkloadInFlight).not_to receive(:release)

          handle_event
        end
      end
    end

    context 'when the vulnerability does not belong to the project' do
      let_it_be(:other_project) { create(:project) }
      let_it_be(:other_vulnerability) { create(:vulnerability, :with_finding, project: other_project) }

      let(:vulnerability_id) { other_vulnerability.id.to_s }

      it 'does not call the service' do
        expect(DependencyManagement::SecurityUpdate::CreateMergeRequestService).not_to receive(:new)
        handle_event
      end
    end

    context 'when the licensed feature is unavailable' do
      before do
        stub_licensed_features(dependency_scanning: false)
      end

      it 'does not call the service' do
        expect(DependencyManagement::SecurityUpdate::CreateMergeRequestService).not_to receive(:new)

        handle_event
      end

      it 'releases the claim of a batch workload' do
        expect(DependencyManagement::SecurityUpdate::BatchCreateMergeRequestService)
          .to receive(:release_claim).with(pipeline, reason: :unlicensed)

        handle_event
      end
    end

    context 'when the service returns an error' do
      it 'logs the error without raising' do
        allow_next_instance_of(DependencyManagement::SecurityUpdate::CreateMergeRequestService) do |svc|
          allow(svc).to receive(:execute)
            .and_return(ServiceResponse.error(message: 'something went wrong'))
        end

        expect(Gitlab::AppLogger).to receive(:error).with(
          hash_including(
            message: 'DependencyManagement::SecurityUpdate: failed to create merge request',
            reason: 'something went wrong'
          )
        )

        expect { handle_event }.not_to raise_error
      end
    end
  end

  describe 'subscriptions' do
    context 'when source is dependency_management_security_update' do
      it_behaves_like 'subscribes to event' do
        let(:event) do
          Ci::PipelineFinishedEvent.new(data: {
            pipeline_id: pipeline.id,
            status: 'success',
            source: 'dependency_management_security_update',
            partition_id: pipeline.partition_id
          })
        end
      end
    end

    context 'when source is not dependency_management_security_update' do
      it_behaves_like 'ignores the published event' do
        let(:event) do
          Ci::PipelineFinishedEvent.new(data: {
            pipeline_id: pipeline.id,
            status: 'success',
            source: 'push',
            partition_id: pipeline.partition_id
          })
        end
      end
    end
  end
end
