# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Gitlab::Themes, :lib, feature_category: :design_system do
  describe '.body_classes' do
    it 'returns a space-separated list of class names' do
      css = described_class.body_classes

      expect(css).to include('ui-indigo')
      expect(css).to include('ui-gray')
      expect(css).to include('ui-blue')
      expect(css).to include('ui-green')
      expect(css).to include('ui-red')
      expect(css).to include('ui-neutral')
    end
  end

  describe '.by_id' do
    it 'returns a Theme by its ID' do
      expect(described_class.by_id(1).name).to eq 'Indigo'
      expect(described_class.by_id(3).name).to eq 'Default'
    end
  end

  describe '.default' do
    it 'returns the default application theme' do
      allow(described_class).to receive(:default_id).and_return(2)
      expect(described_class.default.id).to eq 2
    end

    context 'when configuration default is invalid' do
      before do
        described_class.instance_variable_set(:@default_id, nil)
      end

      after do
        described_class.instance_variable_set(:@default_id, nil)
      end

      it 'prevents an infinite loop when the default is 0' do
        stub_config_setting(default_theme: 0)

        expect(described_class.default.id).to eq described_class::APPLICATION_DEFAULT
      end

      it 'prevents an infinite loop when the default is out of range' do
        out_of_range_id = described_class.valid_ids.max + 1
        stub_config_setting(default_theme: out_of_range_id)

        expect(described_class.default.id).to eq described_class::APPLICATION_DEFAULT
      end
    end
  end

  describe '.each' do
    it 'passes the block to the THEMES Array' do
      ids = []
      described_class.each { |theme| ids << theme.id } # rubocop:disable Style/MapIntoArray -- each is a custom method for Themes
      expect(ids).not_to be_empty
    end
  end

  describe '.valid_ids' do
    it 'returns array of available_themes ids with DEPRECATED_THEME_IDS' do
      expect(described_class.valid_ids).to match_array [1, 6, 4, 7, 5, 8, 9, 10, 2, 3, 11]
    end
  end
end
