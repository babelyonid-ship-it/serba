# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'gitlab:two_factor rake tasks', :silence_stdout, feature_category: :system_access do
  before do
    Rake.application.rake_require 'tasks/gitlab/two_factor'
  end

  describe 'rotate_key:apply' do
    it 'rotates the OTP keys using the filename and keys from ENV' do
      stub_env('filename' => 'rotation.csv', 'old_key' => 'old', 'new_key' => 'new')

      expect_next_instance_of(Gitlab::OtpKeyRotator, 'rotation.csv') do |rotator|
        expect(rotator).to receive(:rotate!).with(old_key: 'old', new_key: 'new')
      end

      run_rake_task('gitlab:two_factor:rotate_key:apply')
    end
  end
end
