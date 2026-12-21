# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'gitlab:uploads:sanitize rake tasks', :silence_stdout, feature_category: :geo_replication do
  before do
    Rake.application.rake_require 'tasks/gitlab/uploads/sanitize'
  end

  describe 'remove_exif' do
    it 'runs a dry run by default' do
      expect_next_instance_of(Gitlab::Sanitizers::Exif) do |sanitizer|
        expect(sanitizer).to receive(:batch_clean).with(
          start_id: nil, stop_id: nil, dry_run: true, sleep_time: 0.3, uploader: nil, since: nil
        )
      end

      run_rake_task('gitlab:uploads:sanitize:remove_exif')
    end

    it 'passes the task arguments to the sanitizer' do
      expect_next_instance_of(Gitlab::Sanitizers::Exif) do |sanitizer|
        expect(sanitizer).to receive(:batch_clean).with(
          start_id: '1', stop_id: '5', dry_run: false, sleep_time: 0.0, uploader: 'AvatarUploader', since: '2024-01-01'
        )
      end

      run_rake_task('gitlab:uploads:sanitize:remove_exif', 1, 5, 'false', 0, 'AvatarUploader', '2024-01-01')
    end
  end
end
