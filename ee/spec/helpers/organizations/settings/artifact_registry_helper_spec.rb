# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::Settings::ArtifactRegistryHelper, feature_category: :artifact_registry do
  using RSpec::Parameterized::TableSyntax

  let(:organization) { build_stubbed(:organization) }
  let(:user) { build_stubbed(:user) }

  before do
    allow(helper).to receive(:current_user).and_return(user)
  end

  describe '#artifact_registry_settings_app_data' do
    subject(:app_data) do
      Gitlab::Json::SafeParser.parse(helper.artifact_registry_settings_app_data(organization))
    end

    before do
      stub_config(artifact_central: { api_url: 'https://artifact-registry.example.com' })
    end

    it 'carries the organization global ID, the client base URL, whether GitLab.com subscriptions apply, ' \
      'whether the user can renew, the renew URL, the support URL, and the lapse docs URL, and no other key' do
      expect(app_data).to eq(
        'organization_gid' => organization.to_global_id.to_s,
        'client_base_url' => 'https://artifact-registry.example.com',
        'gitlab_com_subscriptions' => false,
        'can_renew_subscription' => false,
        'renew_subscription_url' => Gitlab::Routing.url_helpers.subscription_portal_manage_url,
        'support_url' => 'https://support.gitlab.com',
        'lapse_docs_url' => 'https://docs.gitlab.com/artifact-central/#subscription-expiry-and-renewal'
      )
    end

    context 'when GitLab.com subscriptions are available', :saas_gitlab_com_subscriptions do
      it { expect(app_data['gitlab_com_subscriptions']).to be(true) }
    end

    describe 'whether the user can renew off GitLab.com' do
      it { expect(app_data['can_renew_subscription']).to be(false) }

      context 'when the user is an instance administrator' do
        let(:user) { build_stubbed(:admin) }

        it { expect(app_data['can_renew_subscription']).to be(true) }

        context 'with admin mode enabled', :enable_admin_mode do
          it { expect(app_data['can_renew_subscription']).to be(true) }
        end
      end
    end

    describe 'whether billing edit access allows renewal, and where renewing goes' do
      let(:billing_group) { build_stubbed(:group) }
      let(:mapping) { instance_double(::ArtifactRegistry::NamespaceMapping, registry: registry) }
      let(:registry) do
        ::ArtifactRegistry::NamespaceMapping::Registry.new(
          slug: 'acme', status: 'limit_blocked', billing_entity_type: 'top_level_group',
          billing_entity_id: billing_group.id
        )
      end

      before do
        allow(helper).to receive(:current_user).and_return(user)
        allow(organization).to receive(:artifact_registry_namespace_mapping).and_return(mapping)
        allow(::Group).to receive(:find_by_id).with(billing_group.id).and_return(billing_group)
        allow(helper).to receive(:can?).with(user, :edit_billing, billing_group).and_return(true)
      end

      context 'when GitLab.com subscriptions are available', :saas_gitlab_com_subscriptions do
        it 'reads the billing group from the resolved registry', :aggregate_failures do
          expect(app_data['can_renew_subscription']).to be(true)
          expect(app_data['renew_subscription_url'])
            .to eq(Gitlab::Routing.url_helpers.subscription_portal_renew_subscription_url(billing_group.id))
        end

        context 'when the organization has no mapping' do
          let(:mapping) { nil }

          it 'refuses renewal and links the subscriptions page', :aggregate_failures do
            expect(app_data['can_renew_subscription']).to be(false)
            expect(app_data['renew_subscription_url']).to eq(Gitlab::Routing.url_helpers.subscription_portal_manage_url)
          end
        end

        context 'when the user cannot edit billing' do
          before do
            allow(helper).to receive(:can?).with(user, :edit_billing, billing_group).and_return(false)
          end

          it { expect(app_data['can_renew_subscription']).to be(false) }
        end
      end

      context 'when GitLab.com subscriptions are not available' do
        it 'does not resolve the registry', :aggregate_failures do
          expect(app_data['can_renew_subscription']).to be(false)
          expect(mapping).not_to have_received(:registry)
        end
      end
    end

    context 'when the configuration names no usable credential-free origin' do
      where(:case_name, :artifact_registry_config) do
        'the instance configures no Artifact Registry' | {}
        'the value names no host'                      | { api_url: 'https://' }
        'the value embeds a credential'                | { api_url: 'https://user:pass@artifact-registry.example.com' }
      end

      with_them do
        before do
          stub_config(artifact_central: artifact_registry_config)
        end

        it 'carries a null client base URL, so the section composes no registry URL' do
          expect(app_data['client_base_url']).to be_nil
        end
      end
    end
  end
end
