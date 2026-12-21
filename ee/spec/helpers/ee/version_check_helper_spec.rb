# frozen_string_literal: true

require 'spec_helper'

RSpec.describe VersionCheckHelper, :enable_admin_mode, feature_category: :service_ping do
  include VersionCheckHelpers

  let(:user) { build_stubbed(:admin) }

  before do
    stub_application_setting(version_check_enabled: true)
    allow(helper).to receive(:current_user).and_return(user)
  end

  describe '#show_version_check?' do
    it { expect(helper.show_version_check?).to be(true) }

    context 'when the instance is GitLab Dedicated', :dedicated do
      it { expect(helper.show_version_check?).to be(false) }
    end
  end

  describe '#gitlab_version_check' do
    before do
      stub_version_check(nil)
    end

    it 'schedules a version check' do
      expect(Gitlab::Version::VersionCheckCronWorker).to receive(:perform_async)

      helper.gitlab_version_check
    end

    context 'when the instance is GitLab Dedicated', :dedicated do
      it 'returns nil without scheduling a version check', :aggregate_failures do
        expect(Gitlab::Version::VersionCheckCronWorker).not_to receive(:perform_async)

        expect(helper.gitlab_version_check).to be_nil
      end
    end
  end

  describe '#show_security_patch_upgrade_alert?' do
    before do
      stub_version_check({ 'severity' => 'danger', 'critical_vulnerability' => true })
    end

    it { expect(helper.show_security_patch_upgrade_alert?).to be(true) }

    context 'when the instance is GitLab Dedicated', :dedicated do
      it { expect(helper.show_security_patch_upgrade_alert?).to be(false) }
    end
  end
end
