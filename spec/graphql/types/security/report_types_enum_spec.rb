# frozen_string_literal: true

require 'spec_helper'

RSpec.describe GitlabSchema.types['SecurityReportTypeEnum'] do
  it 'exposes all security report types' do
    expected = Enums::Security.analyzer_types.keys.map { |type| type.to_s.upcase }.map do |name|
      name == 'SKILLGUARD' ? 'SKILL_ANALYZER' : name
    end

    expect(described_class.values.keys).to match_array(expected)
  end

  it 'maps SKILL_ANALYZER to the skillguard analyzer type' do
    expect(described_class.values['SKILL_ANALYZER'].value).to eq(:skillguard)
  end
end
