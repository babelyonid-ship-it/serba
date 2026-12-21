# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'shared/milestones/_detail_layout.html.haml', feature_category: :team_planning do
  let(:project) { build_stubbed(:project) }
  let(:milestone) { build_stubbed(:milestone, project: project) }
  let(:description) { '' }
  let(:burndown) { '' }
  let(:page) { Capybara.string(rendered) }

  before do
    stub_template 'shared/milestones/_description.html.haml' => description
    stub_template 'shared/milestones/_burndown.html.haml' => burndown
    stub_template 'shared/milestones/_tabs.html.haml' => 'Milestone tabs'
    stub_template 'shared/milestones/_sidebar.html.haml' => ''
    stub_template 'shared/milestones/_actions.html.haml' => ''

    render 'shared/milestones/detail_layout', milestone: milestone, project: project
  end

  def section(testid)
    page.find("[data-testid='#{testid}']")
  end

  context 'without a description or burndown' do
    it 'shows the tabs in the content and skips the other slots' do
      expect(section('detail-layout-content')).to have_text('Milestone tabs')
      expect(page).to have_no_css("[data-testid='detail-layout-widgets']")
      expect(page).to have_no_css("[data-testid='detail-layout-activity']")
    end
  end

  context 'with a description only' do
    let(:description) { 'Milestone description' }

    it 'shows the description in the content and the tabs in the activity' do
      expect(section('detail-layout-content')).to have_text('Milestone description')
      expect(page).to have_no_css("[data-testid='detail-layout-widgets']")
      expect(section('detail-layout-activity')).to have_text('Milestone tabs')
    end
  end

  context 'with a burndown only' do
    let(:burndown) { 'Milestone burndown' }

    it 'shows the burndown in the content and the tabs in the activity' do
      expect(section('detail-layout-content')).to have_text('Milestone burndown')
      expect(page).to have_no_css("[data-testid='detail-layout-widgets']")
      expect(section('detail-layout-activity')).to have_text('Milestone tabs')
    end
  end

  context 'with a description and a burndown' do
    let(:description) { 'Milestone description' }
    let(:burndown) { 'Milestone burndown' }

    it 'shows the description in the content, the burndown in the widgets and the tabs in the activity' do
      expect(section('detail-layout-content')).to have_text('Milestone description')
      expect(section('detail-layout-content')).to have_no_text('Milestone burndown')
      expect(section('detail-layout-widgets')).to have_text('Milestone burndown')
      expect(section('detail-layout-activity')).to have_text('Milestone tabs')
    end
  end
end
