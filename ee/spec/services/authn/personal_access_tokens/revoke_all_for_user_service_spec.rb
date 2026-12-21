# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Authn::PersonalAccessTokens::RevokeAllForUserService, feature_category: :system_access do
  let_it_be(:user) { create(:user) }
  let_it_be(:owner) { create(:user) }

  subject(:service) { described_class.new(user, current_user: owner) }

  before do
    stub_const("#{described_class}::BATCH_REST", 0)
  end

  describe '#execute' do
    it 'revokes the tokens of a service account and leaves them when a human is revoked', :aggregate_failures do
      service_account = create(:user, :service_account)
      service_account_token = create(:personal_access_token, user: service_account)

      service.execute
      expect(service_account_token.reload).not_to be_revoked

      described_class.new(service_account, current_user: owner).execute
      expect(service_account_token.reload).to be_revoked
    end

    it 'revokes the token of a workspace and keeps the workspace', :aggregate_failures do
      workspace = create(:workspace, user: user, personal_access_token: create(:personal_access_token, user: user))

      expect { service.execute }.not_to change { RemoteDevelopment::Workspace.count }
      expect(workspace.personal_access_token.reload).to be_revoked
    end

    it 'records no audit event, where revoking one token records one', :aggregate_failures do
      stub_licensed_features(audit_events: true, extended_audit_events: true)
      single_token = create(:personal_access_token, user: user)
      create(:personal_access_token, user: user)

      expect { PersonalAccessTokens::RevokeService.new(user, token: single_token).execute }
        .to change { AuditEvents::UserAuditEvent.count }.by(1)
      expect { service.execute }.not_to change { AuditEvents::UserAuditEvent.count }
    end

    context 'when personal access tokens are disabled on the instance' do
      before do
        stub_licensed_features(disable_personal_access_tokens: true)
        stub_application_setting(disable_personal_access_tokens: true)
      end

      it 'still revokes the token rows', :aggregate_failures do
        token = create(:personal_access_token, user: user)

        expect(PersonalAccessToken.find_by_token(token.token)).to be_nil
        expect(service.execute.payload).to eq(revoked_count: 1, failed_count: 0)
        expect(token.reload).to be_revoked
      end
    end
  end
end
