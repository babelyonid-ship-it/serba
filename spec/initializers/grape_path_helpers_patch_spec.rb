# frozen_string_literal: true

require 'spec_helper'

# Pins what config/initializers/grape_path_helpers_patch.rb adds: the REST API is loaded
# before grape-path-helpers builds its helper table. See that file for why.
RSpec.describe 'grape-path-helpers patch', feature_category: :api do
  let(:api_class) { Class.new(Grape::API::Instance) }

  it 'loads the REST API before the helper table is built' do
    hide_const('API::API')

    expect { api_class.decorated_routes_by_helper_name }.to raise_error(NameError, /API::API/)
  end

  # Fails if the patch references API::API on every call: each helper call after a code
  # reload would then load the whole REST API again.
  it 'does not load the REST API again once the table is built' do
    table = api_class.decorated_routes_by_helper_name
    hide_const('API::API')

    expect(api_class.decorated_routes_by_helper_name).to equal(table)
  end
end
