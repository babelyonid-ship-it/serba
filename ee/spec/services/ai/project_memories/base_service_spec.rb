# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ProjectMemories::BaseService, feature_category: :duo_agent_platform do
  describe '#required_permission' do
    it 'raises Gitlab::AbstractMethodError' do
      service = described_class.new(project: build_stubbed(:project), current_user: build_stubbed(:user))

      expect { service.send(:required_permission) }.to raise_error(Gitlab::AbstractMethodError)
    end
  end
end
