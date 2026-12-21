# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Schema::Validation::Validators::DifferentDefinitionTriggers,
  feature_category: :database do
  it_behaves_like 'trigger validators', described_class, ['wrong_trigger']
end
