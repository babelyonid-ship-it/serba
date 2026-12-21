# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Mutations::Security::TrainingProviderUpdate, feature_category: :vulnerability_management do
  specify { expect(described_class).to require_graphql_authorizations(:update_security_setting) }
end
