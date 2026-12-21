# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['DependencyFirewall'], feature_category: :dependency_firewall do
  specify { expect(described_class.graphql_name).to eq('DependencyFirewall') }
  specify { expect(described_class).to require_graphql_authorizations(:read_dependency_firewall) }
  specify { expect(described_class).to have_graphql_fields(:status) }
end
