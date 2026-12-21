# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'shared/issuable/_issuable.atom.builder', feature_category: :team_planning do
  let(:render_for) do
    ->(issuable, user) do
      allow(view).to receive(:current_user).and_return(user)
      xml = ::Builder::XmlMarkup.new

      render partial: 'shared/issuable/issuable', formats: [:atom], locals: { builder: xml, issuable: issuable }

      xml.target!
    end
  end

  it_behaves_like 'renders the issuable milestone only when readable #security', :issue, :project
  it_behaves_like 'renders the issuable milestone only when readable #security', :merge_request, :source_project
end
