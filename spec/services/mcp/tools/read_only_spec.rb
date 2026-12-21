# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mcp::Tools::ReadOnly, feature_category: :mcp_server do
  using RSpec::Parameterized::TableSyntax

  describe '.permitted?' do
    where(:annotations, :permitted) do
      { readOnlyHint: true }  | true
      { readOnlyHint: false } | false
      { readOnlyHint: true, destructiveHint: false } | true
      { readOnlyHint: true, destructiveHint: true } | false
      { readOnlyHint: 'true' } | false
      { readOnlyHint: nil } | false
      {} | false
    end

    with_them do
      it 'requires a Boolean true readOnlyHint and no true destructiveHint' do
        tool = instance_double(Mcp::Tools::Base::BaseService, annotations: annotations)

        expect(described_class.permitted?(tool)).to eq(permitted)
      end
    end
  end
end
