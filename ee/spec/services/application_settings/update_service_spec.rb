# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ApplicationSettings::UpdateService, feature_category: :settings do
  let_it_be(:user) { create(:user) }
  let(:setting) { ApplicationSetting.create_from_defaults }
  let(:service) { described_class.new(setting, user, opts) }
  let_it_be(:default_organization) { create(:organization) }

  before do
    allow(::Organizations::Organization).to receive(:default_organization).and_return(default_organization)
  end

  shared_examples 'application_setting_audit_events_from_to' do
    it 'calls auditor' do
      expect { service.execute }.to change { AuditEventReader.count }.by(1)
      service.execute

      event = AuditEventReader.last
      expect(event.details[:from]).to eq change_from
      expect(event.details[:to]).to eq change_to
      expect(event.details[:change]).to eq change_field
    end

    context 'when user is nil' do
      let(:user) { nil }

      it "does not log an event" do
        expect { service.execute }.to not_change { AuditEventReader.count }
      end
    end
  end

  describe '#execute' do
    context 'common params' do
      let(:opts) { { home_page_url: 'http://foo.bar' } }
      let(:change_field) { 'home_page_url' }
      let(:change_to) { 'http://foo.bar' }
      let(:change_from) { nil }

      before do
        stub_licensed_features(extended_audit_events: true, admin_audit_log: true, code_owner_approval_required: true)
      end

      it 'properly updates settings with given params' do
        service.execute

        expect(setting.home_page_url).to eql(opts[:home_page_url])
      end

      it_behaves_like 'application_setting_audit_events_from_to'
    end

    context 'with valid params' do
      let(:opts) { { repository_size_limit: '100' } }

      it 'returns success params' do
        expect(service.execute).to be(true)
      end
    end

    context 'with invalid params' do
      let(:opts) { { repository_size_limit: '-100' } }

      it 'returns error params' do
        expect(service.execute).to be(false)
      end
    end

    context 'elasticsearch_indexing update', feature_category: :global_search do
      let(:helper) { Search::Elastic::Helper.new }

      before do
        allow(Search::Elastic::Helper).to receive(:new).and_return(helper)
      end

      context 'index creation' do
        let(:opts) { { elasticsearch_indexing: true } }

        context 'when index does not exist' do
          it 'creates a new index' do
            expect(helper).to receive(:create_empty_index).with(options: { skip_if_exists: true })
            expect(helper).to receive(:create_standalone_indices).with(options: { skip_if_exists: true })
            expect(helper).to receive(:migrations_index_exists?).and_return(false)
            expect(helper).to receive(:create_migrations_index)
            expect(::Elastic::DataMigrationService).to receive(:mark_all_as_completed!)

            service.execute
          end
        end

        context 'when migrations index exists' do
          before do
            allow(helper).to receive(:create_empty_index).with(options: { skip_if_exists: true })
            allow(helper).to receive(:create_standalone_indices).with(options: { skip_if_exists: true })

            allow(helper).to receive(:migrations_index_exists?).and_return(true)
          end

          it 'does not create the migration index or mark migrations as complete' do
            expect(helper).not_to receive(:create_migrations_index)
            expect(::Elastic::DataMigrationService).not_to receive(:mark_all_as_completed!)

            service.execute
          end
        end

        context 'when an AuthorizationError is raised' do
          it 'does not throw exception' do
            expect(helper).to receive(:create_empty_index)
              .and_raise(Gitlab::Search::Client::AuthorizationError.new('Unauthorized'))
            expect(helper).not_to receive(:create_standalone_indices)

            expect { service.execute }.not_to raise_error
          end
        end

        context 'when a ConnectionError is raised' do
          it 'does not throw exception' do
            expect(helper).to receive(:create_empty_index)
              .and_raise(Gitlab::Search::Client::ConnectionError.new('Search cluster unavailable'))
            expect(helper).not_to receive(:create_standalone_indices)

            expect { service.execute }.not_to raise_error
          end
        end

        context 'when Elasticsearch::Transport::Transport::Error is raised' do
          it 'does not throw exception' do
            expect(helper).to receive(:create_empty_index)
              .and_raise(Elasticsearch::Transport::Transport::Error.new('error'))
            expect(helper).not_to receive(:create_standalone_indices)

            expect { service.execute }.not_to raise_error
          end
        end

        context 'when modifying a non Advanced Search setting' do
          let(:opts) { { repository_size_limit: '100' } }

          it 'does not check index_exists' do
            expect(helper).not_to receive(:create_empty_index)

            service.execute
          end
        end
      end
    end

    context 'repository_size_limit assignment as Bytes' do
      let(:service) { described_class.new(setting, user, opts) }

      context 'when param present' do
        let(:opts) { { repository_size_limit: '100' } }

        it 'converts from MiB to Bytes' do
          service.execute

          expect(setting.reload.repository_size_limit).to eql(100 * 1024 * 1024)
        end
      end

      context 'when param not present' do
        let(:opts) { { repository_size_limit: '' } }

        it 'does not update due to invalidity' do
          service.execute

          expect(setting.reload.repository_size_limit).to be_zero
        end

        it 'assign nil value' do
          service.execute

          expect(setting.repository_size_limit).to be_nil
        end
      end

      context 'elasticsearch', feature_category: :global_search do
        context 'limiting namespaces and projects' do
          before do
            setting.update!(elasticsearch_indexing: true)
            setting.update!(elasticsearch_limit_indexing: true)
          end

          context 'namespaces' do
            let(:namespaces) { create_list(:namespace, 3) }

            it 'creates ElasticsearchIndexedNamespace objects when given elasticsearch_namespace_ids' do
              opts = { elasticsearch_namespace_ids: namespaces.map(&:id).join(',') }

              expect do
                described_class.new(setting, user, opts).execute
              end.to change { ElasticsearchIndexedNamespace.count }.by(3)
            end

            it 'deletes ElasticsearchIndexedNamespace objects not in elasticsearch_namespace_ids' do
              create :elasticsearch_indexed_namespace, namespace: namespaces.last
              opts = { elasticsearch_namespace_ids: namespaces.first(2).map(&:id).join(',') }

              expect do
                described_class.new(setting, user, opts).execute
              end.to change { ElasticsearchIndexedNamespace.count }.from(1).to(2)

              expect(ElasticsearchIndexedNamespace.where(namespace_id: namespaces.last.id)).not_to exist
            end

            it 'disregards already existing ElasticsearchIndexedNamespace in elasticsearch_namespace_ids' do
              create :elasticsearch_indexed_namespace, namespace: namespaces.first
              opts = { elasticsearch_namespace_ids: namespaces.first(2).map(&:id).join(',') }

              expect do
                described_class.new(setting, user, opts).execute
              end.to change { ElasticsearchIndexedNamespace.count }.from(1).to(2)

              expect(ElasticsearchIndexedNamespace.pluck(:namespace_id)).to match_array([namespaces.first.id,
                namespaces.second.id])
            end
          end

          context 'projects' do
            let(:projects) { create_list(:project, 3) }

            it 'creates ElasticsearchIndexedProject objects when given elasticsearch_project_ids' do
              opts = { elasticsearch_project_ids: projects.map(&:id).join(',') }

              expect do
                described_class.new(setting, user, opts).execute
              end.to change { ElasticsearchIndexedProject.count }.by(3)
            end

            it 'deletes ElasticsearchIndexedProject objects not in elasticsearch_project_ids' do
              create :elasticsearch_indexed_project, project: projects.last
              opts = { elasticsearch_project_ids: projects.first(2).map(&:id).join(',') }

              expect do
                described_class.new(setting, user, opts).execute
              end.to change { ElasticsearchIndexedProject.count }.from(1).to(2)

              expect(ElasticsearchIndexedProject.where(project_id: projects.last.id)).not_to exist
            end

            it 'disregards already existing ElasticsearchIndexedProject in elasticsearch_project_ids' do
              create :elasticsearch_indexed_project, project: projects.first
              opts = { elasticsearch_project_ids: projects.first(2).map(&:id).join(',') }

              expect do
                described_class.new(setting, user, opts).execute
              end.to change { ElasticsearchIndexedProject.count }.from(1).to(2)

              expect(ElasticsearchIndexedProject.pluck(:project_id)).to eq([projects.first.id, projects.second.id])
            end
          end
        end

        context 'setting number_of_shards and number_of_replicas' do
          let(:alias_name) { 'alias-name' }

          it 'accepts hash values' do
            opts = { elasticsearch_shards: { alias_name => 10 }, elasticsearch_replicas: { alias_name => 2 } }

            described_class.new(setting, user, opts).execute

            setting = Elastic::IndexSetting[alias_name]
            expect(setting.number_of_shards).to eq(10)
            expect(setting.number_of_replicas).to eq(2)
          end

          it 'accepts legacy (integer) values' do
            opts = { elasticsearch_shards: 32, elasticsearch_replicas: 3 }

            described_class.new(setting, user, opts).execute

            Elastic::IndexSetting.every_alias do |setting|
              expect(setting.number_of_shards).to eq(32)
              expect(setting.number_of_replicas).to eq(3)
            end
          end
        end
      end
    end

    context 'user cap setting', feature_category: :seat_cost_management do
      shared_examples 'worker is not called' do
        it 'does not call ApproveBlockedPendingApprovalUsersWorker' do
          expect(ApproveBlockedPendingApprovalUsersWorker).not_to receive(:perform_async)

          service.execute
        end
      end

      shared_examples 'worker is called' do
        it 'calls ApproveBlockedPendingApprovalUsersWorker' do
          expect(ApproveBlockedPendingApprovalUsersWorker).to receive(:perform_async)

          service.execute
        end
      end

      context 'when new user cap is set to nil' do
        context 'when changing new user cap to any number' do
          let(:opts) { { new_user_signups_cap: 10, seat_control: ::ApplicationSetting::SEAT_CONTROL_USER_CAP } }

          include_examples 'worker is not called'
        end

        context 'when leaving new user cap set to nil' do
          let(:opts) { { new_user_signups_cap: nil, seat_control: ::ApplicationSetting::SEAT_CONTROL_OFF } }

          include_examples 'worker is not called'
        end
      end

      context 'when new user cap is set to a number' do
        let(:setting) do
          create(:application_setting, new_user_signups_cap: 10, seat_control: ::ApplicationSetting::SEAT_CONTROL_USER_CAP)
        end

        context 'when decreasing new user cap' do
          let(:opts) { { new_user_signups_cap: 8, auto_approve_pending_users: 'true' } }

          include_examples 'worker is not called'
        end

        context 'when increasing new user cap' do
          let(:opts) { { new_user_signups_cap: 15 } }

          include_examples 'worker is not called'

          context 'when auto approval is enabled' do
            let(:opts) { { new_user_signups_cap: 15, auto_approve_pending_users: 'true' } }

            include_examples 'worker is called'
          end
        end

        context 'when changing user cap to nil' do
          let(:opts) { { new_user_signups_cap: nil, seat_control: ::ApplicationSetting::SEAT_CONTROL_OFF } }

          include_examples 'worker is not called'

          context 'when auto approval is enabled' do
            let(:opts) { { new_user_signups_cap: nil, seat_control: ::ApplicationSetting::SEAT_CONTROL_OFF, auto_approve_pending_users: 'true' } }

            include_examples 'worker is called'
          end
        end
      end
    end

    shared_examples 'when updating duo settings' do |setting_key, setting_val|
      let(:params) { { setting_key => setting_val } }
      let(:service) { described_class.new(setting, user, params) }

      it 'triggers the CascadeDuoSettingsWorker with correct arguments' do
        expect(AppConfig::CascadeDuoSettingsWorker).to receive(:perform_async)
          .with(params.stringify_keys)

        service.execute
      end

      it 'updates the setting' do
        result = service.execute

        expect(result).to be_truthy

        expect(setting.reload.send(setting_key)).to be(setting_val)
      end
    end

    context 'when the service creates the application setting' do
      let(:setting) { ApplicationSetting.build_from_defaults }
      let(:service) { described_class.new(setting, user, { help_page_text: 'Help' }) }

      it 'does not trigger the CascadeDuoSettingsWorker for AI settings left at their default' do
        expect(AppConfig::CascadeDuoSettingsWorker).not_to receive(:perform_async)

        service.execute

        expect(setting).to be_persisted
      end
    end

    context 'when updating duo_features_enabled' do
      before do
        setting.update!(duo_features_enabled: false)
      end

      it_behaves_like 'when updating duo settings', :duo_features_enabled, true

      it 'reads only the changed settings, without decrypting the others' do
        expect(setting).not_to receive(:attributes)

        described_class.new(setting, user, { duo_features_enabled: true }).execute
      end
    end

    context 'when duo_availability is set to always_on' do
      let(:service) { described_class.new(setting, user, { duo_availability: 'always_on' }) }

      before do
        setting.update!(duo_features_enabled: false, lock_duo_features_enabled: false)
      end

      it 'enqueues AppConfig::CascadeDuoSettingsWorker with duo_features_enabled: true' do
        expect(AppConfig::CascadeDuoSettingsWorker).to receive(:perform_async)
          .with(hash_including('duo_features_enabled' => true, 'lock_duo_features_enabled' => true))

        service.execute
      end

      it 'sets duo_features_enabled to true on the application setting' do
        service.execute

        expect(setting.reload.duo_features_enabled).to be(true)
      end

      it 'sets lock_duo_features_enabled to true on the application setting' do
        service.execute

        expect(setting.reload.lock_duo_features_enabled).to be(true)
      end
    end

    context 'when updating duo_remote_flows_enabled' do
      before do
        setting.update!(duo_remote_flows_enabled: true)
      end

      it_behaves_like 'when updating duo settings', :duo_remote_flows_enabled, false
    end

    context 'when updating ai_audit_events_storage_enabled' do
      let(:service) { described_class.new(setting, user, { ai_audit_events_storage_enabled: true }) }

      before do
        setting.update!(ai_audit_events_storage_enabled: false)
      end

      it 'triggers the CascadeDuoSettingsWorker with the synced settings' do
        expect(AppConfig::CascadeDuoSettingsWorker).to receive(:perform_async).with({
          'ai_audit_events_storage_enabled' => true,
          'ai_governance_enabled' => true,
          'ai_governance_dap_dashboard_enabled' => true,
          'ai_governance_external_agents_dashboard_enabled' => true,
          'ai_governance_mcp_auditing_enabled' => true
        })

        service.execute
      end

      it 'updates the setting' do
        expect(service.execute).to be_truthy
        expect(setting.reload.ai_audit_events_storage_enabled).to be(true)
      end

      context 'when the instance already has the synced settings' do
        before do
          setting.update!(
            ai_governance_enabled: true,
            ai_governance_dap_dashboard_enabled: true,
            ai_governance_external_agents_dashboard_enabled: true,
            ai_governance_mcp_auditing_enabled: true
          )
        end

        it 'still includes the synced settings in the cascade' do
          expect(AppConfig::CascadeDuoSettingsWorker).to receive(:perform_async).with({
            'ai_audit_events_storage_enabled' => true,
            'ai_governance_enabled' => true,
            'ai_governance_dap_dashboard_enabled' => true,
            'ai_governance_external_agents_dashboard_enabled' => true,
            'ai_governance_mcp_auditing_enabled' => true
          })

          service.execute
        end

        it 'reads only the synced settings, without decrypting the others' do
          expect(setting).not_to receive(:attributes)

          service.execute
        end
      end
    end

    context 'when updating ai_governance_enabled' do
      before do
        setting.update!(ai_governance_enabled: false)
      end

      it_behaves_like 'when updating duo settings', :ai_governance_enabled, true
    end

    %i[
      ai_governance_dap_dashboard_enabled
      ai_governance_external_agents_dashboard_enabled
      ai_governance_mcp_auditing_enabled
    ].each do |setting_name|
      context "when updating #{setting_name}" do
        before do
          setting.update!(setting_name => false)
        end

        it_behaves_like 'when updating duo settings', setting_name, true
      end
    end

    context 'when updating ai_agent_governance_enforcement' do
      before do
        setting.update!(ai_agent_governance_enforcement: 0)
      end

      it_behaves_like 'when updating duo settings', :ai_agent_governance_enforcement, 2
    end

    context 'when updating duo_foundational_flows_enabled' do
      before do
        setting.update!(duo_foundational_flows_enabled: false)
      end

      it_behaves_like 'when updating duo settings', :duo_foundational_flows_enabled, true
    end

    context 'when updating duo_scheduled_triggers_enabled' do
      before do
        setting.update!(duo_scheduled_triggers_enabled: false)
      end

      it_behaves_like 'when updating duo settings', :duo_scheduled_triggers_enabled, true
    end

    context 'when updating duo_code_suggestions_enabled' do
      before do
        setting.update!(duo_code_suggestions_enabled: false)
      end

      it_behaves_like 'when updating duo settings', :duo_code_suggestions_enabled, true
    end

    context 'when turning on Feature preview' do
      using RSpec::Parameterized::TableSyntax

      let(:opts) { { instance_level_ai_beta_features_enabled: true } }

      before do
        setting.update!(instance_level_ai_beta_features_enabled: false)
      end

      where(:stored_value, :submitted_value, :expected_value) do
        nil   | nil   | true
        false | nil   | false
        true  | nil   | true
        nil   | false | false
      end

      with_them do
        it 'sets Auto on in the same save only when it was never set' do
          setting.update!(auto_model_routing_enabled: stored_value) unless stored_value.nil?
          opts[:auto_model_routing_enabled] = submitted_value unless submitted_value.nil?

          service.execute

          expect(setting.reload.auto_model_routing_enabled).to be(expected_value)
        end
      end

      context 'when Feature preview was already on' do
        before do
          setting.update!(instance_level_ai_beta_features_enabled: true)
        end

        it 'does not set Auto' do
          service.execute

          expect(setting.reload.auto_model_routing_enabled).to be_nil
        end
      end

      describe 'tracking' do
        let(:event) { 'auto_model_routing_setting_changed' }

        it 'tracks the value set when Feature preview is turned on' do
          expect { service.execute }
            .to trigger_internal_events(event)
            .with(user: user,
              additional_properties: { label: 'instance', property: 'default_on_feature_preview', value: 1 })
            .and increment_usage_metrics(
              'counts.count_total_auto_model_routing_setting_changed_to_default_on_for_instance_monthly',
              'counts.count_total_auto_model_routing_setting_changed_to_default_on_for_instance_weekly'
            )
        end

        it 'tracks an explicit value as explicit' do
          opts[:auto_model_routing_enabled] = false

          expect { service.execute }
            .to trigger_internal_events(event)
            .with(user: user, additional_properties: { label: 'instance', property: 'explicit', value: 0 })
        end

        it 'does not track when Auto was set before' do
          setting.update!(auto_model_routing_enabled: false)

          expect { service.execute }.not_to trigger_internal_events(event)
        end
      end
    end

    context 'when turning on Feature preview with duo_developer_model_routing disabled' do
      let(:opts) { { instance_level_ai_beta_features_enabled: true } }

      it 'does not set Auto' do
        stub_feature_flags(duo_developer_model_routing: false)
        setting.update!(instance_level_ai_beta_features_enabled: false)

        service.execute

        expect(setting.reload.auto_model_routing_enabled).to be_nil
      end
    end

    context 'when turning off Feature preview' do
      let(:opts) { { instance_level_ai_beta_features_enabled: false } }

      it 'keeps the stored value' do
        setting.update!(instance_level_ai_beta_features_enabled: true, auto_model_routing_enabled: true)

        service.execute

        expect(setting.reload.auto_model_routing_enabled).to be(true)
      end
    end

    context 'when updating duo_agent_platform_enabled' do
      let(:opts) { { duo_agent_platform_enabled: false } }

      before do
        setting.update!(duo_agent_platform_enabled: true)
      end

      it 'updates the setting' do
        service.execute

        expect(setting.reload.duo_agent_platform_enabled).to be false
      end

      context 'when child settings are enabled' do
        let(:child_settings) { described_class::DUO_AGENT_PLATFORM_CHILD_SETTINGS }

        before do
          child_settings.each { |child| setting.public_send(:"#{child}_availability=", true) }
          setting.save!
        end

        shared_examples 'disables all child settings' do
          it 'disables and locks all child settings' do
            service.execute
            setting.reload

            child_settings.each do |child|
              expect(setting.public_send(:"#{child}_enabled")).to be(false), "expected #{child}_enabled to be false"
              expect(setting.public_send(:"lock_#{child}_enabled")).to be(true), "expected lock_#{child}_enabled to be true"
            end
          end

          it 'cascades the disabled child settings downstream' do
            expect(AppConfig::CascadeDuoSettingsWorker).to receive(:perform_async).with(
              hash_including(
                'duo_remote_flows_enabled' => false,
                'duo_foundational_flows_enabled' => false,
                'duo_scheduled_triggers_enabled' => false,
                'duo_custom_agents_enabled' => false,
                'duo_custom_flows_enabled' => false,
                'duo_external_agents_enabled' => false
              )
            )

            service.execute
          end
        end

        it_behaves_like 'disables all child settings'

        context 'when duo_agent_platform_enabled is passed as a string' do
          let(:opts) { { duo_agent_platform_enabled: 'false' } }

          it_behaves_like 'disables all child settings'
        end

        context 'when conflicting child params are passed' do
          let(:opts) do
            {
              duo_agent_platform_enabled: false,
              duo_custom_agents_enabled: true,
              lock_duo_custom_agents_enabled: false,
              duo_custom_flows_availability: true
            }
          end

          it_behaves_like 'disables all child settings'
        end

        context 'when duo_agent_platform_enabled is set to true' do
          let(:opts) { { duo_agent_platform_enabled: true } }

          it 'does not change child settings' do
            service.execute
            setting.reload

            child_settings.each do |child|
              expect(setting.public_send(:"#{child}_enabled")).to be(true)
            end
          end
        end

        context 'when duo_agent_platform_enabled is not passed' do
          let(:opts) { { home_page_url: 'http://foo.bar' } }

          it 'does not change child settings' do
            service.execute
            setting.reload

            child_settings.each do |child|
              expect(setting.public_send(:"#{child}_enabled")).to be(true)
            end
          end
        end
      end
    end

    context 'when updating auto_duo_code_review_enabled' do
      let(:params) { { auto_duo_code_review_enabled: true } }
      let(:service) { described_class.new(setting, user, params) }

      context 'when setting is not available' do
        let(:params) do
          { auto_duo_code_review_enabled: true, auto_duo_code_review_on_push_enabled: false }
        end

        before do
          allow(::Gitlab::Duo::CodeReview).to receive(:automatic_review_available?).with(setting).and_return(false)
        end

        it 'filters out both parameters' do
          expect { service.execute }
            .to not_change { setting.reload.auto_duo_code_review_enabled }
            .and not_change { setting.reload.auto_duo_code_review_on_push_enabled }
        end
      end

      context 'when setting is available' do
        before do
          setting.update!(auto_duo_code_review_enabled: false)
          allow(::Gitlab::Duo::CodeReview).to receive(:automatic_review_available?).with(setting).and_return(true)
        end

        it_behaves_like 'when updating duo settings', :auto_duo_code_review_enabled, true
      end
    end

    context 'when updating the Duo Code Review level settings' do
      let(:params) { { duo_code_review_depth_allowed: true, duo_code_review_default_depth: 'standard' } }
      let(:service) { described_class.new(setting, user, params) }

      before do
        allow(::Gitlab::Duo::CodeReview).to receive(:level_settings_available?).with(setting).and_return(available)
      end

      context 'when the settings are available' do
        let(:available) { true }

        it 'updates the settings' do
          service.execute

          expect(setting.reload.duo_code_review_default_depth).to eq('standard')
        end

        it 'writes the changed default level to groups and projects' do
          expect(::AppConfig::CascadeDuoSettingsWorker).to receive(:perform_async)
            .with(hash_including('duo_code_review_default_depth' => 'standard'))

          service.execute
        end

        it 'tracks the new default level' do
          expect { service.execute }
            .to trigger_internal_events('duo_code_review_default_level_changed')
            .with(user: user, additional_properties: { label: 'standard', property: 'instance' })
        end

        it 'does not track when the default level is unchanged' do
          setting.update!(duo_code_review_depth_allowed: true, duo_code_review_default_depth: 'standard')

          expect { service.execute }.not_to trigger_internal_events('duo_code_review_default_level_changed')
        end
      end

      context 'when the settings are not available' do
        let(:available) { false }

        it 'filters out the parameters' do
          expect { service.execute }.not_to change { setting.reload.duo_code_review_default_depth }
        end
      end
    end

    context 'when updating built_in_project_templates_enabled' do
      let(:params) { { built_in_project_templates_enabled: false } }
      let(:service) { described_class.new(setting, user, params) }

      before do
        setting.update!(built_in_project_templates_enabled: true)
      end

      it 'triggers the CascadeBuiltInProjectTemplatesEnabledWorker with the new value' do
        expect(AppConfig::CascadeBuiltInProjectTemplatesEnabledWorker).to receive(:perform_async).with(false)

        service.execute
      end

      it 'updates the setting' do
        result = service.execute

        expect(result).to be_truthy
        expect(setting.reload.built_in_project_templates_enabled).to be(false)
      end

      context 'when the setting has not changed' do
        let(:params) { { built_in_project_templates_enabled: true } }

        it 'does not trigger the worker' do
          expect(AppConfig::CascadeBuiltInProjectTemplatesEnabledWorker).not_to receive(:perform_async)

          service.execute
        end
      end
    end

    context 'when updating foundational_agents_default_enabled' do
      let(:opts) { { foundational_agents_default_enabled: false } }
      let(:change_field) { 'foundational_agents_default_enabled' }
      let(:change_from) { true }
      let(:change_to) { false }

      def stored_default
        ::Ai::Setting.for_organization(default_organization).foundational_agents_default_enabled
      end

      before do
        stub_licensed_features(extended_audit_events: true, admin_audit_log: true)
      end

      it 'saves the value on the AI settings of the default organization', :aggregate_failures do
        expect(service.execute).to be(true)

        expect(stored_default).to be(false)
      end

      it_behaves_like 'application_setting_audit_events_from_to'

      it 'audits the change as an AI setting change', :aggregate_failures do
        service.execute

        event = AuditEventReader.last
        expect(event.event_name).to eq('ai_setting_updated')
        expect(event.details[:custom_message]).to eq('Changed foundational_agents_default_enabled from true to false')
      end

      context 'when the value does not change' do
        let(:opts) { { foundational_agents_default_enabled: true } }

        it 'does not log an event' do
          expect { service.execute }.to not_change { AuditEventReader.count }
        end
      end

      context 'when the application setting is not saved' do
        let(:opts) { { foundational_agents_default_enabled: false, repository_size_limit: '-100' } }

        it 'does not save the value and does not log an event', :aggregate_failures do
          expect { service.execute }.to not_change { AuditEventReader.count }

          expect(stored_default).to be(true)
        end
      end

      context 'when the AI settings record is not valid' do
        let(:opts) { { foundational_agents_default_enabled: false, home_page_url: 'http://foo.bar' } }

        before do
          ::Ai::Setting.for_organization(default_organization).update_column(:feature_settings, { unknown: true })
        end

        it 'adds an error, saves nothing and does not log an event', :aggregate_failures do
          expect { expect(service.execute).to be(false) }.to not_change { AuditEventReader.count }

          expect(setting.errors[:foundational_agents_default_enabled])
            .to contain_exactly('Feature settings must be a valid json schema')
          expect(stored_default).to be(true)
          expect(setting.reload.home_page_url).not_to eq('http://foo.bar')
        end
      end
    end

    context 'when updating a setting in the feature settings of the AI settings' do
      def stored_value(name)
        ::Ai::Setting.for_organization(default_organization).public_send(name)
      end

      def ai_setting_audit_messages
        AuditEventReader.where(event_name: 'ai_setting_updated').map { |event| event.details[:custom_message] }
      end

      before do
        stub_licensed_features(extended_audit_events: true, admin_audit_log: true)
      end

      where(name: %i[
        duo_agent_platform_enabled duo_cli_enabled ai_audit_events_streaming_enabled
        duo_token_usage_tracking_enabled duo_workflow_file_attachments_enabled
      ])

      with_them do
        let!(:previous_value) { stored_value(name) }
        let(:opts) { { name => !previous_value } }

        it 'saves the value and audits the change as an AI setting change', :aggregate_failures do
          expect(service.execute).to be(true)

          expect(stored_value(name)).to be(!previous_value)
          expect(ai_setting_audit_messages)
            .to contain_exactly(a_string_starting_with('Changed feature_settings from'))
        end

        context 'when the application setting is not saved' do
          let(:opts) { { name => !previous_value, repository_size_limit: '-100' } }

          it 'does not save the value and does not log an event', :aggregate_failures do
            expect { service.execute }.to not_change { AuditEventReader.count }

            expect(stored_value(name)).to be(previous_value)
          end
        end
      end

      context 'when user is nil' do
        let(:user) { nil }
        let(:opts) { { duo_cli_enabled: false } }

        it 'saves the value and does not log an event', :aggregate_failures do
          expect { service.execute }.to not_change { AuditEventReader.count }

          expect(stored_value(:duo_cli_enabled)).to be(false)
        end
      end

      context 'when the AI settings record is not valid' do
        let(:opts) { { duo_cli_enabled: false, duo_token_usage_tracking_enabled: false } }

        before do
          ::Ai::Setting.for_organization(default_organization).update_column(:feature_settings, { unknown: true })
        end

        it 'adds an error for each setting, saves nothing and does not log an event', :aggregate_failures do
          expect { expect(service.execute).to be(false) }.to not_change { AuditEventReader.count }

          expect(setting.errors[:duo_cli_enabled]).to contain_exactly('Feature settings must be a valid json schema')
          expect(setting.errors[:duo_token_usage_tracking_enabled])
            .to contain_exactly('Feature settings must be a valid json schema')
          expect(::Ai::Setting.for_organization(default_organization).feature_settings).to eq('unknown' => true)
        end
      end
    end

    context 'when updating foundational agents statuses' do
      include_context 'with mocked Foundational Chat Agents'

      let(:foundational_agents_statuses) { [] }
      let(:params) { { foundational_agents_statuses: foundational_agents_statuses } }
      let(:service) { described_class.new(setting, user, params) }

      subject(:result) { service.execute }

      before do
        default_organization.update!(foundational_agents_status_records: [])
      end

      context 'when there are errors on validation' do
        let(:foundational_agents_statuses) do
          [
            { 'reference' => foundational_chat_agent_1_ref, 'enabled' => false },
            { 'reference' => invalid_agent_reference, 'enabled' => true }
          ]
        end

        it 'adds validation errors to the setting' do
          expect(result).to be false
        end
      end

      context 'when the value is not an array of hashes' do
        where(foundational_agents_statuses: [
          [''],
          [nil],
          [{ 'reference' => 'agent_1', 'enabled' => false }, 'agent_2'],
          'agent_1',
          { 'reference' => 'agent_1', 'enabled' => false }
        ])

        with_them do
          before do
            create(:organization_foundational_agents_status, organization: default_organization,
              reference: foundational_chat_agent_1_ref, enabled: true)
          end

          it 'adds an error and keeps the stored statuses', :aggregate_failures do
            expect(result).to be false

            expect(setting.errors[:foundational_agents_statuses]).to contain_exactly('must be an array of objects')
            expect(default_organization.foundational_agents_status_records.reload.pluck(:reference, :enabled))
              .to contain_exactly([foundational_chat_agent_1_ref, true])
          end
        end
      end

      context 'when the value is an empty hash' do
        let(:foundational_agents_statuses) { {} }

        before do
          create(:organization_foundational_agents_status, organization: default_organization,
            reference: foundational_chat_agent_1_ref, enabled: true)
        end

        it 'clears the stored statuses, as for an empty array', :aggregate_failures do
          expect(result).to be true

          expect(setting.errors[:foundational_agents_statuses]).to be_empty
          expect(default_organization.foundational_agents_status_records.reload).to be_empty
        end
      end

      context 'when new statuses are valid' do
        let(:foundational_agents_statuses) do
          [
            { 'reference' => foundational_chat_agent_1_ref, 'enabled' => false },
            { 'reference' => foundational_chat_agent_2_ref, 'enabled' => true }
          ]
        end

        it 'updates the setting' do
          expect(result).to be_truthy

          expect(default_organization.foundational_agents_statuses).to match_array([
            { description: "First agent", enabled: false, name: "Agent 1", reference: "agent_1" },
            { description: "Second agent", enabled: true, name: "Agent 2", reference: "agent_2" }
          ])
        end

        it 'calls FoundationalAgentStatusAuditor with instance scope' do
          expect(::Ai::FoundationalAgentStatusAuditor).to receive(:new).with(
            hash_including(
              current_user: user,
              scope: instance_of(::Gitlab::Audit::InstanceScope),
              previous_statuses: contain_exactly(
                hash_including(reference: foundational_chat_agent_1_ref, enabled: nil),
                hash_including(reference: foundational_chat_agent_2_ref, enabled: nil)
              ),
              new_statuses: foundational_agents_statuses,
              default_enabled: true
            )
          ).and_call_original

          result
        end
      end

      context 'when the statuses are nil, so nothing is stored' do
        let(:foundational_agents_statuses) { nil }

        it 'does not call FoundationalAgentStatusAuditor', :aggregate_failures do
          expect(::Ai::FoundationalAgentStatusAuditor).not_to receive(:new)

          expect(result).to be_truthy
        end
      end

      context 'when the request leaves agents out' do
        def status_change_messages
          AuditEventReader.where(event_name: 'foundational_agent_status_updated')
            .map { |event| event.details[:custom_message] }
        end

        before do
          stub_licensed_features(admin_audit_log: true)
        end

        it 'audits no status change', :aggregate_failures do
          expect(result).to be_truthy

          expect(status_change_messages).to be_empty
        end

        context 'when the request sends one agent' do
          let(:foundational_agents_statuses) do
            [{ 'reference' => foundational_chat_agent_1_ref, 'enabled' => false }]
          end

          it 'audits only that agent' do
            result

            expect(status_change_messages).to contain_exactly(
              "Changed foundational agent 'agent_1' status from true to false"
            )
          end
        end

        context 'when the request sends the default without a change', :request_store do
          let(:params) { { foundational_agents_statuses: [], foundational_agents_default_enabled: true } }

          it 'audits no status change', :aggregate_failures do
            expect(result).to be_truthy

            expect(status_change_messages).to be_empty
          end
        end

        context 'when the same request changes the default', :request_store do
          let(:params) { { foundational_agents_statuses: [], foundational_agents_default_enabled: false } }

          it 'audits each agent with the default before and after the save' do
            result

            expect(status_change_messages).to contain_exactly(
              "Changed foundational agent 'agent_1' status from true to false",
              "Changed foundational agent 'agent_2' status from true to false"
            )
          end
        end

        context 'when the default is NULL before or after the save', :request_store do
          using RSpec::Parameterized::TableSyntax

          where(:stored_default, :sent_default, :change) do
            nil  | true | 'from false to true'
            true | nil  | 'from true to false'
          end

          with_them do
            let(:params) do
              { foundational_agents_statuses: [], foundational_agents_default_enabled: sent_default }
            end

            before do
              ::Ai::Setting.for_organization(default_organization)
                .update!(foundational_agents_default_enabled: stored_default)
            end

            it 'audits the NULL default as off' do
              result

              expect(status_change_messages).to contain_exactly(
                "Changed foundational agent 'agent_1' status #{change}",
                "Changed foundational agent 'agent_2' status #{change}"
              )
            end
          end
        end
      end

      context 'when there are validation errors' do
        let(:foundational_agents_statuses) do
          [{ 'reference' => invalid_agent_reference, 'enabled' => true }]
        end

        it 'does not call FoundationalAgentStatusAuditor' do
          expect(::Ai::FoundationalAgentStatusAuditor).not_to receive(:new)

          result
        end
      end

      context 'when an Ultimate-only agent has a stored status' do
        let(:ultimate_only_agent) do
          { id: 99, reference: 'ultimate_agent', version: 'v1', name: 'Ultimate Agent',
            description: 'Ultimate only', ultimate_only: true }
        end

        let(:mocked_foundational_chat_agents) do
          [foundational_duo_chat_agent, foundational_chat_agent_1, ultimate_only_agent]
        end

        let(:ai_features) { false }

        def stored_statuses
          default_organization.reset.foundational_agents_statuses
            .to_h { |status| status.values_at(:reference, :enabled) }
        end

        before do
          stub_licensed_features(ai_features: ai_features)
          default_organization.update!(
            foundational_agents_statuses: [
              { reference: foundational_chat_agent_1_ref, enabled: false },
              { reference: 'ultimate_agent', enabled: false }
            ]
          )
        end

        context 'when the instance has no Ultimate license, so the settings page does not list the agent' do
          it 'keeps the status of the agent and resets the listed agent that the request leaves out',
            :aggregate_failures do
            expect(result).to be_truthy

            expect(stored_statuses).to eq(foundational_chat_agent_1_ref => nil, 'ultimate_agent' => false)
          end

          it 'passes the kept status to FoundationalAgentStatusAuditor' do
            expect(::Ai::FoundationalAgentStatusAuditor).to receive(:new).with(
              hash_including(new_statuses: [{ reference: 'ultimate_agent', enabled: false }])
            ).and_call_original

            result
          end

          context 'when the request sends a status for the agent' do
            let(:foundational_agents_statuses) { [{ 'reference' => 'ultimate_agent', 'enabled' => true }] }

            it 'stores the status from the request', :aggregate_failures do
              expect(result).to be_truthy

              expect(stored_statuses).to eq(foundational_chat_agent_1_ref => nil, 'ultimate_agent' => true)
            end
          end

          context 'when the request sends the agent without a status' do
            let(:foundational_agents_statuses) { [{ 'reference' => 'ultimate_agent', 'enabled' => nil }] }

            it 'resets the agent', :aggregate_failures do
              expect(result).to be_truthy

              expect(stored_statuses).to eq(foundational_chat_agent_1_ref => nil, 'ultimate_agent' => nil)
            end
          end

          context 'when the request sends an empty hash' do
            let(:foundational_agents_statuses) { {} }

            it 'keeps the status of the agent, as for an empty array', :aggregate_failures do
              expect(result).to be_truthy

              expect(stored_statuses).to eq(foundational_chat_agent_1_ref => nil, 'ultimate_agent' => false)
            end
          end
        end

        context 'when the instance has an Ultimate license, so the settings page lists the agent' do
          let(:ai_features) { true }

          it 'resets the agent that the request leaves out', :aggregate_failures do
            expect(result).to be_truthy

            expect(stored_statuses).to eq(foundational_chat_agent_1_ref => nil, 'ultimate_agent' => nil)
          end
        end
      end
    end

    context 'when updating duo namespace access rules' do
      let_it_be(:namespace_a) { create(:group) }
      let_it_be(:namespace_b) { create(:group) }

      let(:duo_namespace_access_rules) do
        [
          { through_namespace: { id: namespace_a.id }, features: %w[duo_classic duo_agent_platform] },
          { through_namespace: { id: namespace_b.id }, features: %w[duo_agent_platform] }
        ]
      end

      let(:params) { { duo_namespace_access_rules: duo_namespace_access_rules } }
      let(:service) { described_class.new(setting, user, params) }

      subject(:result) { service.execute }

      context 'when rules are valid' do
        it 'creates instance accessible entity rules' do
          expect { result }.to change { Ai::FeatureAccessRule.count }.by(3)
        end

        it 'creates rules with correct attributes' do
          result

          expect(namespace_a.accessible_ai_features_on_instance.pluck(:accessible_entity)).to match_array(%w[
            duo_classic duo_agent_platform
          ])
          expect(namespace_b.accessible_ai_features_on_instance.pluck(:accessible_entity)).to match_array(%w[duo_agent_platform])
        end

        it 'deletes existing entity rules and creates new ones' do
          create(:ai_instance_accessible_entity_rules, through_namespace: namespace_a)

          expect { result }.to change { Ai::FeatureAccessRule.count }.from(1).to(3)
        end

        context 'when features is empty' do
          let(:duo_namespace_access_rules) do
            [
              { through_namespace: { id: namespace_a.id }, features: [] }
            ]
          end

          it 'deletes existing entity rules and does not create new ones' do
            create(:ai_instance_accessible_entity_rules, through_namespace_id: namespace_a.id)

            expect { result }.to change { Ai::FeatureAccessRule.count }.from(1).to(0)
          end
        end

        context 'when clearing all rules' do
          let(:duo_namespace_access_rules) { [] }

          it 'audits the cleared rules' do
            create(:ai_instance_accessible_entity_rules, through_namespace_id: namespace_a.id)

            expect(::Ai::FeatureAccessRuleAuditor).to receive(:new).with(
              current_user: user,
              rules: duo_namespace_access_rules,
              scope: be_an_instance_of(::Gitlab::Audit::InstanceScope)
            ).and_call_original

            expect { result }.to change { Ai::FeatureAccessRule.count }.from(1).to(0)
          end
        end

        it 'audits the updated rules' do
          expect(::Ai::FeatureAccessRuleAuditor).to receive(:new).with(
            current_user: user,
            rules: duo_namespace_access_rules,
            scope: be_an_instance_of(::Gitlab::Audit::InstanceScope)
          ).and_call_original

          result
        end

        context 'when a rule is on a subgroup' do
          let_it_be(:subgroup) { create(:group, parent: namespace_a) }

          let(:duo_namespace_access_rules) do
            [{ through_namespace: { id: subgroup.id }, features: %w[duo_classic] }]
          end

          it 'audits the subgroup id', :aggregate_failures do
            allow(::Gitlab::Audit::Auditor).to receive(:audit).and_call_original
            expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
              hash_including(
                name: 'feature_access_rules_updated',
                message: "Updated feature access rules Group id: #{subgroup.id}, features: [\"duo_classic\"]"
              )
            ).and_call_original

            expect(result).to be true
            expect(Ai::FeatureAccessRule.pluck(:through_namespace_id)).to contain_exactly(subgroup.id)
          end
        end
      end

      context 'when rules are invalid' do
        let(:duo_namespace_access_rules) do
          [
            { through_namespace: { id: namespace_a.id }, features: %w[invalid_entity] }
          ]
        end

        it 'adds errors to the setting' do
          expect(result).to be false
          expect(Ai::FeatureAccessRule.count).to eq(0)
        end

        it 'does not audit the event' do
          expect(::Ai::FeatureAccessRuleAuditor).not_to receive(:new)

          result
        end
      end
    end

    context 'when default_project_deletion_protection changes', feature_category: :groups_and_projects do
      subject(:execute) { described_class.new(setting, user, { default_project_deletion_protection: }).execute }

      context 'when enabled' do
        let(:default_project_deletion_protection) { true }

        before do
          setting.update!(default_project_deletion_protection: false)
        end

        it 'tracks the event with label "true"' do
          expect { execute }
            .to trigger_internal_events('toggle_deletion_protection_on_admin_area')
            .with(user: user, additional_properties: { label: 'true' })
            .and increment_usage_metrics('counts.count_total_deletion_protection_enabled_on_admin_area')
        end
      end

      context 'when disabled' do
        let(:default_project_deletion_protection) { false }

        before do
          setting.update!(default_project_deletion_protection: true)
        end

        it 'tracks the event with label "false"' do
          expect { execute }
            .to trigger_internal_events('toggle_deletion_protection_on_admin_area')
            .with(user: user, additional_properties: { label: 'false' })
            .and increment_usage_metrics('counts.count_total_deletion_protection_disabled_on_admin_area')
        end
      end

      context 'when not changed' do
        let(:default_project_deletion_protection) { true }

        before do
          setting.update!(default_project_deletion_protection: true)
        end

        it 'does not track the event' do
          expect { execute }
            .not_to trigger_internal_events('toggle_deletion_protection_on_admin_area')
        end
      end
    end
  end

  describe 'AI_SETTING_PARAMS' do
    it 'lists every AI setting that the application setting has a setter for' do
      settings_with_setter = ::Ai::Setting.attribute_names.select do |name|
        ApplicationSetting.method_defined?(:"#{name}=") && ApplicationSetting.attribute_names.exclude?(name)
      end

      expect(described_class::AI_SETTING_PARAMS.map(&:to_s)).to match_array(settings_with_setter)
    end
  end
end
