# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Schema::Validation::Validators::MissingSequences, feature_category: :database do
  it_behaves_like 'sequence validators', described_class, %w[
    public.missing_sequence
    public.abuse_events_id_seq
  ], [{}, {}]
end
