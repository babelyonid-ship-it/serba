# frozen_string_literal: true

# Seeds ai_flow_schedule_runs so migrations touching the table are exercised by
# db:migrate:multi-version-upgrade. Sorts after 42_ai_flow_schedules, whose trigger it reads.
class Gitlab::Seeder::AiFlowScheduleRuns # rubocop:disable Style/ClassAndModuleChildren -- seeder convention
  def seed!
    if Ai::FlowScheduleRun.exists?
      print '.'
      return
    end

    trigger = Ai::FlowSchedule.order(:id).first&.flow_trigger
    return warn "\nSkipping ai_flow_schedule_runs seeds: no scheduled flow trigger available" unless trigger

    rows = Ai::FlowScheduleRun.reasons.values.each_with_index.map do |reason, index|
      {
        project_id: trigger.project_id,
        ai_flow_trigger_id: trigger.id,
        reason: reason,
        created_at: (index + 1).hours.ago
      }
    end

    Ai::FlowScheduleRun.insert_all(rows)
    print '.'
  end
end

Gitlab::Seeder.quiet do
  puts "\nGenerating ai_flow_schedule_runs"

  Gitlab::Seeder::AiFlowScheduleRuns.new.seed!
rescue StandardError => e
  warn "\nError seeding ai_flow_schedule_runs: #{e}"
end
