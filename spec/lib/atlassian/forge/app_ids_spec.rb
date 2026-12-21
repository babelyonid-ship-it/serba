# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Atlassian::Forge::AppIds, feature_category: :integrations do
  describe '.parse' do
    using RSpec::Parameterized::TableSyntax

    where(:value, :ids) do
      nil         | []
      ''          | []
      ' , '       | []
      'a'         | %w[a]
      'a, b'      | %w[a b]
      "a\nb"      | %w[a b]
      "a\r\n\nb" | %w[a b]
    end

    with_them do
      it { expect(described_class.parse(value)).to eq(ids) }
    end
  end
end
