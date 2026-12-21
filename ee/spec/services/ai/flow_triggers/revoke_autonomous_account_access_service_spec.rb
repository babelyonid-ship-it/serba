# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::FlowTriggers::RevokeAutonomousAccountAccessService, feature_category: :dap_triggers do
  include_context 'with scheduled triggers available'

  let_it_be(:user) { create(:user) }
  let_it_be(:project) { create(:project, :in_group) }
  let_it_be_with_reload(:account) { create(:service_account, composite_identity_enforced: false) }

  let(:logger) { Ai::Catalog::Logger.build }

  subject(:execute) { described_class.new(service_account: account, project: project, current_user: user).execute }

  before do
    allow(Ai::Catalog::Logger).to receive(:build).and_return(logger)
  end

  before_all do
    project.add_developer(account)
  end

  it 'removes the project membership of the account', :aggregate_failures do
    expect(execute).to be_success

    expect(project.member(account)).to be_nil
  end

  it 'keeps the membership when a trigger in the project still uses the account' do
    create(:ai_flow_trigger, :autonomous, project: project, autonomous_service_account: account)

    expect(execute).to be_success

    expect(project.member(account)).to be_present
  end

  it 'logs when the membership survives the removal' do
    allow_next_instance_of(::Ai::ServiceAccountMemberRemoveService) do |service|
      allow(service).to receive(:execute).and_return(ServiceResponse.success)
    end

    expect(logger).to receive(:warn).with(
      hash_including(
        message: 'Failed to revoke the autonomous service account project access',
        Labkit::Fields::GL_PROJECT_ID => project.id,
        service_account_id: account.id
      )
    )

    expect(execute).to be_error
  end

  it 'tracks the error and logs when the removal raises' do
    error = StandardError.new('member removal failed')

    allow_next_instance_of(::Ai::ServiceAccountMemberRemoveService) do |service|
      allow(service).to receive(:execute).and_raise(error)
    end

    expect(::Gitlab::ErrorTracking).to receive(:track_exception)
      .with(error, project_id: project.id, service_account_id: account.id)
    expect(logger).to receive(:warn)

    expect(execute).to be_error
  end

  context 'when the account is nil' do
    let(:account) { nil }

    it 'does nothing' do
      expect(::Ai::ServiceAccountMemberRemoveService).not_to receive(:new)

      expect(execute).to be_success
    end
  end

  context 'when the user is not a service account' do
    let(:account) { create(:user, developer_of: project) }

    it 'keeps the project membership', :aggregate_failures do
      expect(::Ai::ServiceAccountMemberRemoveService).not_to receive(:new)

      expect(execute).to be_success
      expect(project.member(account)).to be_present
    end
  end

  context 'when the project is nil' do
    subject(:execute) { described_class.new(service_account: account, project: nil, current_user: user).execute }

    it 'does nothing' do
      expect(::Ai::ServiceAccountMemberRemoveService).not_to receive(:new)

      expect(execute).to be_success
    end
  end
end
