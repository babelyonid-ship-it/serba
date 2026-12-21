# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Schema::Validation::Validators::MissingTables, feature_category: :database do
  it_behaves_like 'table validators', described_class,
    %w[ci_project_mirrors missing_table operations_user_lists test_table]
end
