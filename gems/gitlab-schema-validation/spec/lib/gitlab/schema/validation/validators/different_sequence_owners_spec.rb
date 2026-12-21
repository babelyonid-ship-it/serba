# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Schema::Validation::Validators::DifferentSequenceOwners, feature_category: :database do
  it_behaves_like 'sequence validators', described_class, %w[
    public.zoekt_repositories_id_seq
  ], [
    {
      current_owner: 'public.wrong_table.id',
      expected_owner: 'public.zoekt_repositories.id'
    }
  ]
end
