# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::OauthApplications::UpdateService, :aggregate_failures, feature_category: :system_access do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, owners: user) }
  let_it_be(:subgroup) { create(:group, parent: group) }
  let_it_be(:other_group) { create(:group) }

  let_it_be_with_refind(:application) do
    create(:oauth_application, :granular, owner: group, owner_type: 'Namespace', name: 'Original', scopes: 'api',
      boundary: Authz::Boundary.for(subgroup), permissions: :read_member_role)
  end

  let(:attributes) { { name: 'Renamed' } }
  let(:inputs) { nil }
  let(:params) { inputs.nil? ? attributes : attributes.merge(granular_scopes: inputs) }

  let(:user_inputs) { [{ access: 'user', permissions: %w[execute_mcp_tool] }] }

  subject(:response) { described_class.new(application, current_user: user, params: params).execute }

  def declared
    application.reload.granular_scopes.map { |scope| [scope.access, scope.namespace_id] }
  end

  context 'without granular scopes' do
    it 'updates the attributes and keeps the declared set' do
      expect(::Authz::OauthApplicationGranularScopes::DeclareService).not_to receive(:new)

      expect(response).to be_success
      expect(response.payload[:application]).to eq(application)
      expect(application.reload.name).to eq('Renamed')
      expect(application.scopes.to_a).to contain_exactly('api', 'granular')
      expect(declared).to contain_exactly(['selected_memberships', subgroup.id])
    end

    it 'updates inside an open transaction' do
      Authn::OauthApplication.transaction do
        expect { response }.to change { application.reload.name }.to('Renamed')
      end
    end

    context 'when the application has no scopes' do
      let_it_be_with_reload(:application) do
        create(:oauth_application, owner: group, owner_type: 'Namespace', name: 'Original', scopes: '')
      end

      it 'updates the attributes' do
        expect(response).to be_success
        expect(application.reload.name).to eq('Renamed')
      end

      context 'when the params carry no legacy scopes and an empty set, as the form posts them' do
        let(:attributes) { { name: 'Renamed', scopes: '' } }
        let(:inputs) { [] }

        it 'updates the attributes' do
          expect(response).to be_success
          expect(application.reload.name).to eq('Renamed')
        end
      end
    end

    context 'when the application has only the granular scope and no declared set' do
      let_it_be_with_reload(:application) do
        create(:oauth_application, owner: group, owner_type: 'Namespace', name: 'Original', scopes: 'granular')
      end

      it 'updates the attributes and keeps the granular scope' do
        expect(response).to be_success
        expect(application.reload.name).to eq('Renamed')
        expect(application.scopes.to_a).to eq(['granular'])
      end

      context 'when the params carry no legacy scopes and an empty set, as the form posts them' do
        let(:attributes) { { name: 'Renamed', scopes: '' } }
        let(:inputs) { [] }

        it 'refuses because the application would keep no scopes' do
          expect(response).to be_error.and have_attributes(reason: :blank_scopes)
          expect(application.reload.name).to eq('Original')
          expect(application.scopes.to_a).to eq(['granular'])
        end
      end
    end

    context 'when the attributes are invalid' do
      let(:attributes) { { redirect_uri: '' } }

      it 'returns the validation errors' do
        expect(response).to be_error.and have_attributes(reason: :invalid)
        expect(application.errors[:redirect_uri]).to be_present
      end
    end
  end

  context 'with legacy scopes and granular scopes' do
    let(:attributes) { { name: 'Renamed', scopes: 'read_user' } }
    let(:inputs) { user_inputs }

    it 'replaces both and keeps the application mixed' do
      expect(response).to be_success
      expect(application.reload.name).to eq('Renamed')
      expect(application.scopes.to_a).to contain_exactly('read_user', 'granular')
      expect(declared).to contain_exactly(['user', nil])
    end

    it 'returns the declaration with its warnings' do
      expect(response.payload[:declaration]).to be_success
      expect(response.payload[:declaration].payload[:warnings]).to be_empty
    end
  end

  context 'with granular scopes and no legacy scopes' do
    let(:attributes) { { scopes: '' } }
    let(:inputs) { user_inputs }

    it 'keeps only the granular scope' do
      expect(response).to be_success
      expect(application.reload.scopes.to_a).to eq(['granular'])
      expect(declared).to contain_exactly(['user', nil])
    end
  end

  context 'with granular scopes that do not grant execute_mcp_tool' do
    let(:inputs) { [{ access: 'selected_memberships', permissions: %w[read_member_role], group_ids: [subgroup.id] }] }

    it 'returns the warning of the declaration' do
      expect(response).to be_success
      expect(response.payload[:declaration].payload[:warnings])
        .to contain_exactly(a_string_including('Tokens cannot use the MCP server'))
    end
  end

  context 'with legacy scopes and no granular scopes' do
    let(:attributes) { { scopes: 'api' } }
    let(:inputs) { [] }

    it 'clears the declared set and the granular scope' do
      expect(response).to be_success
      expect(application.reload.scopes.to_a).to eq(['api'])
      expect(declared).to be_empty
    end
  end

  context 'with blank legacy scopes and no granular scopes key' do
    let_it_be_with_reload(:application) do
      create(:oauth_application, owner: group, owner_type: 'Namespace', name: 'Original', scopes: 'api')
    end

    let(:attributes) { { scopes: '' } }

    it 'refuses because the application would keep no scopes' do
      expect(response).to be_error.and have_attributes(reason: :blank_scopes)
      expect(application.reload.scopes.to_a).to eq(['api'])
    end
  end

  context 'with neither legacy scopes nor granular scopes' do
    let(:attributes) { { name: 'Renamed', scopes: '' } }
    let(:inputs) { [] }

    it 'changes nothing and keeps what was entered for the form' do
      expect(response).to be_error.and have_attributes(reason: :blank_scopes)
      expect(response.message).to eq("Scopes can't be blank")
      expect(application.name).to eq('Renamed')
      expect(application.reload.name).to eq('Original')
      expect(declared).to contain_exactly(['selected_memberships', subgroup.id])
    end

    context 'when an attribute is invalid as well' do
      let(:attributes) { { redirect_uri: '', scopes: '' } }

      it 'reports both' do
        expect(response).to be_error.and have_attributes(reason: :blank_scopes)
        expect(application.errors[:redirect_uri]).to be_present
        expect(application.errors[:base]).to contain_exactly("Scopes can't be blank")
      end
    end
  end

  context 'when only the declared set is cleared without new scopes' do
    let_it_be_with_reload(:application) do
      create(:oauth_application, :granular, owner: group, owner_type: 'Namespace', scopes: '',
        boundary: Authz::Boundary.for(subgroup), permissions: :read_member_role)
    end

    let(:attributes) { {} }
    let(:inputs) { [] }

    it 'refuses because the application would keep no scopes' do
      expect(response).to be_error.and have_attributes(reason: :blank_scopes)
      expect(declared).to contain_exactly(['selected_memberships', subgroup.id])
    end
  end

  context 'with a legacy application and an empty set' do
    let_it_be_with_reload(:application) do
      create(:oauth_application, owner: group, owner_type: 'Namespace', scopes: 'api')
    end

    let(:inputs) { [] }

    it 'updates the attributes without declaring' do
      expect(::Authz::OauthApplicationGranularScopes::DeclareService).not_to receive(:new)

      expect(response).to be_success
      expect(application.reload.name).to eq('Renamed')
    end
  end

  context 'when the declaration is refused' do
    let(:inputs) do
      [{ access: 'selected_memberships', permissions: %w[read_member_role], group_ids: [other_group.id] }]
    end

    it 'rolls back the attributes and the set and reports the reason' do
      expect(response).to be_error.and have_attributes(reason: :resource_not_allowed)
      expect(response.payload[:declaration]).to be_error
      expect(application.errors.full_messages)
        .to include('A selected group or project cannot be a boundary for this application.')
      expect(application.name).to eq('Renamed')
      expect(application.reload.name).to eq('Original')
      expect(declared).to contain_exactly(['selected_memberships', subgroup.id])
    end
  end

  context 'when the feature flag is disabled' do
    let(:inputs) { user_inputs }

    before do
      stub_feature_flags(granular_oauth_tokens: false)
    end

    it 'rolls back the attributes and reports the flag' do
      expect(response).to be_error.and have_attributes(reason: :feature_disabled)
      expect(application.reload.name).to eq('Original')
    end
  end

  context 'when the actor may not update the application' do
    let_it_be(:maintainer) { create(:user, maintainer_of: group) }

    subject(:response) { described_class.new(application, current_user: maintainer, params: params).execute }

    it 'changes nothing and reports forbidden' do
      expect(response).to be_error.and have_attributes(reason: :forbidden)
      expect(response.message).to eq('You are not allowed to update this application.')
      expect(application.reload.name).to eq('Original')
    end
  end

  context 'with the token the actor authenticated with' do
    let(:inputs) { user_inputs }
    let(:access_token) { build_stubbed(:personal_access_token, user: user) }

    subject(:response) do
      described_class.new(application, current_user: user, params: params, access_token: access_token).execute
    end

    it 'checks the declared set against the token' do
      expect(::Authz::OauthApplicationGranularScopes::DeclareService).to receive(:new)
        .with(current_user: user, application: application, inputs: user_inputs, access_token: access_token)
        .and_call_original

      expect(response).to be_success
    end
  end

  describe 'audit events' do
    def audited_events
      events = []
      allow(::Gitlab::Audit::Auditor).to receive(:audit) { |context| events << context }

      response

      events
    end

    it 'audits the changed attributes on the owning group' do
      events = audited_events

      expect(events.pluck(:name)).to eq(%w[oauth_application_updated])
      expect(events.first).to include(author: user, scope: group, target: application)
      expect(events.first[:additional_details][:changes]).to eq(name: { from: 'Original', to: 'Renamed' })
    end

    context 'when the legacy scopes and the declared set change' do
      let(:attributes) { { scopes: 'read_user' } }
      let(:inputs) { user_inputs }

      it 'audits the declared set and the scopes in separate events' do
        events = audited_events

        expect(events.pluck(:name)).to eq(%w[oauth_application_granular_scopes_updated oauth_application_updated])
        expect(events.last[:additional_details][:changes])
          .to eq(scopes: { from: %w[api granular], to: %w[granular read_user] })
      end
    end

    context 'when nothing changes' do
      let(:attributes) { { name: 'Original' } }

      it 'does not audit' do
        expect(audited_events).to be_empty
      end
    end

    context 'when the attributes are invalid' do
      let(:attributes) { { redirect_uri: '' } }

      it 'does not audit' do
        expect(audited_events).to be_empty
      end
    end

    context 'when the declaration is refused' do
      let(:inputs) do
        [{ access: 'selected_memberships', permissions: %w[read_member_role], group_ids: [other_group.id] }]
      end

      it 'does not audit' do
        expect(audited_events).to be_empty
      end
    end
  end

  context 'with an instance application' do
    let_it_be(:admin) { create(:admin) }
    let_it_be_with_reload(:application) do
      create(:oauth_application, :without_owner, name: 'Original', scopes: 'api')
    end

    let(:inputs) do
      [
        { access: 'instance', permissions: %w[create_member_role] },
        { access: 'all_memberships', permissions: %w[read_member_role] }
      ]
    end

    context 'when the actor is an admin in admin mode', :enable_admin_mode do
      subject(:response) { described_class.new(application, current_user: admin, params: params).execute }

      it 'updates the attributes and declares the instance and all memberships levels' do
        expect(response).to be_success
        expect(application.reload.name).to eq('Renamed')
        expect(declared).to contain_exactly(['instance', nil], ['all_memberships', nil])
      end
    end

    context 'when the actor is not an admin' do
      it 'changes nothing and reports forbidden' do
        expect(response).to be_error.and have_attributes(reason: :forbidden)
        expect(application.reload.name).to eq('Original')
      end
    end
  end

  context 'when called inside an open transaction with granular scopes' do
    let(:inputs) { user_inputs }

    it 'raises before writing anything' do
      expect do
        Authn::OauthApplication.transaction do
          expect { response }.to raise_error(described_class::InsideTransactionError)
        end
      end.not_to change { application.reload.name }
    end
  end
end
