# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Ci::Pipeline::Chain::Seed, feature_category: :pipeline_composition do
  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user) { create(:user, developer_of: project) }

  let(:pipeline) { build(:ci_pipeline, project: project) }
  let(:command) do
    Gitlab::Ci::Pipeline::Chain::Command.new(project: project, current_user: user, origin_ref: 'master')
  end

  let(:pipeline_execution_context) { command.pipeline_policy_context.pipeline_execution_context }
  let(:policy_message) do
    "#{described_class::TIMEOUT_MESSAGE} " \
      "Pipeline execution policies share this time limit and used #{seconds_used} seconds of it."
  end

  subject(:run_chain) do
    [
      Gitlab::Ci::Pipeline::Chain::Config::Content.new(pipeline, command),
      Gitlab::Ci::Pipeline::Chain::Config::Process.new(pipeline, command),
      Gitlab::Ci::Pipeline::Chain::EvaluateWorkflowRules.new(pipeline, command)
    ].map(&:perform!)

    described_class.new(pipeline, command).perform!
  end

  before do
    stub_ci_pipeline_yaml_file(YAML.dump(rspec: { script: 'rake' }))
    stub_feature_flags(ci_pipeline_seed_timeout_override: false)
    stub_const("#{described_class}::TIMEOUT_SECONDS", 10.seconds)

    pipeline_execution_context.add_seed_seconds_used(seconds_used)
  end

  describe '#perform!' do
    context 'when the YAML processor result is missing' do
      let(:seconds_used) { 0.0 }

      it 'raises the error without adding seed time' do
        expect { described_class.new(pipeline, command).perform! }
          .to raise_error(ArgumentError, 'missing YAML processor result')
        expect(pipeline_execution_context.seed_seconds_used).to eq(0.0)
      end
    end

    context 'when the policy pipelines used up the seed timeout' do
      let(:seconds_used) { 10.0 }

      it 'fails the pipeline before evaluating the jobs' do
        expect(pipeline).not_to receive(:ensure_ci_ref!)
        expect(Gitlab::Ci::Pipeline::Seed::Pipeline).not_to receive(:new)

        run_chain

        expect(pipeline).to be_seed_timeout
        expect(pipeline.errors.full_messages).to contain_exactly(policy_message)
        expect(command.pipeline_seed).to be_nil
      end

      it 'logs the time used by the policy pipelines' do
        expect(Gitlab::ErrorTracking).to receive(:log_exception).with(
          instance_of(Gitlab::Ci::Pipeline::Seed::Context::TimeoutError),
          a_hash_including(seed_timeout_s: 0.0, previous_seed_duration_s: 10.0, creating_policy_pipeline: false)
        )

        run_chain
      end

      context 'when ci_pipeline_shared_seed_timeout is disabled' do
        before do
          stub_feature_flags(ci_pipeline_shared_seed_timeout: false)
        end

        it 'evaluates the jobs' do
          run_chain

          expect(pipeline.errors).to be_empty
          expect(command.pipeline_seed).to be_present
        end
      end

      context 'when ci_pipeline_seed_timeout is disabled' do
        before do
          stub_feature_flags(ci_pipeline_seed_timeout: false)
        end

        it 'evaluates the jobs' do
          run_chain

          expect(pipeline.errors).to be_empty
          expect(command.pipeline_seed).to be_present
        end
      end
    end

    context 'when the project pipeline runs out of time' do
      before do
        allow_next_instance_of(Gitlab::Ci::Pipeline::Seed::Context) do |seed_context|
          allow(seed_context).to receive(:check_execution_time!)
            .and_raise(Gitlab::Ci::Pipeline::Seed::Context::TimeoutError)
        end
      end

      context 'when the policy pipelines used part of the seed timeout' do
        let(:seconds_used) { 4.0 }

        it 'says the policy pipelines share the time limit' do
          run_chain

          expect(pipeline).to be_seed_timeout
          expect(pipeline.errors.full_messages).to contain_exactly(policy_message)
        end

        context 'when ci_pipeline_shared_seed_timeout is disabled' do
          before do
            stub_feature_flags(ci_pipeline_shared_seed_timeout: false)
          end

          it 'does not mention the policy pipelines' do
            run_chain

            expect(pipeline.errors.full_messages).to contain_exactly(described_class::TIMEOUT_MESSAGE)
          end
        end
      end

      context 'when the policy pipelines used less than 0.05 seconds' do
        let(:seconds_used) { 0.04 }

        it 'does not mention the policy pipelines' do
          run_chain

          expect(pipeline.errors.full_messages).to contain_exactly(described_class::TIMEOUT_MESSAGE)
        end
      end

      context 'when there are no policy pipelines' do
        let(:seconds_used) { 0.0 }

        it 'does not mention the policy pipelines' do
          run_chain

          expect(pipeline.errors.full_messages).to contain_exactly(described_class::TIMEOUT_MESSAGE)
        end
      end
    end

    context 'when the project pipeline finishes in time' do
      let(:seconds_used) { 4.0 }

      before do
        allow_next_instance_of(Gitlab::Ci::Pipeline::Seed::Context) do |seed_context|
          allow(seed_context).to receive(:seconds_since_deadline_set).and_return(3.0)
        end
      end

      it 'adds the time it used to the shared total' do
        expect { run_chain }.to change { pipeline_execution_context.seed_seconds_used }.from(4.0).to(7.0)
      end

      context 'when ci_pipeline_shared_seed_timeout is disabled' do
        before do
          stub_feature_flags(ci_pipeline_shared_seed_timeout: false)
        end

        it 'does not add the time it used' do
          expect { run_chain }.not_to change { pipeline_execution_context.seed_seconds_used }
        end
      end
    end
  end
end
