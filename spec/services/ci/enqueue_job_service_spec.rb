# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ci::EnqueueJobService, '#execute', feature_category: :continuous_integration do
  let_it_be(:project) { create(:project) }
  let_it_be(:user) { create(:user, maintainer_of: project) }
  let_it_be_with_reload(:pipeline) { create(:ci_pipeline, project: project, created_at: 1.day.ago) }
  let_it_be_with_reload(:build) { create(:ci_build, :manual, pipeline: pipeline) }

  let(:service) do
    described_class.new(build, current_user: user)
  end

  subject(:execute) { service.execute }

  it 'assigns the user to the job' do
    expect { execute }.to change { build.reload.user }.to(user)
  end

  it 'calls enqueue!' do
    expect(build).to receive(:enqueue!)
    execute
  end

  it 'calls Ci::ResetSkippedJobsService' do
    expect_next_instance_of(Ci::ResetSkippedJobsService) do |service|
      expect(service).to receive(:execute).with(build)
    end

    execute
  end

  it 'returns a service response with a job payload' do
    expect(execute).to eq(build)
  end

  context 'when variables are supplied' do
    let(:job_variables) do
      [{ key: 'first', value: 'first' },
        { key: 'second', value: 'second' }]
    end

    let(:service) do
      described_class.new(build, current_user: user, variables: job_variables)
    end

    it 'assigns the variables to the job' do
      execute
      expect(build.reload.job_variables.map(&:key)).to contain_exactly('first', 'second')
    end
  end

  context 'when the job transition is invalid' do
    let(:failed_build) { create(:ci_build, :failed, pipeline: pipeline) }

    let(:service) do
      described_class.new(failed_build, current_user: user)
    end

    it 'raises StateMachines::InvalidTransition' do
      expect { execute }.to raise_error StateMachines::InvalidTransition
    end
  end

  context 'when the current user cannot play the job' do
    let(:guest) { create(:user, guest_of: project) }

    let(:service) do
      described_class.new(build, current_user: guest)
    end

    it { expect { execute }.to raise_error(Gitlab::Access::AccessDeniedError) }
  end

  context 'when the current user acts through a composite identity token', :request_store do
    let(:human) { create(:user, maintainer_of: project) }
    let(:service_account) do
      create(:user, :service_account, composite_identity_enforced: true, maintainer_of: project)
    end

    let(:service) do
      described_class.new(build, current_user: human)
    end

    before do
      # Mirrors Gitlab::Auth::AuthFinders, which links the service account and hands the
      # scoped human to the request as current_user.
      ::Gitlab::Auth::Identity.new(service_account).link!(human)
      human.composite_identity_enforced!
    end

    it 'does not play the job', :aggregate_failures do
      expect { execute }.to raise_error(Gitlab::Access::AccessDeniedError)
      expect(build.reload).to be_manual
    end

    context 'when the human is loaded without the request override, as in a background job' do
      let(:service) do
        described_class.new(build, current_user: User.find(human.id))
      end

      it 'plays the job' do
        expect { execute }.not_to raise_error
      end
    end
  end

  context 'when the job is manually triggered another user' do
    let(:job_variables) do
      [{ key: 'third', value: 'third' },
        { key: 'fourth', value: 'fourth' }]
    end

    let(:service) do
      described_class.new(build, current_user: user, variables: job_variables)
    end

    it 'assigns the user and variables to the job', :aggregate_failures do
      service.execute

      build.reload

      expect(build.user).to eq(user)
      expect(build.job_variables.map(&:key)).to contain_exactly('third', 'fourth')
    end
  end
end
