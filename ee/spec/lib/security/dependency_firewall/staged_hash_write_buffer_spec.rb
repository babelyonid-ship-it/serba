# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Security::DependencyFirewall::StagedHashWriteBuffer, feature_category: :dependency_firewall do
  describe '#remove_staged' do
    it 'needs a subclass to say what to send for an entry' do
      expect { described_class.new(buffer_key: 'test').remove_staged([:entry]) }
        .to raise_error(Gitlab::AbstractMethodError)
    end
  end
end
