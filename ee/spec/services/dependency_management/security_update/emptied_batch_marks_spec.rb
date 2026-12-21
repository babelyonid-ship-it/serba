# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DependencyManagement::SecurityUpdate::EmptiedBatchMarks, :clean_gitlab_redis_shared_state,
  :freeze_time, feature_category: :dependency_management do
  let(:project) { build_stubbed(:project) }
  let(:key) { "dependency_management:emptied_batches:#{project.id}" }

  def key_exists?
    Gitlab::Redis::SharedState.with { |redis| redis.exists?(key) }
  end

  describe '.first_found' do
    it 'reads back the marks it was given', :aggregate_failures do
      described_class.replace(project, 1 => 1.hour.ago, 2 => Time.current)

      first_found = described_class.first_found(project)

      expect(first_found).to eq(1 => 1.hour.ago, 2 => Time.current)
      expect(first_found.values).to all(be_a(ActiveSupport::TimeWithZone))
    end

    it 'is empty without marks' do
      expect(described_class.first_found(project)).to eq({})
    end

    it 'keeps other projects apart' do
      described_class.replace(build_stubbed(:project), 1 => Time.current)

      expect(described_class.first_found(project)).to eq({})
    end

    it 'is empty and tracks the error when Redis is unreachable' do
      error = Redis::CannotConnectError.new
      allow(Gitlab::Redis::SharedState).to receive(:with).and_raise(error)

      expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error, project_id: project.id)
      expect(described_class.first_found(project)).to eq({})
    end
  end

  describe '.replace' do
    it 'keeps the first time of a mark that is read back and written again' do
      described_class.replace(project, 1 => 1.hour.ago)
      described_class.replace(project, described_class.first_found(project).merge(2 => Time.current))

      expect(described_class.first_found(project)).to eq(1 => 1.hour.ago, 2 => Time.current)
    end

    it 'drops the marks it is not given' do
      described_class.replace(project, 1 => 1.hour.ago, 2 => 1.hour.ago)
      described_class.replace(project, 2 => 1.hour.ago)

      expect(described_class.first_found(project)).to eq(2 => 1.hour.ago)
    end

    it 'expires the marks after 30 days' do
      described_class.replace(project, 1 => Time.current)

      ttl = Gitlab::Redis::SharedState.with { |redis| redis.ttl(key) }

      expect(ttl).to be_within(10).of(30.days.to_i)
    end

    it 'deletes the key when given no marks' do
      described_class.replace(project, 1 => Time.current)
      described_class.replace(project, {})

      expect(key_exists?).to be(false)
    end

    it 'tracks the error and returns nil when Redis is unreachable' do
      error = Redis::CannotConnectError.new
      allow(Gitlab::Redis::SharedState).to receive(:with).and_raise(error)

      expect(Gitlab::ErrorTracking).to receive(:track_exception).with(error, project_id: project.id)
      expect(described_class.replace(project, 1 => Time.current)).to be_nil
    end
  end
end
