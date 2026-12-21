# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoSettings::AutoModeClassifier, feature_category: :duo_agent_platform do
  let(:user) { build_stubbed(:user) }
  let(:other_user) { build_stubbed(:user) }

  describe '.available?' do
    it 'follows the duo_auto_mode_classifier flag for the user' do
      stub_feature_flags(duo_auto_mode_classifier: user)

      expect(described_class.available?(user)).to be(true)
      expect(described_class.available?(other_user)).to be(false)
    end
  end
end
