# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Turn on the dependency firewall', :saas_dependency_firewall, feature_category: :dependency_firewall do
  include GraphqlHelpers

  let_it_be_with_reload(:group) { create(:group) }
  let_it_be_with_reload(:subgroup) { create(:group, parent: group) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:maintainer) { create(:user, maintainer_of: group) }
  let_it_be(:non_member) { create(:user) }

  let(:current_user) { owner }
  let(:target_group) { group }
  let(:mutation) { graphql_mutation(:dependency_firewall_enable, group_path: target_group.full_path) }
  let(:mutation_response) { graphql_mutation_response(:dependency_firewall_enable) }
  let(:sync_worker) { ::Security::DependencyFirewall::EnforcementPeriods::SyncWorker }

  subject(:post_mutation) { post_graphql_mutation(mutation, current_user: current_user) }

  before do
    stub_licensed_features(dependency_firewall: true)
  end

  def firewall_setting(namespace)
    namespace.namespace_settings.reload.dependency_firewall_enabled
  end

  shared_examples 'refusing to turn the firewall on' do
    it 'returns an access error and leaves the setting off', :aggregate_failures do
      expect(sync_worker).not_to receive(:perform_async)

      expect { post_mutation }.not_to trigger_internal_events('dependency_firewall_setting_changed')

      expect(graphql_errors.pluck('message'))
        .to contain_exactly(Gitlab::Graphql::Authorize::AuthorizeResource::RESOURCE_ACCESS_ERROR)
      expect(firewall_setting(group)).to be(false)
    end
  end

  context 'when the firewall is off' do
    it 'turns the firewall on', :aggregate_failures do
      expect { post_mutation }
        .to trigger_internal_events('dependency_firewall_setting_changed')
        .with(category: 'Groups::UpdateService', namespace: group, additional_properties: { value: 1 })

      expect(mutation_response).to include('dependencyFirewall' => { 'status' => 'ON' }, 'errors' => [])
      expect(firewall_setting(group)).to be(true)
    end

    it 'records who turned it on in the enforcement history', :sidekiq_inline do
      post_mutation

      expect(::Security::DependencyFirewallEnforcementPeriod.where(namespace_id: group.id))
        .to contain_exactly(have_attributes(state: 'enforcing', changed_by_id: owner.id, ended_at: nil))
    end
  end

  context 'when the firewall is already on' do
    before do
      group.namespace_settings.update!(dependency_firewall_enabled: true)
    end

    it 'returns the status without recording the change again', :aggregate_failures do
      expect(sync_worker).not_to receive(:perform_async)

      expect { post_mutation }.not_to trigger_internal_events('dependency_firewall_setting_changed')

      expect(mutation_response).to include('dependencyFirewall' => { 'status' => 'ON' }, 'errors' => [])
    end

    context 'when the group has an unrelated validation error' do
      before do
        group.update_column(:name, '')
      end

      it 'still returns the status without an error' do
        post_mutation

        expect(mutation_response).to include('dependencyFirewall' => { 'status' => 'ON' }, 'errors' => [])
      end
    end
  end

  context 'when the user is a Maintainer' do
    let(:current_user) { maintainer }

    it_behaves_like 'refusing to turn the firewall on'
  end

  context 'when the user is not a member' do
    let(:current_user) { non_member }

    it_behaves_like 'refusing to turn the firewall on'
  end

  context 'when the user is an administrator who is not a member' do
    let_it_be(:admin) { create(:admin) }

    subject(:post_mutation) { post_graphql_mutation(mutation) }

    before do
      sign_in(admin)
    end

    context 'when in Admin Mode', :enable_admin_mode do
      it 'turns the firewall on', :aggregate_failures do
        post_mutation

        expect(mutation_response).to include('dependencyFirewall' => { 'status' => 'ON' }, 'errors' => [])
        expect(firewall_setting(group)).to be(true)
      end
    end

    context 'when not in Admin Mode' do
      it_behaves_like 'refusing to turn the firewall on'
    end
  end

  context 'when the caller is signed out' do
    let(:current_user) { nil }

    it_behaves_like 'refusing to turn the firewall on'
  end

  context 'when the path is a subgroup' do
    let(:target_group) { subgroup }

    it_behaves_like 'refusing to turn the firewall on'

    it 'leaves the subgroup setting untouched' do
      post_mutation

      expect(firewall_setting(subgroup)).to be(false)
    end
  end

  context 'when dependency_firewall_plg_entry is disabled' do
    before do
      stub_feature_flags(dependency_firewall_plg_entry: false)
    end

    it_behaves_like 'refusing to turn the firewall on'
  end

  context 'when the dependency firewall is not licensed' do
    before do
      stub_licensed_features(dependency_firewall: false)
    end

    it_behaves_like 'refusing to turn the firewall on'
  end

  context 'when not on GitLab.com' do
    before do
      stub_saas_features(dependency_firewall: false)
    end

    it_behaves_like 'refusing to turn the firewall on'
  end

  context 'when the group cannot be saved' do
    before do
      group.update_column(:name, '')
    end

    it 'returns the validation errors and the saved status, not the unsaved one', :aggregate_failures do
      post_mutation

      expect(mutation_response['dependencyFirewall']).to eq('status' => 'OFF')
      expect(mutation_response['errors']).to include("Name can't be blank")
      expect(firewall_setting(group)).to be(false)
    end
  end

  context 'when the settings service drops the setting without update_dependency_firewall_setting' do
    before do
      stub_ability(owner, group, update_dependency_firewall_setting: false)
    end

    it 'returns an error with the firewall still off', :aggregate_failures do
      post_mutation

      expect(mutation_response).to include(
        'dependencyFirewall' => { 'status' => 'OFF' },
        'errors' => ['Dependency firewall could not be turned on.']
      )
      expect(firewall_setting(group)).to be(false)
    end
  end

  context 'with a fine-grained personal access token' do
    let(:user) { owner }
    let(:boundary_object) { group }
    let(:request) { post_graphql_mutation(mutation, token: { personal_access_token: pat }) }

    it_behaves_like 'authorizing granular token permissions for GraphQL',
      %i[enable_dependency_firewall read_dependency_firewall] do
      context 'when the token lacks the payload type permission' do
        let(:pat) do
          create(:granular_pat, user: user, boundary: boundary, permissions: ['enable_dependency_firewall'])
        end

        let(:message) { 'Dependency Firewall: Read' }

        it_behaves_like 'denying access'

        it 'leaves the setting off' do
          request

          expect(firewall_setting(group)).to be(false)
        end
      end

      context 'when the token can only read the firewall' do
        let(:pat) do
          create(:granular_pat, user: user, boundary: boundary, permissions: ['read_dependency_firewall'])
        end

        let(:message) { 'Dependency Firewall: Enable' }

        it_behaves_like 'denying access'

        it 'leaves the setting off' do
          request

          expect(firewall_setting(group)).to be(false)
        end
      end
    end
  end
end
