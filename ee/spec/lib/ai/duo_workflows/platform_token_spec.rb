# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Ai::DuoWorkflows::PlatformToken, feature_category: :duo_agent_platform do
  describe '.issued?' do
    using RSpec::Parameterized::TableSyntax

    where(:token_info, :expected) do
      { token_scopes: [:ai_workflows, :mcp] } | true
      { token_scopes: %w[ai_workflows] }     | true
      { token_scopes: [:api] }               | false
      { token_scopes: nil }                  | false
      {}                                     | false
      nil                                    | false
    end

    with_them do
      it { expect(described_class.issued?(token_info)).to be(expected) }
    end
  end
end
