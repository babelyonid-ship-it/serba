# frozen_string_literal: true

require 'spec_helper'

RSpec.describe SystemCheck::App::HashedStorageEnabledCheck, :silence_stdout, feature_category: :source_code_management do
  subject(:check) { described_class.new }

  describe '#check?' do
    it 'fails when hashed storage is disabled' do
      stub_application_setting(hashed_storage_enabled: false)

      expect(check.check?).to be_falsey
    end

    it 'succeeds when hashed storage is enabled' do
      stub_application_setting(hashed_storage_enabled: true)

      expect(check.check?).to be_truthy
    end
  end
end
