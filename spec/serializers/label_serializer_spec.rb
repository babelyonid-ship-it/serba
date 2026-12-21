# frozen_string_literal: true

require 'spec_helper'

RSpec.describe LabelSerializer, feature_category: :team_planning do
  let(:user) { build_stubbed(:user) }

  let(:serializer) do
    described_class.new(user: user)
  end

  subject(:represented) { serializer.represent(resource) }

  describe '#represent' do
    context 'when a single object is being serialized' do
      let(:resource) { build_stubbed(:label) }

      it 'serializes the label object' do
        expect(represented[:id]).to eq resource.id
      end
    end

    context 'when multiple objects are being serialized' do
      let(:num_labels) { 2 }
      let(:resource) { build_stubbed_list(:label, num_labels) }

      it 'serializes the array of labels' do
        expect(represented.size).to eq(num_labels)
      end
    end
  end

  describe '#represent_appearance' do
    context 'when represents only appearance' do
      let(:resource) { build_stubbed(:label) }

      subject(:represented) { serializer.represent_appearance(resource) }

      it 'serializes only attributes used for appearance' do
        expect(represented.keys).to match_array([:id, :title, :color, :project_id, :text_color])
        expect(represented[:id]).to eq(resource.id)
        expect(represented[:title]).to eq(resource.title)
        expect(represented[:color]).to be_color(resource.color)
        expect(represented[:text_color]).to eq(resource.text_color)
        expect(represented[:project_id]).to eq(resource.project_id)
      end
    end
  end
end
