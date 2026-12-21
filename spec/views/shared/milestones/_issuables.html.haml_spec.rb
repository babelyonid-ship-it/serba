# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'shared/milestones/_issuables.html.haml' do
  let(:issuables_size) { 100 }

  before do
    allow(view).to receive_messages(
      title: nil,
      subtitle: nil,
      id: nil,
      show_project_name: nil,
      dom_class: '',
      issuables: double(length: issuables_size, blank?: false, present?: true).as_null_object
    )

    stub_template 'shared/milestones/_issuable.html.haml' => ''
  end

  it 'shows the issuables count if show_counter is true' do
    render 'shared/milestones/issuables', show_counter: true
    expect(rendered).to have_content('100')
  end

  it 'renders the issuables list when there are issuables' do
    render 'shared/milestones/issuables', show_counter: true
    expect(rendered).to have_css('ul.content-list')
  end

  it 'does not show the issuables count if show_counter is false' do
    render 'shared/milestones/issuables', show_counter: false
    expect(rendered).to have_no_content('100')
  end

  it 'shows an empty state when there are no issuables', :aggregate_failures do
    allow(view).to receive(:issuables).and_return([])

    render 'shared/milestones/issuables', show_counter: true

    expect(rendered).to have_content('No items yet.')
    expect(rendered).to have_no_css('ul.content-list')
  end

  describe 'a high issuables count' do
    let(:issuables_size) { 1000 }

    it 'shows a delimited number if show_counter is true' do
      render 'shared/milestones/issuables', show_counter: true
      expect(rendered).to have_content('1,000')
    end
  end
end
