# frozen_string_literal: true

require 'spec_helper'

RSpec.describe CronValidator do
  subject(:validatable) do
    Class.new do
      include ActiveModel::Model
      include ActiveModel::Validations
      attr_accessor :cron

      validates :cron, cron: true

      def cron_timezone
        'UTC'
      end
    end.new
  end

  it 'validates valid crontab' do
    validatable.cron = '0 23 * * 5'

    expect(validatable.valid?).to be_truthy
  end

  it 'validates invalid crontab' do
    validatable.cron = 'not a cron'

    expect(validatable.valid?).to be_falsy
  end

  context 'when cron field is not allowlisted' do
    subject(:validatable) do
      Class.new do
        include ActiveModel::Model
        include ActiveModel::Validations
        attr_accessor :cron_partytime

        validates :cron_partytime, cron: true
      end.new
    end

    it 'raises an error' do
      validatable.cron_partytime = '0 23 * * 5'

      expect { validatable.valid? }.to raise_error(StandardError, "Non-allowlisted attribute")
    end
  end
end
