# frozen_string_literal: true

require 'spec_helper'

RSpec.describe WorkItems::DescriptionRenderer, feature_category: :team_planning do
  let(:user) { build(:user) }
  let(:renderer) { described_class.new(user: user) }

  describe '#render' do
    it 'renders pending work items with ObjectRenderer and only_path, then preserves the HTML' do
      work_item = build(:work_item)
      object_renderer = instance_double(Banzai::ObjectRenderer)

      expect(Banzai::ObjectRenderer).to receive(:new)
        .with(user: user, redaction_context: { only_path: true })
        .and_return(object_renderer)
      expect(object_renderer).to receive(:render).with([work_item], :description) do
        work_item.redacted_description_html = "line 1\nline 2"
      end
      expect(Hamlit::RailsHelpers).to receive(:preserve).with("line 1\nline 2").and_return('preserved')

      renderer.render([work_item])

      expect(work_item.redacted_description_html).to eq('preserved')
    end

    it 'skips work items that already have redacted_description_html and leaves that value unchanged' do
      already_rendered = build(:work_item, description: 'later markdown')
      already_rendered.redacted_description_html = 'already-rendered'
      pending_item = build(:work_item)
      object_renderer = instance_double(Banzai::ObjectRenderer)

      expect(Banzai::ObjectRenderer).to receive(:new).and_return(object_renderer)
      expect(object_renderer).to receive(:render).with([pending_item], :description) do
        pending_item.redacted_description_html = '<p>new</p>'
      end
      allow(Hamlit::RailsHelpers).to receive(:preserve) { |html| html }

      renderer.render([already_rendered, pending_item])

      expect(already_rendered.redacted_description_html).to eq('already-rendered')
    end

    it 'does not call ObjectRenderer when every work item is already rendered, or the list is empty' do
      work_item = build(:work_item)
      work_item.redacted_description_html = 'already-rendered'

      expect(Banzai::ObjectRenderer).not_to receive(:new)

      renderer.render([work_item])
      renderer.render([])
    end
  end
end
