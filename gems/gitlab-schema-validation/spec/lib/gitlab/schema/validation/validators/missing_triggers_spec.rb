# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Schema::Validation::Validators::MissingTriggers, feature_category: :database do
  it_behaves_like 'trigger validators', described_class, %w[missing_trigger_1 projects_loose_fk_trigger]
end
