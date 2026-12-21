# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mutations::VirtualRegistries::Upstream::Test, feature_category: :virtual_registry do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }

  subject(:mutation) { described_class.new(object: nil, context: query_context, field: nil) }

  specify { expect(described_class).to require_graphql_authorizations(:update_virtual_registry) }

  describe '#available?' do
    it 'raises Gitlab::AbstractMethodError' do
      expect { mutation.send(:available?, nil) }.to raise_error(::Gitlab::AbstractMethodError)
    end
  end

  describe '#upstream_class' do
    it 'raises Gitlab::AbstractMethodError' do
      expect { mutation.send(:upstream_class) }.to raise_error(::Gitlab::AbstractMethodError)
    end
  end
end
