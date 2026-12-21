# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DapFactory::ReconcileResult, :aggregate_failures, :use_clean_rails_memory_store_caching,
  feature_category: :dap_triggers do
  let(:factory_consumer) { build_stubbed(:ai_catalog_item_consumer) }
  let(:finished_at) { Time.zone.parse('2026-12-15T10:00:00Z') }
  let(:failures) do
    [{ 'factory_key' => 'build', 'message' => 'Unavailable', 'reason' => 'service_unavailable' }]
  end

  let(:result) do
    described_class.new(status: 'partial', version: '1.2.0', finished_at: finished_at, retrying: true,
      failures: failures)
  end

  describe '.for' do
    it 'returns what was last saved for the factory consumer' do
      result.save(factory_consumer) # rubocop:disable Rails/SaveBang -- not an ActiveRecord save

      loaded = described_class.for(factory_consumer)

      expect(loaded).to have_attributes(status: 'partial', version: '1.2.0', finished_at: finished_at, reason: nil,
        failures: failures)
      expect(loaded).to be_retrying
    end

    it 'returns nil when nothing was saved for the factory consumer' do
      result.save(factory_consumer) # rubocop:disable Rails/SaveBang -- not an ActiveRecord save

      expect(described_class.for(build_stubbed(:ai_catalog_item_consumer))).to be_nil
    end

    it 'reads a result saved with other attributes, filling in defaults' do
      Rails.cache.write(described_class.cache_key(factory_consumer), { 'status' => 'failed', 'bogus' => 1 })

      expect(described_class.for(factory_consumer)).to have_attributes(
        status: 'failed', version: nil, finished_at: nil, retrying?: false, reason: nil, failures: []
      )
    end

    it 'reads a failed result saved with text and no reason' do
      Rails.cache.write(described_class.cache_key(factory_consumer),
        { 'status' => 'failed', 'errors' => ['The user cannot manage flow triggers.'] })

      expect(described_class.for(factory_consumer)).to have_attributes(status: 'failed', reason: nil)
    end

    it 'returns nil when the saved value is not a hash' do
      Rails.cache.write(described_class.cache_key(factory_consumer), 'applied')

      expect(described_class.for(factory_consumer)).to be_nil
    end

    it 'returns nil when the saved status is not one it knows' do
      Rails.cache.write(described_class.cache_key(factory_consumer), { 'status' => 'done' })

      expect(described_class.for(factory_consumer)).to be_nil
    end
  end

  describe '.from_response' do
    it 'is applied when every trigger was applied' do
      response = ServiceResponse.success(payload: { summary: { 'failed' => [] } })

      expect(described_class.from_response(response, version: '1.2.0'))
        .to have_attributes(status: 'applied', version: '1.2.0', retrying?: false, reason: nil, failures: [])
    end

    it 'has no failures when the response has no summary' do
      expect(described_class.from_response(ServiceResponse.success, version: '1.2.0'))
        .to have_attributes(status: 'applied', failures: [])
    end

    it 'is partial with the failed triggers when some could not be applied' do
      response = ServiceResponse.error(message: 'Some triggers could not be applied', reason: :partial,
        payload: { summary: { 'failed' => failures } })

      expect(described_class.from_response(response, version: '1.2.0', retrying: true))
        .to have_attributes(status: 'partial', retrying?: true, reason: nil, failures: failures)
    end

    it 'is failed with the reason when no trigger was attempted' do
      response = ServiceResponse.error(message: 'The user cannot manage flow triggers.', reason: :forbidden,
        payload: { summary: { 'failed' => [] } })

      expect(described_class.from_response(response, version: '1.2.0'))
        .to have_attributes(status: 'failed', reason: 'forbidden', failures: [])
    end
  end

  describe '#initialize' do
    it 'finishes now unless a time is given' do
      freeze_time do
        expect(described_class.new(status: 'applied', version: nil).finished_at).to eq(Time.current)
      end
    end

    it 'refuses a status it does not know' do
      expect { described_class.new(status: 'done', version: nil) }.to raise_error(ArgumentError, /unknown status/)
    end
  end

  describe '#without_retry' do
    it 'keeps everything else' do
      expect(result.without_retry).to have_attributes(status: 'partial', version: '1.2.0', finished_at: finished_at,
        retrying?: false, failures: failures)
    end
  end

  describe '#save' do
    it 'returns the result, and the saved result expires' do
      expect(result.save(factory_consumer)).to be(result)

      travel_to(described_class::CACHE_TTL.from_now + 1.minute) do
        expect(described_class.for(factory_consumer)).to be_nil
      end
    end

    it 'saves a result with no finish time' do
      described_class.new(status: 'failed', version: nil, finished_at: nil)
        .save(factory_consumer) # rubocop:disable Rails/SaveBang -- not an ActiveRecord save

      expect(described_class.for(factory_consumer)).to have_attributes(status: 'failed', finished_at: nil)
    end
  end
end
