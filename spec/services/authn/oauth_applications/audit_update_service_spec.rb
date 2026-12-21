# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::OauthApplications::AuditUpdateService, feature_category: :system_access do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group, owners: user) }

  let_it_be_with_reload(:application) do
    create(:oauth_application, :group_owned, owner: group, name: 'Original', scopes: 'api read_user',
      redirect_uri: 'https://example.com/callback', confidential: true)
  end

  let(:attributes) { { name: 'Renamed' } }

  subject(:audit) do
    service = described_class.new(application, current_user: user)
    application.update!(attributes)
    service.execute
  end

  it 'audits the changed attributes on the owning group' do
    expect(::Gitlab::Audit::Auditor).to receive(:audit).with(
      name: 'oauth_application_updated',
      author: user,
      scope: group,
      target: application,
      message: 'OAuth application updated',
      additional_details: {
        application_name: 'Renamed',
        application_id: application.id,
        scopes: %w[api read_user],
        redirect_uri: 'https://example.com/callback',
        changes: { name: { from: 'Original', to: 'Renamed' } }
      }
    )

    audit
  end

  context 'when several attributes change' do
    let(:attributes) do
      { redirect_uri: "https://example.com/callback\nhttps://example.com/other", scopes: 'granular',
        confidential: false, device_code_enabled: true }
    end

    it 'lists each change with its previous and its new value' do
      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(hash_including(
        additional_details: hash_including(changes: {
          redirect_uri: {
            from: 'https://example.com/callback', to: "https://example.com/callback\nhttps://example.com/other"
          },
          scopes: { from: %w[api read_user], to: %w[granular] },
          confidential: { from: true, to: false },
          device_code_enabled: { from: false, to: true }
        })
      ))

      audit
    end
  end

  context 'when the secret changes as well' do
    it 'leaves out the secret', :aggregate_failures do
      expect(::Gitlab::Audit::Auditor).to receive(:audit) do |context|
        expect(context[:additional_details][:changes].keys).to eq([:name])
        expect(context[:additional_details].to_s).not_to include(application.plaintext_secret)
      end

      service = described_class.new(application, current_user: user)
      application.renew_secret
      application.update!(attributes)
      service.execute
    end
  end

  context 'when nothing changes' do
    let(:attributes) { { name: 'Original' } }

    it 'does not audit' do
      expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

      audit
    end
  end

  context 'when only the order of the scopes changes' do
    let(:attributes) { { scopes: 'read_user api' } }

    it 'does not audit' do
      expect(::Gitlab::Audit::Auditor).not_to receive(:audit)

      audit
    end
  end

  context 'with an instance application' do
    let_it_be(:user) { create(:admin) }
    let_it_be_with_reload(:application) { create(:oauth_application, :without_owner, name: 'Original') }

    let(:attributes) { { name: 'Renamed', trusted: true } }

    it 'audits on the acting user' do
      expect(::Gitlab::Audit::Auditor).to receive(:audit).with(hash_including(
        scope: user,
        additional_details: hash_including(changes: {
          name: { from: 'Original', to: 'Renamed' },
          trusted: { from: false, to: true }
        })
      ))

      audit
    end
  end
end
