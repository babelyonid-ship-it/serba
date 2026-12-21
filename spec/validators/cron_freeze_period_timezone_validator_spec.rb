# frozen_string_literal: true

require 'spec_helper'

RSpec.describe CronFreezePeriodTimezoneValidator do
  using RSpec::Parameterized::TableSyntax

  subject(:freeze_period) { create :ci_freeze_period }

  where(:freeze_start, :freeze_end, :is_valid) do
    '0 23 * * 5'  | '0 7 * * 1'  | true
    '0 23 * * 5'  | 'invalid'    | false
    'invalid'     | '0 7 * * 1'  | false
  end

  with_them do
    it 'crontab validation' do
      freeze_period.freeze_start = freeze_start
      freeze_period.freeze_end = freeze_end

      expect(freeze_period.valid?).to eq(is_valid)
    end
  end
end
