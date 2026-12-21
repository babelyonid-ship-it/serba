# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Resolvers::VirtualRegistries::Cache::EntriesResolver, feature_category: :virtual_registry do
  include GraphqlHelpers

  describe '#virtual_registry_available?' do
    subject(:resolver) { described_class.new(object: nil, context: query_context(user: nil), field: nil) }

    it 'raises Gitlab::AbstractMethodError' do
      expect { resolver.send(:virtual_registry_available?) }.to raise_error(::Gitlab::AbstractMethodError)
    end
  end
end
