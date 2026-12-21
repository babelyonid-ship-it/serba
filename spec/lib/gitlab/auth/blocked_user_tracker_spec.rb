# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Auth::BlockedUserTracker, feature_category: :system_access do
  describe '#log_blocked_user_activity!' do
    let(:auth) do
      instance_double(Warden::Proxy, request: instance_double(ActionDispatch::Request, ip: '127.0.0.1'))
    end

    context 'when user is not blocked' do
      it 'does not log blocked user activity' do
        expect_any_instance_of(SystemHooksService)
          .not_to receive(:execute_hooks_for)
        expect(Gitlab::AppLogger).not_to receive(:info).with(/Failed login for blocked user/)

        user = create(:user)

        described_class.new(user, auth).log_activity!
      end
    end

    context 'when user is blocked' do
      it 'logs blocked user activity' do
        allow(Gitlab::AppLogger).to receive(:info)

        user = create(:user, :blocked)

        expect_any_instance_of(SystemHooksService)
          .to receive(:execute_hooks_for)
          .with(user, :failed_login)
        expect(Gitlab::AppLogger).to receive(:info)
          .with(/Failed login for blocked user/)

        described_class.new(user, auth).log_activity!
      end
    end
  end
end
