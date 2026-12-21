# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Autocomplete::GroupEntity do
  describe '#as_json' do
    let(:group) { build(:group, id: 1) }

    subject(:json) { described_class.new(group).as_json }

    it 'includes the group ID' do
      expect(json[:id]).to eq(group.id)
    end

    it 'includes the group name' do
      expect(json[:name]).to eq(group.name)
    end

    it 'includes the group avatar URL' do
      expect(json[:avatar_url]).to eq(group.avatar_url)
    end
  end
end
