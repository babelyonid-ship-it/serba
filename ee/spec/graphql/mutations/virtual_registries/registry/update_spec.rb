# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mutations::VirtualRegistries::Registry::Update, feature_category: :virtual_registry do
  include GraphqlHelpers

  let_it_be(:current_user) { create(:user) }

  specify { expect(described_class).to require_graphql_authorizations(:update_virtual_registry) }

  describe '#virtual_registry_available?' do
    subject(:mutation) { described_class.new(object: nil, context: query_context, field: nil) }

    it 'raises Gitlab::AbstractMethodError' do
      expect { mutation.virtual_registry_available?(nil) }.to raise_error(::Gitlab::AbstractMethodError)
    end
  end
end
