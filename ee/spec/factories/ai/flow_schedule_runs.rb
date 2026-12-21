# frozen_string_literal: true

FactoryBot.define do
  factory :ai_flow_schedule_run, class: '::Ai::FlowScheduleRun' do
    flow_trigger factory: [:ai_flow_trigger, :autonomous]
    project { flow_trigger.project }
    reason { :flow_execution_disabled }
  end
end
