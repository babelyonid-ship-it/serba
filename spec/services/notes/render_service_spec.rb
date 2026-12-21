# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Notes::RenderService, feature_category: :team_planning do
  describe '#execute' do
    it 'renders a Note' do
      note = instance_double(Note)
      wiki = instance_double(ProjectWiki)
      user = instance_double(User)

      expect(Banzai::ObjectRenderer)
        .to receive(:new)
        .with(
          user: user,
          redaction_context: {
            requested_path: 'foo',
            project_wiki: wiki,
            ref: 'bar',
            only_path: nil,
            xhtml: false
          }
        )
        .and_wrap_original do |original, **kwargs|
          original.call(**kwargs).tap do |renderer|
            expect(renderer).to receive(:render).with([note], :note)
          end
        end

      described_class.new(user).execute(
        [note],
        requested_path: 'foo',
        project_wiki: wiki,
        ref: 'bar',
        only_path: nil,
        xhtml: false
      )
    end
  end
end
