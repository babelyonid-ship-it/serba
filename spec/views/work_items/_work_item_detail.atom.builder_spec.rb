# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'work_items/_work_item_detail.atom.builder', feature_category: :team_planning do
  let(:render_for) do
    ->(work_item, user) do
      allow(view).to receive(:current_user).and_return(user)
      xml = ::Builder::XmlMarkup.new

      render partial: 'work_items/work_item_detail', formats: [:atom],
        locals: { builder: xml, work_item_detail: work_item }

      xml.target!
    end
  end

  it_behaves_like 'renders the issuable milestone only when readable #security', :work_item, :project
end
