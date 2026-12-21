# frozen_string_literal: true

require 'spec_helper'

RSpec.describe FutureDateValidator do
  subject(:record) do
    Class.new do
      include ActiveModel::Model
      include ActiveModel::Validations
      attr_accessor :expires_at

      validates :expires_at, future_date: true
    end.new
  end

  before do
    record.expires_at = date
  end

  context 'with a past date' do
    let(:date) { Date.yesterday }

    it { is_expected.not_to be_valid }
  end

  context 'with the current date' do
    let(:date) { Date.current }

    it { is_expected.to be_valid }
  end

  context 'with a future date' do
    let(:date) { Date.tomorrow }

    it { is_expected.to be_valid }
  end
end
