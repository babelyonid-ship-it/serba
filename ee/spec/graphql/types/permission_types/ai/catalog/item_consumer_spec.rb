# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Types::PermissionTypes::Ai::Catalog::ItemConsumer, feature_category: :ai_catalog_curation do
  specify do
    expected_permissions = %i[
      read_ai_catalog_item_consumer
      admin_ai_catalog_item_consumer
      execute_ai_catalog_item
      read_ai_catalog_item_consumer_variable
      update_ai_catalog_item_consumer_variable
    ]

    expected_permissions.each do |permission|
      expect(described_class).to have_graphql_field(permission)
    end
  end

  describe 'granular token boundaries' do
    let(:directives) { described_class.directives.select { |d| d.is_a?(::Directives::Authz::GranularScope) } }

    it 'checks the consumer permission on the project or the group', :aggregate_failures do
      expect(directives.map { |d| [d.arguments[:boundary], d.arguments[:boundary_type]] })
        .to contain_exactly(%w[project project], %w[group group])
      expect(directives.map { |d| d.arguments[:permissions] }).to all(eq(%w[read_ai_catalog_item_consumer]))
      expect(directives.map { |d| d.arguments[:skip_reason] }).to all(be_nil)
    end
  end
end
