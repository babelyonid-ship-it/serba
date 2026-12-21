# frozen_string_literal: true

require 'spec_helper'

RSpec.describe ::API::Entities::MergeRequestChanges, feature_category: :code_review_workflow do
  let_it_be(:user) { create(:user) }
  let_it_be(:merge_request) { create(:merge_request) }

  let(:entity) { described_class.new(merge_request, current_user: user) }

  subject(:basic_entity) { entity.as_json }

  it "exposes basic entity fields" do
    is_expected.to include(:changes, :overflow)
  end

  context "when #expose_raw_diffs? returns false" do
    let(:file_collection) { merge_request.diffs }

    before do
      allow(entity).to receive(:expose_raw_diffs?).and_return(false)
      allow(merge_request).to receive(:diffs).and_return(file_collection)
      allow(file_collection.diffs).to receive(:overflow?)
    end

    it "does not access merge_request.raw_diffs" do
      expect(merge_request).not_to receive(:raw_diffs)

      basic_entity

      expect(entity).to have_received(:expose_raw_diffs?).twice
      expect(file_collection.diffs).to have_received(:overflow?).once
    end
  end

  context "when #expose_raw_diffs? returns true" do
    let(:raw_diffs) { merge_request.raw_diffs(limits: false) }

    before do
      allow(entity).to receive(:expose_raw_diffs?).and_return(true)
      allow(raw_diffs).to receive(:overflow?).and_call_original
    end

    it "reads merge_request.raw_diffs without checking overflow" do
      expect(merge_request).to receive(:raw_diffs).and_return(raw_diffs)

      basic_entity

      expect(entity).to have_received(:expose_raw_diffs?).twice
      expect(raw_diffs).not_to have_received(:overflow?)
    end
  end

  describe ":overflow field" do
    context "when :access_raw_diffs is true" do
      let(:raw_diffs) { merge_request.raw_diffs(limits: false) }
      let(:entity_with_raw_diffs) do
        described_class.new(merge_request, current_user: user, access_raw_diffs: true).as_json
      end

      before do
        allow(merge_request).to receive(:raw_diffs).and_return(raw_diffs)
        allow(raw_diffs).to receive(:overflow?).and_call_original
      end

      it "reports false" do
        expect(entity_with_raw_diffs[:overflow]).to be_falsy
        expect(raw_diffs).not_to have_received(:overflow?)
      end
    end
  end
end
