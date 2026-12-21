# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Security::TokenStatus, feature_category: :secret_detection do
  describe '.for' do
    it 'returns unknown when no token was found' do
      expect(described_class.for(nil)).to eq('unknown')
    end

    it 'returns active for an active token' do
      expect(described_class.for(build_stubbed(:personal_access_token))).to eq('active')
    end

    it 'returns inactive for a revoked token' do
      expect(described_class.for(build_stubbed(:personal_access_token, :revoked))).to eq('inactive')
    end

    it 'returns active for a token without active?' do
      expect(described_class.for(Object.new)).to eq('active')
    end

    context 'with a Ci::Runner' do
      it 'returns active for a runner whose token does not expire' do
        expect(described_class.for(build_stubbed(:ci_runner, token_expires_at: nil))).to eq('active')
      end

      it 'returns active for a paused runner' do
        expect(described_class.for(build_stubbed(:ci_runner, :paused))).to eq('active')
      end

      it 'returns active for a runner whose token has not expired' do
        runner = build_stubbed(:ci_runner).tap { |stubbed| stubbed.token_expires_at = 1.day.from_now }

        expect(described_class.for(runner)).to eq('active')
      end

      it 'returns inactive for a runner whose token has expired' do
        runner = build_stubbed(:ci_runner).tap { |stubbed| stubbed.token_expires_at = 1.day.ago }

        expect(described_class.for(runner)).to eq('inactive')
      end

      it 'returns inactive for a paused runner whose token has expired' do
        runner = build_stubbed(:ci_runner, :paused).tap { |stubbed| stubbed.token_expires_at = 1.day.ago }

        expect(described_class.for(runner)).to eq('inactive')
      end
    end

    it 'returns a key of STATUSES' do
      expired_runner = build_stubbed(:ci_runner, :paused).tap { |stubbed| stubbed.token_expires_at = 1.day.ago }
      tokens = [
        nil, Object.new, build_stubbed(:personal_access_token), build_stubbed(:personal_access_token, :revoked),
        build_stubbed(:ci_runner), expired_runner
      ]

      expect(tokens.map { |token| described_class.for(token) })
        .to all(be_in(described_class::STATUSES.keys.map(&:to_s)))
    end
  end
end
