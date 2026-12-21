# frozen_string_literal: true

require 'spec_helper'

RSpec.describe AutoExplain, feature_category: :database do
  describe '.record' do
    before do
      allow(described_class).to receive(:warn)
      allow(described_class).to receive(:warn_blocking_sessions)
      allow(described_class).to receive(:empty_log)
    end

    it 'records the connections and empties the log' do
      expect(described_class).to receive(:record_connections).ordered
      expect(described_class).to receive(:empty_log).ordered

      described_class.record
    end

    context 'when recording raises a StandardError' do
      before do
        allow(described_class).to receive(:record_connections)
          .and_raise(ActiveRecord::QueryCanceled, 'statement timeout')
      end

      it 'does not raise and warns about the failure' do
        expect { described_class.record }.not_to raise_error

        expect(described_class).to have_received(:warn)
          .with('AutoExplain.record failed: ActiveRecord::QueryCanceled: statement timeout')
      end

      it 'reports the blocking sessions' do
        described_class.record

        expect(described_class).to have_received(:warn_blocking_sessions)
      end

      it 'still empties the log' do
        described_class.record

        expect(described_class).to have_received(:empty_log)
      end
    end

    context 'when emptying the log raises a StandardError' do
      before do
        allow(described_class).to receive(:record_connections)
        allow(described_class).to receive(:empty_log).and_raise(ActiveRecord::QueryCanceled, 'statement timeout')
      end

      it 'does not raise and warns about the failure' do
        expect { described_class.record }.not_to raise_error

        expect(described_class).to have_received(:warn)
          .with('AutoExplain.empty_log failed: ActiveRecord::QueryCanceled: statement timeout')
      end
    end

    context 'when recording raises an Exception that is not a StandardError' do
      before do
        allow(described_class).to receive(:record_connections).and_raise(Interrupt)
      end

      it 'does not swallow it' do
        expect { described_class.record }.to raise_error(Interrupt)
      end
    end
  end

  describe '.warn_open_transaction' do
    let(:connection) { instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter) }

    before do
      allow(described_class).to receive(:warn)
    end

    it 'warns, naming the connection, when a transaction is open' do
      allow(connection).to receive_messages(transaction_open?: true, open_transactions: 1)

      described_class.send(:warn_open_transaction, connection, :main)

      expect(described_class).to have_received(:warn).with(/the main connection has 1 open transaction\(s\)/)
    end

    it 'stays quiet when no transaction is open' do
      allow(connection).to receive(:transaction_open?).and_return(false)

      described_class.send(:warn_open_transaction, connection, :main)

      expect(described_class).not_to have_received(:warn)
    end
  end

  describe '.with_fresh_connection' do
    let(:pool) { instance_double(ActiveRecord::ConnectionAdapters::ConnectionPool) }
    let(:fresh_connection) { instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter) }
    let(:main_connection) { instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter, pool: pool) }

    before do
      allow(pool).to receive_messages(checkout: fresh_connection, checkin: nil)
    end

    it 'yields a connection other than the main one and checks it back in' do
      expect { |block| described_class.send(:with_fresh_connection, main_connection, &block) }
        .to yield_with_args(fresh_connection)

      expect(pool).to have_received(:checkin).with(fresh_connection)
    end

    it 'checks the connection back in when the block raises' do
      expect { described_class.send(:with_fresh_connection, main_connection) { raise ActiveRecord::QueryCanceled } }
        .to raise_error(ActiveRecord::QueryCanceled)

      expect(pool).to have_received(:checkin).with(fresh_connection)
    end
  end

  describe '.disable_timeouts' do
    let(:connection) { instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter, execute: nil) }

    it 'disables the statement timeout and bounds the lock timeout' do
      described_class.send(:disable_timeouts, connection)

      expect(connection).to have_received(:execute).with('SET statement_timeout TO 0').ordered
      expect(connection).to have_received(:execute).with("SET lock_timeout TO '5s'").ordered
    end
  end

  describe '.warn_blocking_sessions' do
    let(:pool) { instance_double(ActiveRecord::ConnectionAdapters::ConnectionPool, checkin: nil) }
    let(:connection) { instance_double(ActiveRecord::ConnectionAdapters::PostgreSQLAdapter) }

    before do
      allow(described_class).to receive(:warn)
      allow(ApplicationRecord).to receive(:connection_pool).and_return(pool)
    end

    context 'when the activity can be read' do
      before do
        allow(pool).to receive(:checkout).and_return(connection)
        allow(connection).to receive(:select_all).and_return(ActiveRecord::Result.new(%w[pid], [[1]]))
      end

      it 'warns with the sessions and checks the connection back in', :aggregate_failures do
        described_class.send(:warn_blocking_sessions)

        expect(described_class).to have_received(:warn).with(/pg_stat_activity.*"pid"\s*=>\s*1/)
        expect(pool).to have_received(:checkin).with(connection)
      end
    end

    context 'when checking out a connection raises' do
      before do
        allow(pool).to receive(:checkout).and_raise(ActiveRecord::ConnectionTimeoutError, 'no connection')
      end

      it 'only warns and checks nothing in', :aggregate_failures do
        expect { described_class.send(:warn_blocking_sessions) }.not_to raise_error

        expect(described_class).to have_received(:warn)
          .with(/could not read pg_stat_activity: ActiveRecord::ConnectionTimeoutError: no connection/)
        expect(pool).not_to have_received(:checkin)
      end
    end

    context 'when reading the activity raises' do
      before do
        allow(pool).to receive(:checkout).and_return(connection)
        allow(connection).to receive(:select_all).and_raise(ActiveRecord::QueryCanceled, 'statement timeout')
      end

      it 'only warns and checks the connection back in', :aggregate_failures do
        expect { described_class.send(:warn_blocking_sessions) }.not_to raise_error

        expect(described_class).to have_received(:warn)
          .with('AutoExplain.record could not read pg_stat_activity: ActiveRecord::QueryCanceled: statement timeout')
        expect(pool).to have_received(:checkin).with(connection)
      end
    end
  end
end
