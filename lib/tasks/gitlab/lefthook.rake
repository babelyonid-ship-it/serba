# frozen_string_literal: true

return if Rails.env.production?

namespace :gitlab do
  namespace :lefthook do
    desc 'GitLab | Lefthook | Run the rake checks in CHECKS after one Rails boot, and report every failure'
    task rails_checks: :environment do
      # One fork per check, because some checks patch classes, for example `Feature.enabled?`.
      runs = ENV.fetch('CHECKS', '').split.map do |check|
        log = Tempfile.new('lefthook-rails-check')
        pid = fork do
          $stdout.reopen(log)
          $stderr.reopen(log)
          $stdout.sync = $stderr.sync = true

          status = begin
            Rake::Task[check].invoke
            0
          rescue SystemExit => e
            e.status
          rescue Exception => e # rubocop:disable Lint/RescueException -- every path must reach exit!
            warn e.full_message
            1
          end

          exit!(status) # exit! skips the at_exit handlers that the fork inherits from the boot
        end

        [check, pid, log]
      end

      failed = runs.filter_map do |check, pid, log|
        success = Process.wait2(pid).last.success?
        puts "==> #{check}: #{success ? 'passed' : 'failed'}", File.read(log.path)
        log.close!
        check unless success
      end

      abort "Failed: #{failed.join(', ')}. To run one check alone: bundle exec rake <check>" if failed.any?
    end
  end
end
