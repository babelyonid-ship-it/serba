# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::DependencyFirewall::MonitoredPackageWriteBuffer, :clean_gitlab_redis_shared_state,
  feature_category: :dependency_firewall do
  let(:buffer) { described_class.new(buffer_key: 'test_monitored_packages') }
  let(:now) { Time.current.utc.change(usec: 0) }

  def sighting(
    project_id: 101, namespace_id: 11, category: 0, identifier: 'pkg:npm/evil-pkg@1.0.0', severity: nil,
    seen_at: now)
    {
      project_id: project_id,
      namespace_id: namespace_id,
      category: category,
      identifier: identifier,
      severity: severity,
      seen_at: seen_at
    }
  end

  def staged(limit = 10)
    buffer.staged_batch(limit).first
  end

  def drain(limit = 10)
    buffer.stage!
    staged(limit)
  end

  describe 'keys' do
    def ttl_of(key)
      Gitlab::Redis::SharedState.with { |redis| redis.ttl(key) }
    end

    it 'gives the live and the staged key the same hash tag', :aggregate_failures do
      tag = ->(key) { key[/\{(.+?)\}/, 1] }

      expect(tag.call(buffer.send(:buffer_key))).to be_present
      expect(tag.call(buffer.send(:staged_key))).to eq(tag.call(buffer.send(:buffer_key)))
    end

    it 'sets no TTL on the live key' do
      buffer.add(sighting)

      expect(ttl_of(buffer.send(:buffer_key))).to eq(-1)
    end

    it 'sets no TTL on the staged key' do
      buffer.add(sighting)
      buffer.stage!

      expect(ttl_of(buffer.send(:staged_key))).to eq(-1)
    end
  end

  describe '#add' do
    it 'buffers one sighting as a live entry with count 1', :aggregate_failures do
      buffer.add(sighting)

      expect(buffer.live_size).to eq(1)
      expect(drain).to contain_exactly(
        have_attributes(
          project_id: 101,
          namespace_id: 11,
          category: 0,
          identifier: 'pkg:npm/evil-pkg@1.0.0',
          severity: nil,
          first_seen_at: now,
          last_seen_at: now,
          events_count: 1
        )
      )
    end

    it 'merges two sightings of one key into count 2, the earlier first seen and the later last seen' do
      buffer.add(sighting(seen_at: now))
      buffer.add(sighting(seen_at: now - 1.day))

      expect(drain).to contain_exactly(
        have_attributes(events_count: 2, first_seen_at: now - 1.day, last_seen_at: now)
      )
    end

    context 'when merging severities' do
      using RSpec::Parameterized::TableSyntax

      where(:first_severity, :second_severity, :merged_severity) do
        6   | 4   | 6
        4   | 6   | 6
        nil | 6   | 6
        nil | nil | nil
      end

      with_them do
        it 'keeps the highest severity and leaves an absent one absent' do
          buffer.add(sighting(category: 1, severity: first_severity))
          buffer.add(sighting(category: 1, severity: second_severity))

          expect(drain.first.severity).to eq(merged_severity)
        end
      end
    end

    it 'follows the group of the later sighting', :aggregate_failures do
      buffer.add(sighting(namespace_id: 11, seen_at: now - 3.days))
      buffer.add(sighting(namespace_id: 22, seen_at: now - 1.day))

      expect(drain.first.namespace_id).to eq(22)

      buffer.add(sighting(namespace_id: 33, seen_at: now - 2.days))

      expect(drain.first.namespace_id).to eq(22)
    end

    it 'takes the incoming group when the last seen times are equal' do
      buffer.add(sighting(namespace_id: 11))
      buffer.add(sighting(namespace_id: 22))

      expect(drain.first.namespace_id).to eq(22)
    end

    it 'keeps one entry per project, category and identifier' do
      buffer.add(sighting)
      buffer.add(sighting(project_id: 102))
      buffer.add(sighting(category: 2))
      buffer.add(sighting(identifier: 'pkg:npm/evil-pkg@2.0.0'))

      expect(drain.map { |entry| [entry.project_id, entry.category, entry.identifier] }).to contain_exactly(
        [101, 0, 'pkg:npm/evil-pkg@1.0.0'],
        [102, 0, 'pkg:npm/evil-pkg@1.0.0'],
        [101, 2, 'pkg:npm/evil-pkg@1.0.0'],
        [101, 0, 'pkg:npm/evil-pkg@2.0.0']
      )
    end

    it 'reads back an identifier with colons unchanged' do
      purl = 'pkg:golang/github.com/foo/bar@v1.0.0?repository_url=https://example.com:8443'
      buffer.add(sighting(identifier: purl))

      expect(drain.first.identifier).to eq(purl)
    end

    it 'does not change the time object it is given' do
      seen_at = now.getlocal('+05:30')

      expect { buffer.add(sighting(seen_at: seen_at)) }.not_to change { seen_at.utc_offset }
    end

    context 'with a value that is not a non-negative integer' do
      using RSpec::Parameterized::TableSyntax

      where(:attributes) do
        [
          [{ category: 'vulnerability' }],
          [{ namespace_id: 'group' }],
          [{ project_id: 'project' }],
          [{ namespace_id: -5 }],
          [{ severity: 'high' }],
          [{ severity: 6.5 }],
          [{ severity: -1 }],
          [{ seen_at: Time.utc(1960) }]
        ]
      end

      with_them do
        it 'raises and buffers nothing', :aggregate_failures do
          expect { buffer.add(sighting(**attributes)) }.to raise_error(ArgumentError)
          expect(buffer.live_size).to eq(0)
        end
      end
    end
  end

  describe '#stage!' do
    it 'moves the live entries to the staged hash', :aggregate_failures do
      buffer.add(sighting)

      buffer.stage!

      expect(buffer.live_size).to eq(0)
      expect(buffer.staged_size).to eq(1)
    end

    it 'merges the live entries into entries left staged by a failed run' do
      buffer.add(sighting(category: 1, severity: 6, namespace_id: 11, seen_at: now - 2.hours))
      buffer.stage!

      2.times { buffer.add(sighting(category: 1, severity: 4, namespace_id: 22, seen_at: now)) }
      buffer.stage!

      expect(staged).to contain_exactly(
        have_attributes(
          events_count: 3, first_seen_at: now - 2.hours, last_seen_at: now, severity: 6, namespace_id: 22
        )
      )
    end

    it 'keeps the staged entries when nothing new is buffered' do
      buffer.add(sighting)
      buffer.stage!

      buffer.stage!

      expect(staged).to contain_exactly(have_attributes(events_count: 1))
    end
  end

  describe '#staged_batch' do
    it 'returns no entries and the cursor "0" when nothing is staged' do
      expect(buffer.staged_batch(10)).to eq([[], '0'])
    end

    it 'removes nothing', :aggregate_failures do
      buffer.add(sighting)
      buffer.stage!

      expect(staged.size).to eq(1)
      expect(staged.size).to eq(1)
    end

    it 'returns the cursor "0" once the scan is complete' do
      buffer.add(sighting)
      buffer.stage!

      expect(buffer.staged_batch(10).last).to eq('0')
    end

    it 'continues a second page from the cursor of the first', :aggregate_failures do
      identifiers = Array.new(600) { |i| "pkg:npm/evil-pkg@#{i}" }
      identifiers.each { |identifier| buffer.add(sighting(identifier: identifier)) }
      buffer.stage!

      first_page, cursor = buffer.staged_batch(100)
      entries = first_page

      expect(cursor).not_to eq('0')

      until cursor == '0'
        page, cursor = buffer.staged_batch(100, cursor)
        entries += page
      end

      expect(entries.map(&:identifier).uniq).to match_array(identifiers)
    end

    it 'returns entries that convert to the columns of the ledger upsert' do
      buffer.add(sighting(category: 1, severity: 6))

      expect(drain.first.to_row).to eq(
        project_id: 101,
        namespace_id: 11,
        category: 1,
        identifier: 'pkg:npm/evil-pkg@1.0.0',
        severity: 6,
        first_seen_at: now,
        last_seen_at: now,
        events_count: 1
      )
    end
  end

  describe '#remove_staged' do
    it 'deletes an entry that is unchanged since it was read', :aggregate_failures do
      buffer.add(sighting)
      buffer.add(sighting(identifier: 'pkg:npm/other-pkg@1.0.0'))
      entries = drain

      buffer.remove_staged(entries.select { |entry| entry.identifier == 'pkg:npm/evil-pkg@1.0.0' })

      expect(staged).to contain_exactly(have_attributes(identifier: 'pkg:npm/other-pkg@1.0.0'))
    end

    it 'keeps what a second staging added to an entry after it was read' do
      buffer.add(sighting(category: 1, severity: 4, namespace_id: 11, seen_at: now - 2.hours))
      entries = drain

      2.times { buffer.add(sighting(category: 1, severity: 6, namespace_id: 22, seen_at: now)) }
      buffer.stage!

      buffer.remove_staged(entries)

      expect(staged).to contain_exactly(
        have_attributes(
          events_count: 2, first_seen_at: now - 2.hours, last_seen_at: now, severity: 6, namespace_id: 22
        )
      )
    end

    it 'does nothing for an entry that is already gone', :aggregate_failures do
      buffer.add(sighting)
      entries = drain
      buffer.remove_staged(entries)

      buffer.remove_staged(entries)

      expect(buffer.staged_size).to eq(0)
    end

    it 'deletes an entry whose count would drop to zero or below' do
      2.times { buffer.add(sighting) }
      entries = drain
      buffer.remove_staged(entries)

      buffer.add(sighting(seen_at: now + 1.hour))
      buffer.stage!
      buffer.remove_staged(entries)

      expect(buffer.staged_size).to eq(0)
    end

    it 'makes no Redis call when given no entries' do
      expect(Gitlab::Redis::SharedState).not_to receive(:with)

      buffer.remove_staged([])
    end
  end
end
