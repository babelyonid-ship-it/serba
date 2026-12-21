# frozen_string_literal: true

require 'fast_spec_helper'

RSpec.describe Gitlab::Database::BackgroundMigration::SubBatchTimeoutError, feature_category: :database do
  let(:caused_by) { StandardError.new('boom') }

  subject(:error) { described_class.new(caused_by) }

  it 'exposes the cause and uses it as the message', :aggregate_failures do
    expect(error.caused_by).to eq(caused_by)
    expect(error.message).to eq('boom')
  end
end
