# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewallMonitoredPackage, feature_category: :dependency_firewall do
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  describe 'enums' do
    it { is_expected.to define_enum_for(:category).with_values(malicious: 0, vulnerability: 1, license: 2).with_prefix }
    it { is_expected.to define_enum_for(:severity).with_values(::Enums::Vulnerability.severity_levels).with_prefix }
  end

  describe 'validations' do
    it { is_expected.to validate_presence_of(:project_id) }
    it { is_expected.to validate_presence_of(:namespace_id) }
    it { is_expected.to validate_presence_of(:category) }
    it { is_expected.to validate_presence_of(:identifier) }
    it { is_expected.to validate_presence_of(:first_seen_at) }
    it { is_expected.to validate_presence_of(:last_seen_at) }
    it { is_expected.to validate_presence_of(:events_count) }

    it 'rejects an identifier of 513 characters', :aggregate_failures do
      package = build(:dependency_firewall_monitored_package, identifier: 'a' * 513)

      expect(package).not_to be_valid
      expect(package.errors[:identifier]).to include('is too long (maximum is 512 characters)')
    end

    it 'rejects a severity on a malicious row', :aggregate_failures do
      package = build(:dependency_firewall_monitored_package, category: :malicious, severity: :high)

      expect(package).not_to be_valid
      expect(package.errors[:severity]).to include('is only valid for the vulnerability category')
    end

    it 'accepts a severity on a vulnerability row' do
      package = build(:dependency_firewall_monitored_package, :vulnerability,
        project_id: project.id, namespace_id: group.id)

      expect(package).to be_valid
    end
  end

  describe 'severity and category check constraint' do
    it 'rejects a severity on a malicious row in the database' do
      package = build(:dependency_firewall_monitored_package, project_id: project.id, namespace_id: group.id,
        category: :malicious, severity: :high)

      expect { package.save!(validate: false) }
        .to raise_error(ActiveRecord::StatementInvalid, /check_dep_fw_monitored_packages_severity_category/)
    end
  end

  describe '.record!', :clean_gitlab_redis_shared_state do
    let(:seen_at) { Time.zone.parse('2026-12-10 08:00:00') }

    def record(**overrides)
      described_class.record!(
        project_id: project.id, namespace_id: group.id, category: :vulnerability,
        identifier: 'pkg:npm/lodash@4.17.20', seen_at: seen_at, **overrides
      )
    end

    def buffered_entries
      described_class.write_buffer.stage!
      described_class.write_buffer.staged_batch(10).first
    end

    it 'adds one entry to the buffer and writes no row', :aggregate_failures do
      expect { record(severity: :high) }.not_to change { described_class.count }

      expect(buffered_entries).to contain_exactly(
        have_attributes(
          project_id: project.id,
          namespace_id: group.id,
          category: described_class.categories['vulnerability'],
          identifier: 'pkg:npm/lodash@4.17.20',
          severity: described_class.severities['high'],
          first_seen_at: seen_at,
          last_seen_at: seen_at,
          events_count: 1
        )
      )
    end

    it 'buffers a sighting without a severity' do
      record(category: 'malicious')

      expect(buffered_entries).to contain_exactly(
        have_attributes(category: described_class.categories['malicious'], severity: nil)
      )
    end

    context 'with invalid input' do
      using RSpec::Parameterized::TableSyntax

      where(:overrides, :message) do
        { category: :unknown }                    | "'unknown' is not a valid category"
        { severity: :extreme }                    | "'extreme' is not a valid severity"
        { category: :malicious, severity: :high } | 'severity is only valid for the vulnerability category'
        { project_id: '101' }                     | 'project_id must be an integer'
        { namespace_id: nil }                     | 'namespace_id must be an integer'
        { identifier: ' ' }                       | 'identifier must not be blank'
        { identifier: 'a' * 513 }                 | 'identifier is longer than 512 characters'
        { identifier: "pkg:npm/\xFF@1" }          | 'identifier is not valid UTF-8'
        { identifier: "pkg:npm/a\u0000@1" }       | 'identifier contains a NUL byte'
        { seen_at: nil }                          | 'seen_at must be a Time'
        { seen_at: '2026-12-10' }                 | 'seen_at must be a Time'
      end

      with_them do
        it 'raises and buffers nothing', :aggregate_failures do
          expect { record(**overrides) }.to raise_error(ArgumentError, message)
          expect(described_class.write_buffer.live_size).to eq(0)
        end
      end
    end
  end

  describe '.bulk_upsert!' do
    let(:identifier) { 'pkg:npm/evil-pkg@1.0.0' }

    def row(
      category: 'malicious', severity: nil, namespace_id: group.id, first_seen_at: Time.current,
      last_seen_at: Time.current, events_count: 1)
      {
        project_id: project.id,
        namespace_id: namespace_id,
        category: described_class.categories[category],
        identifier: identifier,
        severity: severity && described_class.severities[severity],
        first_seen_at: first_seen_at,
        last_seen_at: last_seen_at,
        events_count: events_count
      }
    end

    def stored
      described_class.find_by!(project_id: project.id, identifier: identifier)
    end

    it 'inserts one row with the given values for a new key', :aggregate_failures do
      first_seen_at = Time.zone.parse('2026-12-10 08:00:00')
      last_seen_at = Time.zone.parse('2026-12-10 09:00:00')

      expect do
        described_class.bulk_upsert!([
          row(category: 'vulnerability', severity: 'high', first_seen_at: first_seen_at,
            last_seen_at: last_seen_at, events_count: 4)
        ])
      end.to change { described_class.count }.by(1)

      expect(stored).to have_attributes(
        project_id: project.id,
        namespace_id: group.id,
        category: 'vulnerability',
        identifier: identifier,
        severity: 'high',
        first_seen_at: first_seen_at,
        last_seen_at: last_seen_at,
        events_count: 4
      )
    end

    it 'merges a second upsert of the same key into one row', :aggregate_failures do
      first_day = Time.zone.parse('2026-12-10 08:00:00')
      second_day = Time.zone.parse('2026-12-11 08:00:00')

      described_class.bulk_upsert!([row(first_seen_at: second_day, last_seen_at: second_day)])
      described_class.bulk_upsert!([row(first_seen_at: first_day, last_seen_at: first_day)])

      expect(described_class.count).to eq(1)
      expect(stored).to have_attributes(events_count: 2, first_seen_at: first_day, last_seen_at: second_day)
    end

    context 'when merging severities' do
      using RSpec::Parameterized::TableSyntax

      where(:first_severity, :second_severity) do
        'high' | 'low'
        'low'  | 'high'
        nil    | 'high'
      end

      with_them do
        it 'keeps the highest severity' do
          described_class.bulk_upsert!([row(category: 'vulnerability', severity: first_severity)])
          described_class.bulk_upsert!([row(category: 'vulnerability', severity: second_severity)])

          expect(stored.severity).to eq('high')
        end
      end
    end

    it 'follows the group of the later last seen', :aggregate_failures do
      group_b = create(:group)
      group_c = create(:group)
      described_class.bulk_upsert!([row(last_seen_at: 3.days.ago)])

      described_class.bulk_upsert!([row(namespace_id: group_b.id, last_seen_at: 1.day.ago)])

      expect(stored.namespace_id).to eq(group_b.id)

      described_class.bulk_upsert!([row(namespace_id: group_c.id, last_seen_at: 2.days.ago)])

      expect(stored.namespace_id).to eq(group_b.id)
    end

    it 'moves the row to the incoming group when the last seen is the same' do
      group_b = create(:group)
      last_seen_at = 1.day.ago
      described_class.bulk_upsert!([row(last_seen_at: last_seen_at)])

      described_class.bulk_upsert!([row(namespace_id: group_b.id, last_seen_at: last_seen_at)])

      expect(stored.namespace_id).to eq(group_b.id)
    end

    it 'sends no statement for an empty list' do
      expect(described_class).not_to receive(:upsert_all)

      described_class.bulk_upsert!([])
    end

    it 'accepts category and severity names' do
      described_class.bulk_upsert!([row.merge(category: 'vulnerability', severity: :high)])

      expect(stored).to have_attributes(category: 'vulnerability', severity: 'high')
    end

    it 'raises the enum error for an unmapped category and writes nothing' do
      expect { described_class.bulk_upsert!([row.merge(category: 99)]) }
        .to raise_error(described_class::InvalidEnumValueError, "'99' is not a valid category")
        .and not_change { described_class.count }
    end

    it 'raises the enum error for an unmapped severity and writes nothing' do
      expect { described_class.bulk_upsert!([row(category: 'vulnerability').merge(severity: 99)]) }
        .to raise_error(described_class::InvalidEnumValueError, "'99' is not a valid severity")
        .and not_change { described_class.count }
    end
  end

  describe '.counts_by_category' do
    let_it_be(:other_project) { create(:project, group: group) }
    let_it_be(:project_in_other_group) { create(:project, :in_group) }

    before_all do
      create(:dependency_firewall_monitored_package, project_id: project.id, namespace_id: group.id,
        identifier: 'pkg:npm/evil-pkg@1.0.0')
      create(:dependency_firewall_monitored_package, project_id: other_project.id, namespace_id: group.id,
        identifier: 'pkg:npm/evil-pkg@1.0.0')
      create(:dependency_firewall_monitored_package, :vulnerability, project_id: project.id, namespace_id: group.id,
        identifier: 'pkg:npm/evil-pkg@1.0.0')
      create(:dependency_firewall_monitored_package, project: project_in_other_group,
        identifier: 'pkg:npm/other-pkg@1.0.0')
      create(:dependency_firewall_monitored_package, :vulnerability, project: project_in_other_group)
    end

    it 'counts distinct identifiers and rows per category for the group only' do
      expect(described_class.counts_by_category(group.id)).to eq(
        'malicious' => { packages: 1, rows: 2 },
        'vulnerability' => { packages: 1, rows: 1 }
      )
    end
  end

  describe '.category_value!' do
    using RSpec::Parameterized::TableSyntax

    where(:category, :value) do
      :malicious      | 0
      'vulnerability' | 1
      'license'       | 2
    end

    with_them do
      it { expect(described_class.category_value!(category)).to eq(value) }
    end

    it 'raises for an unknown name and for an integer value' do
      [:unknown, 1].each do |category|
        expect { described_class.category_value!(category) }
          .to raise_error(ArgumentError, "'#{category}' is not a valid category")
      end
    end
  end

  context 'with loose foreign keys' do
    context 'when the project is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:project) }
        let_it_be(:model) { create(:dependency_firewall_monitored_package, project: parent) }
      end
    end

    context 'when the group is deleted' do
      it_behaves_like 'cleanup by a loose foreign key', on_delete: :async_delete do
        let_it_be(:parent) { create(:group) }
        let_it_be(:model) do
          create(:dependency_firewall_monitored_package, project_id: project.id, namespace_id: parent.id)
        end
      end
    end
  end
end
