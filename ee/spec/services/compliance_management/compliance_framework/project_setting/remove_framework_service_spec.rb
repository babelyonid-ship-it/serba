# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ComplianceManagement::ComplianceFramework::ProjectSetting::RemoveFrameworkService,
  feature_category: :compliance_management do
  let_it_be(:group) { create(:group) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:project) { create(:project, namespace: subgroup) }
  let_it_be(:framework) { create(:compliance_framework, namespace: group) }
  let_it_be(:current_user) { create(:user) }

  let(:service) { described_class.new(project_id: project.id, current_user: current_user, framework: framework) }

  before do
    stub_licensed_features(compliance_framework: true, custom_compliance_frameworks: true)
  end

  describe '#execute' do
    context 'when user has permission' do
      before_all do
        group.add_owner(current_user)
      end

      context 'when the project setting exists' do
        let!(:project_setting) do
          create(:compliance_framework_project_setting,
            project_id: project.id,
            compliance_management_framework: framework)
        end

        it 'removes the existing project setting record' do
          expect { service.execute }.to change {
            ComplianceManagement::ComplianceFramework::ProjectSettings.count
          }.by(-1)
        end

        it 'returns a successful service response' do
          expect(service.execute.success?).to be true
        end

        it 'publishes a compliance framework changed event' do
          expect(::Gitlab::EventStore).to receive(:publish).with(
            an_instance_of(::Projects::ComplianceFrameworkChangedEvent)
          ).and_call_original

          service.execute
        end

        it 'creates an audit event' do
          expect { service.execute }.to change { AuditEventReader.count }.by(1)
        end

        it 'enqueues the ProjectComplianceStatusesRemovalWorker' do
          expect(ComplianceManagement::ComplianceFramework::ProjectComplianceStatusesRemovalWorker)
            .to receive(:perform_in)
            .with(ComplianceManagement::ComplianceFramework::ProjectSettings::PROJECT_EVALUATOR_WORKER_DELAY,
              project.id, framework.id
            ).once.and_call_original

          service.execute
        end
      end

      context 'when the project setting does not exist' do
        it 'does not remove any project setting records' do
          expect { service.execute }.not_to change { ComplianceManagement::ComplianceFramework::ProjectSettings.count }
        end

        it 'returns a successful service response' do
          expect(service.execute.success?).to be true
        end

        it 'does not publish an event' do
          expect(::Gitlab::EventStore).not_to receive(:publish)

          service.execute
        end

        it 'does not create an audit event' do
          expect { service.execute }.not_to change { AuditEventReader.count }
        end

        it 'does not enqueue the ProjectComplianceStatusesRemovalWorker' do
          expect(ComplianceManagement::ComplianceFramework::ProjectComplianceStatusesRemovalWorker)
            .not_to receive(:perform_in)

          service.execute
        end
      end

      context 'when the project setting cannot be destroyed' do
        let!(:project_setting) do
          create(:compliance_framework_project_setting,
            project_id: project.id,
            compliance_management_framework: framework)
        end

        before do
          allow(framework.projects).to receive(:destroy).with(project.id).and_return(false)
        end

        it 'does not remove the project setting record' do
          expect { service.execute }.not_to change { ComplianceManagement::ComplianceFramework::ProjectSettings.count }
        end

        it 'returns an error service response' do
          response = service.execute

          expect(response.success?).to be false
          expect(response.message).to include("Failed to remove the framework from project")
        end

        it 'does not publish an event' do
          expect(::Gitlab::EventStore).not_to receive(:publish)

          service.execute
        end

        it 'does not create an audit event' do
          expect { service.execute }.not_to change { AuditEventReader.count }
        end

        it 'does not enqueue the ProjectComplianceStatusesRemovalWorker' do
          expect(ComplianceManagement::ComplianceFramework::ProjectComplianceStatusesRemovalWorker)
            .not_to receive(:perform_in)

          service.execute
        end
      end

      context 'when the project does not exist' do
        let(:project_id) { non_existing_record_id }
        let(:service) { described_class.new(project_id: project_id, current_user: current_user, framework: framework) }

        it 'returns a successful service response' do
          response = service.execute

          expect(response.success?).to be true
        end

        it 'does not publish an event' do
          expect(::Gitlab::EventStore).not_to receive(:publish)

          service.execute
        end

        it 'does not create an audit event' do
          expect { service.execute }.not_to change { AuditEventReader.count }
        end

        it 'does not enqueue the ProjectComplianceStatusesRemovalWorker' do
          expect(ComplianceManagement::ComplianceFramework::ProjectComplianceStatusesRemovalWorker)
            .not_to receive(:perform_in)

          service.execute
        end
      end
    end

    context 'when the user is a security manager' do
      let_it_be(:framework_with_pipeline) do
        create(:compliance_framework, :with_pipeline, name: 'With pipeline', namespace: group)
      end

      before_all do
        group.add_member(current_user, Gitlab::Access::SECURITY_MANAGER)
      end

      before do
        stub_licensed_features(
          compliance_framework: true, custom_compliance_frameworks: true,
          evaluate_group_level_compliance_pipeline: true)
      end

      context 'when the framework has a pipeline configuration' do
        let(:framework) { framework_with_pipeline }

        context 'when the framework is assigned to the project' do
          before do
            create(:compliance_framework_project_setting, project_id: project.id,
              compliance_management_framework: framework)
          end

          it 'returns an error and keeps the project setting', :aggregate_failures do
            response = nil

            expect { response = service.execute }
              .not_to change { ComplianceManagement::ComplianceFramework::ProjectSettings.count }
            expect(response).to be_error
            expect(response.message).to eq(
              "You are not allowed to remove framework #{framework.name} from project #{project.name} " \
                "because it has a compliance pipeline configured.")
          end

          context 'when the compliance pipeline feature is not licensed' do
            before do
              stub_licensed_features(compliance_framework: true, custom_compliance_frameworks: true)
            end

            it 'removes the project setting' do
              expect { service.execute }.to change { ComplianceManagement::ComplianceFramework::ProjectSettings.count }
                .by(-1)
            end
          end
        end

        context 'when the framework is not assigned to the project' do
          it 'returns a successful service response without the error message', :aggregate_failures do
            response = service.execute

            expect(response).to be_success
            expect(response.message).to be_nil
          end
        end
      end

      context 'when the framework has no pipeline configuration' do
        before do
          create(:compliance_framework_project_setting, project_id: project.id,
            compliance_management_framework: framework)
        end

        it 'removes the project setting' do
          expect { service.execute }.to change { ComplianceManagement::ComplianceFramework::ProjectSettings.count }
            .by(-1)
        end
      end

      context 'when the framework belongs to the CSP group' do
        include Security::PolicyCspHelpers

        let_it_be(:csp_group) { create(:group) }
        let_it_be(:csp_framework) do
          create(:compliance_framework, :with_pipeline, name: 'CSP framework', namespace: csp_group)
        end

        let(:framework) { csp_framework }

        before do
          stub_csp_group(csp_group)
          project.clear_memoization(:organization_policy_setting)
          create(:compliance_framework_project_setting, project_id: project.id,
            compliance_management_framework: framework)
        end

        before_all do
          csp_group.add_member(current_user, Gitlab::Access::SECURITY_MANAGER)
        end

        it 'returns the denial message and keeps the project setting', :aggregate_failures do
          response = nil

          expect { response = service.execute }
            .not_to change { ComplianceManagement::ComplianceFramework::ProjectSettings.count }
          expect(response).to be_error
          expect(response.message).to eq(
            "You are not allowed to remove framework #{framework.name} from project #{project.name} " \
              "because it has a compliance pipeline configured.")
        end

        context 'when the user is an owner of the CSP group' do
          before_all do
            csp_group.add_owner(current_user)
          end

          it 'removes the project setting' do
            expect { service.execute }.to change { ComplianceManagement::ComplianceFramework::ProjectSettings.count }
              .by(-1)
          end
        end
      end
    end

    context 'when the user is an owner and the framework has a pipeline configuration' do
      let_it_be(:current_user) { create(:user, owner_of: group) }
      let_it_be(:framework) { create(:compliance_framework, :with_pipeline, name: 'With pipeline', namespace: group) }

      before do
        stub_licensed_features(
          compliance_framework: true, custom_compliance_frameworks: true,
          evaluate_group_level_compliance_pipeline: true)

        create(:compliance_framework_project_setting, project_id: project.id,
          compliance_management_framework: framework)
      end

      it 'removes the project setting' do
        expect { service.execute }.to change { ComplianceManagement::ComplianceFramework::ProjectSettings.count }
          .by(-1)
      end
    end

    context 'when user does not have permission' do
      it 'returns an error service response' do
        response = service.execute

        expect(response.success?).to be false
        expect(response.message).to eq('Not permitted to create framework')
      end

      it 'does not remove any project setting records' do
        expect { service.execute }.not_to change { ComplianceManagement::ComplianceFramework::ProjectSettings.count }
      end

      it 'does not publish an event' do
        expect(::Gitlab::EventStore).not_to receive(:publish)

        service.execute
      end

      it 'does not create an audit event' do
        expect { service.execute }.not_to change { AuditEventReader.count }
      end

      it 'does not enqueue the ProjectComplianceStatusesRemovalWorker' do
        expect(ComplianceManagement::ComplianceFramework::ProjectComplianceStatusesRemovalWorker)
          .not_to receive(:perform_in)

        service.execute
      end
    end
  end
end
