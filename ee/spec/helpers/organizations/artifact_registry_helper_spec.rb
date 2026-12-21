# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::ArtifactRegistryHelper, :enable_admin_mode, feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  # The helper reads the organization's global ID and its path for the route, and writes
  # nothing, so it needs no persisted record.
  let(:organization) { build_stubbed(:organization) }
  let(:slug) { 'resolved-handle' }
  # An admin reads organization users, so they see the Organization access path without IAM.
  let(:user) { build_stubbed(:admin) }

  before do
    allow(helper).to receive(:current_user).and_return(user)
  end

  describe '#artifact_registry_repositories_app_data' do
    subject(:app_data) do
      Gitlab::Json::SafeParser.parse(
        helper.artifact_registry_repositories_app_data(organization, slug, registry_status: 'limit_blocked',
          registry: registry)
      )
    end

    let(:billing_group) { build_stubbed(:group) }
    let(:billing_entity_type) { 'top_level_group' }
    let(:billing_entity_id) { billing_group.id }
    let(:registry) do
      ::ArtifactRegistry::NamespaceMapping::Registry.new(
        slug: slug, status: 'limit_blocked', billing_entity_type: billing_entity_type,
        billing_entity_id: billing_entity_id
      )
    end

    it 'carries the organization global ID, the slug, the SPA base path, the client base URL, the ' \
      'Organization access path, the registry status, whether GitLab.com subscriptions apply, whether the ' \
      'user can renew, the renew URL, the support URL, and the lapse docs URL' do
      stub_config(artifact_central: { api_url: 'https://artifact-registry.example.com' })

      expect(app_data).to eq(
        'organization_gid' => organization.to_global_id.to_s,
        'slug' => slug,
        'base_path' => helper.artifact_registry_repositories_organization_path(organization, slug),
        'client_base_url' => 'https://artifact-registry.example.com',
        'organization_access_path' => helper.artifact_registry_access_organization_path(organization),
        'registry_status' => 'limit_blocked',
        'gitlab_com_subscriptions' => false,
        'can_renew_subscription' => true,
        'renew_subscription_url' => Gitlab::Routing.url_helpers.subscription_portal_manage_url,
        'support_url' => 'https://support.gitlab.com',
        'lapse_docs_url' => 'https://docs.gitlab.com/artifact-central/#subscription-expiry-and-renewal'
      )
    end

    context 'when GitLab.com subscriptions are available', :saas_gitlab_com_subscriptions do
      it { expect(app_data['gitlab_com_subscriptions']).to be(true) }
    end

    describe 'whether the user can renew off GitLab.com', :do_not_mock_admin_mode do
      context 'when the user is an instance administrator' do
        it { expect(app_data['can_renew_subscription']).to be(true) }

        context 'with admin mode enabled', :enable_admin_mode, do_not_mock_admin_mode: false do
          it { expect(app_data['can_renew_subscription']).to be(true) }
        end
      end

      context 'when the user is not an instance administrator' do
        let(:user) { build_stubbed(:user) }

        before do
          allow(::ArtifactRegistry::AccessManagerCheckService).to receive(:cached_execute).and_return(false)
        end

        it { expect(app_data['can_renew_subscription']).to be(false) }
      end
    end

    describe 'whether billing edit access allows renewal, and where renewing goes', :saas_gitlab_com_subscriptions do
      let(:user) { build_stubbed(:user) }
      let(:subgroup) { build_stubbed(:group, parent: billing_group) }
      let(:can_edit_billing) { true }
      let(:group_renew_url) { Gitlab::Routing.url_helpers.subscription_portal_renew_subscription_url(billing_group.id) }
      let(:manage_url) { Gitlab::Routing.url_helpers.subscription_portal_manage_url }

      before do
        allow(::ArtifactRegistry::AccessManagerCheckService).to receive(:cached_execute).and_return(false)
        allow(::Group).to receive(:find_by_id).and_call_original
        allow(::Group).to receive(:find_by_id).with(billing_group.id).and_return(billing_group)
        allow(::Group).to receive(:find_by_id).with(subgroup.id).and_return(subgroup)
        allow(helper).to receive(:can?).and_call_original
        allow(helper).to receive(:can?).with(user, :edit_billing, billing_group).and_return(can_edit_billing)
      end

      context 'when the user can edit billing for the group that pays for the registry' do
        it 'allows renewal and links the renewal of that group', :aggregate_failures do
          expect(app_data['can_renew_subscription']).to be(true)
          expect(app_data['renew_subscription_url']).to eq(group_renew_url)
        end

        context 'when GitLab.com subscriptions are not available' do
          before do
            stub_saas_features(gitlab_com_subscriptions: false)
          end

          it 'refuses renewal and links the subscriptions page', :aggregate_failures do
            expect(app_data['can_renew_subscription']).to be(false)
            expect(app_data['renew_subscription_url']).to eq(manage_url)
          end
        end
      end

      context 'when the user cannot edit billing for the group that pays for the registry' do
        let(:can_edit_billing) { false }

        it 'refuses renewal and links the subscriptions page, not the group renewal', :aggregate_failures do
          expect(app_data['can_renew_subscription']).to be(false)
          expect(app_data['renew_subscription_url']).to eq(manage_url)
        end

        context 'when the user is an instance administrator' do
          let(:user) { build_stubbed(:admin) }

          it { expect(app_data['can_renew_subscription']).to be(false) }
        end
      end

      context 'when the registry does not name a usable billing group' do
        where(:case_name, :billing_entity_type, :billing_entity_id) do
          'the billing group is a subgroup'             | 'top_level_group' | ref(:subgroup_id)
          'the billing group does not exist'            | 'top_level_group' | ref(:missing_id)
          'the billing entity is not a top-level group' | 'organization'    | ref(:billing_group_id)
          'the billing entity ID is missing'            | 'top_level_group' | nil
        end

        let(:subgroup_id) { subgroup.id }
        let(:missing_id) { non_existing_record_id }
        let(:billing_group_id) { billing_group.id }

        with_them do
          it 'refuses renewal and links the subscriptions page', :aggregate_failures do
            expect(app_data['can_renew_subscription']).to be(false)
            expect(app_data['renew_subscription_url']).to eq(manage_url)
          end
        end
      end

      context 'when the registry is unreachable' do
        let(:registry) do
          ::ArtifactRegistry::NamespaceMapping::ResolutionFailure.new(
            error_class: 'ArtifactRegistry::Client::UnavailableError', status: 503
          )
        end

        it 'refuses renewal and links the subscriptions page', :aggregate_failures do
          expect(app_data['can_renew_subscription']).to be(false)
          expect(app_data['renew_subscription_url']).to eq(manage_url)
        end
      end
    end

    describe 'the Organization access path' do
      context 'when the `organization_access_ui` feature flag is disabled' do
        before do
          stub_feature_flags(organization_access_ui: false)
        end

        it { expect(app_data['organization_access_path']).to be_nil }
      end

      context 'when the `organization_access_ui` feature flag is enabled only for the user' do
        before do
          stub_feature_flags(organization_access_ui: user)
        end

        it 'carries the Organization access path' do
          expect(app_data['organization_access_path'])
            .to eq(helper.artifact_registry_access_organization_path(organization))
        end
      end

      context 'when the user cannot read organization users' do
        let(:user) { build_stubbed(:user) }

        before do
          allow(::ArtifactRegistry::AccessManagerCheckService).to receive(:cached_execute)
            .with(current_user: user, organization: organization).and_return(false)
        end

        it { expect(app_data['organization_access_path']).to be_nil }

        context 'when the user is an Artifact Admin' do
          before do
            allow(::ArtifactRegistry::AccessManagerCheckService).to receive(:cached_execute)
              .with(current_user: user, organization: organization).and_return(true)
          end

          it 'carries the Organization access path' do
            expect(app_data['organization_access_path'])
              .to eq(helper.artifact_registry_access_organization_path(organization))
          end
        end
      end
    end

    describe 'the client base URL' do
      let(:artifact_registry_config) { { api_url: api_url } }

      before do
        stub_config(artifact_central: artifact_registry_config)
      end

      context 'when no usable origin is configured' do
        where(:case_name, :api_url) do
          'the instance configures no Artifact Registry' | nil
          'the value names a scheme no client speaks'    | 'ftp://artifact-registry.example.com'
          'the value names no host'                      | 'https://'
          'the value embeds a credential'                | 'https://user:pass@artifact-registry.example.com'
        end

        with_them do
          it { expect(app_data['client_base_url']).to be_nil }
        end
      end

      # `api_url` has no production default, so the key can be absent outright. Reading it
      # must not raise on a view that renders on every repositories page.
      context 'when the api_url key is not set at all' do
        let(:artifact_registry_config) { {} }

        it { expect(app_data['client_base_url']).to be_nil }
      end
    end
  end

  describe '#artifact_registry_setup_app_data' do
    subject(:app_data) do
      Gitlab::Json::SafeParser.parse(helper.artifact_registry_setup_app_data(organization))
    end

    before do
      stub_config(artifact_central: { api_url: 'https://artifact-registry.example.com' })
    end

    it 'carries the organization path and global ID and the client base URL, and no other key' do
      expect(app_data).to eq(
        'organization_path' => organization.path,
        'organization_gid' => organization.to_global_id.to_s,
        'client_base_url' => 'https://artifact-registry.example.com'
      )
    end
  end
end
