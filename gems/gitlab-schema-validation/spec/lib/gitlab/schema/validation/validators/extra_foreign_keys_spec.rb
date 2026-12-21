# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Schema::Validation::Validators::ExtraForeignKeys, feature_category: :database do
  it_behaves_like 'foreign key validators', described_class, ['public.projects.extra_fk']
end
