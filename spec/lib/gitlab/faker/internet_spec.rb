# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Faker::Internet, feature_category: :shared do
  describe '.unique_username' do
    let(:valid_username) { 'valid_user' }
    let(:invalid_username) { 'user.diff' }

    it 'returns a unique username' do
      allow(FFaker::Internet.unique).to receive(:user_name).and_return(valid_username)

      expect(described_class.unique_username).to eq(valid_username)
    end

    it 'retries when a reserved username is generated' do
      allow(FFaker::Internet.unique).to receive(:user_name).and_return(invalid_username, valid_username)

      expect(described_class.unique_username).to eq(valid_username)

      expect(FFaker::Internet.unique).to have_received(:user_name).exactly(2).times
    end

    context 'when a username starts with a prefix reserved for GitLab AI entities' do
      where(:reserved_username) { %w[ai_user ai-user duo_user duo-user AI_user Duo-user] }

      with_them do
        it 'retries' do
          allow(FFaker::Internet.unique).to receive(:user_name).and_return(reserved_username, valid_username)

          expect(described_class.unique_username).to eq(valid_username)

          expect(FFaker::Internet.unique).to have_received(:user_name).exactly(2).times
        end
      end
    end

    it 'respects the MAX_TRIES constant' do
      stub_const("#{described_class}::MAX_TRIES", 1)
      allow(FFaker::Internet.unique).to receive(:user_name).and_return(invalid_username)

      expect { described_class.unique_username }
        .to raise_error(FFaker::UniqueUtils::RetryLimitExceeded, "Retry limit exceeded for unique_username")
    end
  end
end
