# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AuditEvents::AiAuditEvents::Finder, feature_category: :duo_agent_platform do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:workflow) { create(:duo_workflows_workflow) }

  subject(:execute) { described_class.new(workflow: workflow).execute }

  describe '.find_event' do
    let(:event_arguments) { { cloud_event_id: SecureRandom.uuid, created_at: Time.current } }

    where(:clickhouse_enabled, :finder_class, :session_arguments) do
      true  | ::AuditEvents::AiAuditEvents::ClickHouseFinder | { workflow_id: 7 }
      false | ::AuditEvents::AiAuditEvents::PostgresqlFinder | { workflow_id: 7 }
      true  | ::AuditEvents::AiAuditEvents::ClickHouseFinder | { ai_governance_session_id: 11 }
      false | ::AuditEvents::AiAuditEvents::PostgresqlFinder | { ai_governance_session_id: 11 }
    end

    with_them do
      let(:forwarded_arguments) do
        { workflow_id: nil, ai_governance_session_id: nil }.merge(event_arguments).merge(session_arguments)
      end

      it 'dispatches to the finder of the store in use with the session key given' do
        allow(::Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(clickhouse_enabled)

        expect(finder_class).to receive(:find_event).with(**forwarded_arguments).and_return(:event)
        expect(described_class.find_event(**event_arguments, **session_arguments)).to eq(:event)
      end
    end
  end

  describe '.session_key' do
    it 'returns the one session column given', :aggregate_failures do
      expect(described_class.session_key(workflow_id: 7, ai_governance_session_id: nil)).to eq(workflow_id: 7)
      expect(described_class.session_key(workflow_id: nil, ai_governance_session_id: 11))
        .to eq(ai_governance_session_id: 11)
    end

    it 'raises when neither or both session columns are given', :aggregate_failures do
      expect { described_class.session_key(workflow_id: nil, ai_governance_session_id: nil) }
        .to raise_error(ArgumentError)
      expect { described_class.session_key(workflow_id: 7, ai_governance_session_id: 11) }
        .to raise_error(ArgumentError)
    end
  end

  context 'when ClickHouse is globally enabled for analytics' do
    before do
      allow(::Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(true)
    end

    it 'dispatches to the ClickHouse finder' do
      ch_relation = double('clickhouse_relation') # rubocop:disable RSpec/VerifiedDoubles -- query builder, not a fixed interface
      expect(::AuditEvents::AiAuditEvents::ClickHouseFinder)
        .to receive(:new).with(workflow: workflow, created_after: nil).and_return(instance_double(
          ::AuditEvents::AiAuditEvents::ClickHouseFinder, execute: ch_relation
        ))

      expect(execute).to be(ch_relation)
    end

    it 'forwards created_after' do
      created_after = 2.days.ago

      expect(::AuditEvents::AiAuditEvents::ClickHouseFinder)
        .to receive(:new).with(workflow: workflow, created_after: created_after).and_call_original

      described_class.new(workflow: workflow, created_after: created_after).execute
    end
  end

  context 'when ClickHouse is not globally enabled for analytics' do
    before do
      allow(::Gitlab::ClickHouse).to receive(:globally_enabled_for_analytics?).and_return(false)
    end

    it 'dispatches to the PostgreSQL finder' do
      expect(execute).to be_a(ActiveRecord::Relation)
      expect(execute.where_values_hash).to include('workflow_id' => workflow.id)
    end

    it 'forwards created_after' do
      created_after = 2.days.ago

      expect(::AuditEvents::AiAuditEvents::PostgresqlFinder)
        .to receive(:new).with(workflow: workflow, created_after: created_after).and_call_original

      described_class.new(workflow: workflow, created_after: created_after).execute
    end
  end
end
