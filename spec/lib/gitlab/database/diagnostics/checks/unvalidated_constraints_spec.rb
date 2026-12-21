# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Database::Diagnostics::Checks::UnvalidatedConstraints, feature_category: :database do
  let(:connection) { ApplicationRecord.connection }
  let(:prefix) { '_test_uc_' }

  subject(:result) { described_class.new(connection).execute }

  # The test database already holds the NOT VALID constraints of db/structure.sql, so keep
  # the scratch tables only. The catalog query itself still runs for real.
  before do
    allow(connection).to receive(:select_all).and_wrap_original do |original, *args|
      rows = original.call(*args)
      next rows unless args.first == described_class::CONSTRAINTS_QUERY

      rows.to_a.select { |row| row['table_name'].start_with?(prefix) }
    end
  end

  def create_table(name, rows: [], constraints: {}, validated: {})
    connection.execute("CREATE TABLE #{name} (id bigint, v text, w text)")
    rows.each { |values| connection.execute("INSERT INTO #{name} (id, v, w) VALUES (#{values})") }
    validated.each { |con, expr| connection.execute("ALTER TABLE #{name} ADD CONSTRAINT #{con} CHECK (#{expr})") }
    constraints.each do |con, expr|
      connection.execute("ALTER TABLE #{name} ADD CONSTRAINT #{con} CHECK (#{expr}) NOT VALID")
    end
  end

  def listed
    result[:constraints].map { |c| [c[:schema_name], c[:table_name], c[:constraint_name], c[:status]] }
  end

  def error_with_cause(cause_class)
    raise cause_class, 'denied'
  rescue cause_class
    begin
      raise ActiveRecord::StatementInvalid, 'denied'
    rescue ActiveRecord::StatementInvalid => e
      e
    end
  end

  describe '#execute' do
    context 'when a NOT VALID constraint has a violating row' do
      before do
        create_table('_test_uc_a', rows: ["1, NULL, 'x'"], constraints: { c_not_null: 'v IS NOT NULL' })
      end

      it 'lists it as violated with one warning', :aggregate_failures do
        expect(result[:constraints]).to eq([{
          schema_name: 'public', table_name: '_test_uc_a', constraint_name: 'c_not_null',
          definition: '(v IS NOT NULL)', status: 'violated'
        }])
        expect(result).to include(constraints_capped: false, checked_count: 1, severity: 'warning')
        expect(result[:counts]).to eq('warning' => 1)
        expect(result[:findings].pluck(:code, :severity))
          .to eq([%w[unvalidated_constraints_violated warning]])
      end

      it 'leaves statement_timeout as it was' do
        expect { result }.not_to change { connection.select_value('SHOW statement_timeout') }
      end
    end

    context 'when a NULL result passes the constraint' do
      before do
        create_table('_test_uc_b', rows: ["1, 'x', 'abc'", "2, 'x', NULL"],
          constraints: { c_len: 'char_length(w) <= 5' })
      end

      it 'does not list it', :aggregate_failures do
        expect(result).to include(constraints: [], checked_count: 1, findings: [], severity: nil, counts: {})
      end
    end

    context 'when a table has a validated and a NOT VALID constraint' do
      before do
        create_table('_test_uc_c', rows: ["1, 'x', 'y'"],
          validated: { c_valid: 'id > 0' }, constraints: { c_pending: 'id > 5' })
      end

      it 'probes only the NOT VALID one', :aggregate_failures do
        allow(connection).to receive(:select_value).and_call_original
        expect(connection).to receive(:select_value).with(/WHERE NOT/).once.and_call_original

        expect(listed).to eq([%w[public _test_uc_c c_pending violated]])
      end
    end

    context 'when a table has a NOT VALID foreign key' do
      before do
        create_table('_test_uc_fk', rows: ["1, 'x', 'y'"])
        connection.execute(
          'ALTER TABLE _test_uc_fk ADD CONSTRAINT fk_pending FOREIGN KEY (id) REFERENCES users (id) NOT VALID'
        )
      end

      it 'does not probe or list it', :aggregate_failures do
        expect(connection).not_to receive(:select_value)

        expect(result).to include(constraints: [], checked_count: 0)
      end
    end

    context 'when the table is partitioned' do
      before do
        connection.execute('CREATE TABLE _test_uc_p (id bigint, v text) PARTITION BY RANGE (id)')
        connection.execute('CREATE TABLE _test_uc_p1 PARTITION OF _test_uc_p FOR VALUES FROM (1) TO (100)')
        connection.execute("INSERT INTO _test_uc_p1 VALUES (1, NULL)")
        connection.execute('ALTER TABLE _test_uc_p ADD CONSTRAINT c_part CHECK (v IS NOT NULL) NOT VALID')
      end

      it 'lists it once, under the parent' do
        expect(listed).to eq([%w[public _test_uc_p c_part violated]])
      end
    end

    context 'when the constraint sits on a partition in a partitions schema' do
      before do
        connection.execute('CREATE TABLE gitlab_partitions_dynamic._test_uc_part (id bigint, v text)')
        connection.execute('INSERT INTO gitlab_partitions_dynamic._test_uc_part VALUES (1, NULL)')
        connection.execute(
          'ALTER TABLE gitlab_partitions_dynamic._test_uc_part ADD CONSTRAINT c_direct CHECK (v IS NOT NULL) NOT VALID'
        )
      end

      it 'probes and lists it' do
        expect(listed).to eq([%w[gitlab_partitions_dynamic _test_uc_part c_direct violated]])
      end
    end

    context 'when the search path starts with another schema' do
      before do
        create_table('_test_uc_s', rows: ["1, NULL, 'x'"], constraints: { c_path: 'v IS NOT NULL' })
        connection.execute('CREATE SCHEMA _test_uc_empty')
        connection.execute('SET LOCAL search_path TO _test_uc_empty, public')
      end

      it 'still lists the constraint' do
        expect(listed).to eq([%w[public _test_uc_s c_path violated]])
      end
    end

    context 'when two schemas have a table of the same name' do
      before do
        create_table('_test_uc_dup', rows: ["1, NULL, 'x'"], constraints: { c_a: 'v IS NOT NULL' })
        connection.execute('CREATE TABLE gitlab_partitions_dynamic._test_uc_dup (id bigint, v text)')
        connection.execute('INSERT INTO gitlab_partitions_dynamic._test_uc_dup VALUES (1, NULL)')
        connection.execute(
          'ALTER TABLE gitlab_partitions_dynamic._test_uc_dup ADD CONSTRAINT c_b CHECK (v IS NOT NULL) NOT VALID'
        )
      end

      it 'lists them by schema' do
        expect(listed).to eq([
          %w[gitlab_partitions_dynamic _test_uc_dup c_b violated],
          %w[public _test_uc_dup c_a violated]
        ])
      end
    end

    context 'when the table name needs quoting' do
      before do
        connection.execute('CREATE TABLE "_test_uc_Odd Name" (id bigint, v text)')
        connection.execute('INSERT INTO "_test_uc_Odd Name" VALUES (1, NULL)')
        connection.execute(
          'ALTER TABLE "_test_uc_Odd Name" ADD CONSTRAINT c_odd CHECK (v IS NOT NULL) NOT VALID'
        )
      end

      it 'probes and lists it' do
        expect(listed).to eq([
          ['public', '_test_uc_Odd Name', 'c_odd', 'violated']
        ])
      end
    end

    context 'when a probe runs into the probe time limit' do
      before do
        stub_const("#{described_class}::PROBE_TIMEOUT", 0.02)
        create_table('_test_uc_slow', rows: ["1, 'x', 'y'"], constraints: { c_slow: 'pg_sleep(0.2) IS NOT NULL' })
      end

      it 'reports it as not checked', :aggregate_failures do
        expect(listed).to eq([%w[public _test_uc_slow c_slow not_checked]])
        expect(result).to include(checked_count: 0)
        expect(result[:findings].pluck(:code, :severity))
          .to eq([%w[unvalidated_constraints_not_checked warning]])
      end

      it 'leaves statement_timeout as it was' do
        expect { result }.not_to change { connection.select_value('SHOW statement_timeout') }
      end
    end

    context 'when the total budget is used up' do
      before do
        stub_const("#{described_class}::TOTAL_BUDGET", 0)
        create_table('_test_uc_d', rows: ["1, NULL, NULL"],
          constraints: { c_one: 'v IS NOT NULL', c_two: 'w IS NOT NULL' })
      end

      it 'marks the constraints as not checked and sends no probe', :aggregate_failures do
        expect(connection).not_to receive(:select_value)

        expect(listed)
          .to match_array([%w[public _test_uc_d c_one not_checked], %w[public _test_uc_d c_two not_checked]])
        expect(result).to include(checked_count: 0)
        expect(result[:counts]).to eq('warning' => 1)
      end
    end

    context 'when a slow probe uses up the total budget' do
      before do
        stub_const("#{described_class}::TOTAL_BUDGET", 0.1)
        create_table('_test_uc_budget', rows: ["1, NULL, 'y'"],
          constraints: { c_a_slow: 'pg_sleep(0.3) IS NOT NULL', c_b_null: 'v IS NOT NULL' })
      end

      it 'stops the slow probe when the budget ends and does not probe the next one' do
        expect(listed).to eq([
          %w[public _test_uc_budget c_a_slow not_checked],
          %w[public _test_uc_budget c_b_null not_checked]
        ])
      end
    end

    context 'when a probe waits for a lock longer than lock_timeout' do
      before do
        create_table('_test_uc_lock', rows: ["1, NULL, NULL"], constraints: { c_locked: 'v IS NOT NULL' })
        allow(connection).to receive(:select_value).with(/WHERE NOT/).and_raise(ActiveRecord::LockWaitTimeout)
      end

      it 'reports it as not checked' do
        expect(listed).to eq([%w[public _test_uc_lock c_locked not_checked]])
      end
    end

    context 'when the role cannot read the table' do
      before do
        create_table('_test_uc_e', rows: ["1, NULL, NULL"], constraints: { c_denied: 'v IS NOT NULL' })
        allow(connection).to receive(:select_value).with(/WHERE NOT/)
          .and_raise(error_with_cause(PG::InsufficientPrivilege))
      end

      it 'reports it as not checked' do
        expect(listed).to eq([%w[public _test_uc_e c_denied not_checked]])
      end
    end

    context 'when the role really cannot read the table' do
      before do
        create_table('_test_uc_role', rows: ["1, NULL, NULL"], constraints: { c_role: 'v IS NOT NULL' })
        connection.execute('CREATE ROLE _test_uc_reader')
        connection.execute('GRANT USAGE ON SCHEMA public TO _test_uc_reader')
        connection.execute('SET LOCAL ROLE _test_uc_reader')
      end

      it 'reports it as not checked and leaves statement_timeout as it was', :aggregate_failures do
        expect { result }.not_to change { connection.select_value('SHOW statement_timeout') }

        expect(listed).to eq([%w[public _test_uc_role c_role not_checked]])
      end
    end

    context 'when the constraint expression fails on a row' do
      using RSpec::Parameterized::TableSyntax

      where(:case_name, :value, :expression) do
        'an invalid cast'    | "'abc'" | '(w)::integer > 0'
        'a division by zero' | "'0'"   | '10 / (w)::integer > 0'
      end

      with_them do
        before do
          create_table('_test_uc_err', rows: ["1, 'x', #{value}"], constraints: { c_err: expression })
          create_table('_test_uc_other', rows: ["1, NULL, 'x'"], constraints: { c_other: 'v IS NOT NULL' })
        end

        it 'lists it as violated and keeps the other results' do
          expect(listed).to eq([
            %w[public _test_uc_err c_err violated],
            %w[public _test_uc_other c_other violated]
          ])
        end
      end
    end

    context 'when a probe fails for another reason' do
      before do
        create_table('_test_uc_f', constraints: { c_other: 'v IS NOT NULL' })
        allow(connection).to receive(:select_value).with(/WHERE NOT/)
          .and_raise(error_with_cause(PG::UndefinedTable))
      end

      it 'raises' do
        expect { result }.to raise_error(ActiveRecord::StatementInvalid)
      end
    end

    context 'with more constraints than the limit' do
      before do
        stub_const("#{described_class}::CONSTRAINTS_LIMIT", 2)
        create_table('_test_uc_g', rows: ["1, NULL, NULL"],
          constraints: { c_1: 'v IS NOT NULL', c_2: 'w IS NOT NULL', c_3: 'id > 5' })
      end

      it 'caps the list but counts every constraint', :aggregate_failures do
        allow_next_instance_of(described_class) do |check|
          expect(check).to receive(:ns_).with(anything, anything, 3).and_call_original
        end

        expect(result[:constraints].size).to eq(2)
        expect(result).to include(constraints_capped: true, checked_count: 3)
        expect(result[:findings].pluck(:code)).to eq(['unvalidated_constraints_violated'])
      end
    end

    context 'with exactly as many constraints as the limit' do
      before do
        stub_const("#{described_class}::CONSTRAINTS_LIMIT", 2)
        create_table('_test_uc_h', rows: ["1, NULL, NULL"],
          constraints: { c_1: 'v IS NOT NULL', c_2: 'w IS NOT NULL' })
      end

      it 'does not report a cap' do
        expect(result).to include(constraints_capped: false)
      end
    end

    context 'with tables of different sizes' do
      let(:probed) { [] }

      before do
        create_table('_test_uc_a', constraints: { c_big: 'v IS NOT NULL' })
        connection.execute("INSERT INTO _test_uc_a SELECT g, repeat('x', 100), 'y' FROM generate_series(1, 5000) g")
        create_table('_test_uc_z', rows: ["1, 'x', 'y'"], constraints: { c_small: 'v IS NOT NULL' })
        connection.execute('ANALYZE _test_uc_a')
        connection.execute('ANALYZE _test_uc_z')
        allow(connection).to receive(:select_value).and_wrap_original do |original, sql, *args|
          probed << sql[/_test_uc_\w+/]
          original.call(sql, *args)
        end
      end

      it 'probes the smaller table first' do
        result

        expect(probed).to eq(%w[_test_uc_z _test_uc_a])
      end
    end

    context 'with a partitioned table whose partitions are larger than a regular table' do
      let(:probed) { [] }

      before do
        connection.execute('CREATE TABLE _test_uc_p (id bigint, v text) PARTITION BY RANGE (id)')
        connection.execute('CREATE TABLE _test_uc_p1 PARTITION OF _test_uc_p FOR VALUES FROM (1) TO (100000)')
        connection.execute("INSERT INTO _test_uc_p SELECT g, repeat('x', 100) FROM generate_series(1, 5000) g")
        connection.execute('ALTER TABLE _test_uc_p ADD CONSTRAINT c_part CHECK (v IS NOT NULL) NOT VALID')
        create_table('_test_uc_z', rows: ["1, 'x', 'y'"], constraints: { c_small: 'v IS NOT NULL' })
        connection.execute('ANALYZE _test_uc_p')
        connection.execute('ANALYZE _test_uc_z')
        allow(connection).to receive(:select_value).and_wrap_original do |original, sql, *args|
          probed << sql[/_test_uc_\w+/]
          original.call(sql, *args)
        end
      end

      it 'sizes the parent by its partitions and probes the regular table first' do
        result

        expect(probed).to eq(%w[_test_uc_z _test_uc_p])
      end
    end

    context 'with violated and not checked constraints' do
      before do
        create_table('_test_uc_a', rows: ["1, 'x', 'y'"], constraints: { c_ok: 'v IS NOT NULL' })
        create_table('_test_uc_z', rows: ["1, NULL, NULL"], constraints: { c_bad: 'v IS NOT NULL' })
        allow(connection).to receive(:select_value).and_call_original
        allow(connection).to receive(:select_value)
          .with(/_test_uc_a WHERE NOT/).and_raise(error_with_cause(PG::InsufficientPrivilege))
      end

      it 'lists the violated one first', :aggregate_failures do
        expect(listed).to eq([
          %w[public _test_uc_z c_bad violated],
          %w[public _test_uc_a c_ok not_checked]
        ])
        expect(result[:findings].pluck(:code))
          .to eq(%w[unvalidated_constraints_violated unvalidated_constraints_not_checked])
        expect(result[:counts]).to eq('warning' => 2)
      end
    end
  end
end
