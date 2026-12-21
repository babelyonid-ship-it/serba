# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'issuable list', :js, feature_category: :planning_views do
  let_it_be(:project) { create(:project, :repository) }
  let_it_be(:user)    { create(:user) }

  issuable_types = [:issue, :merge_request]

  before_all do
    project.add_member(user, :developer)
  end

  before do
    sign_in(user)
    issuable_types.each { |type| create_issuables(type) }
  end

  issuable_types.each do |issuable_type|
    it "counts upvotes, downvotes for each #{issuable_type.to_s.humanize}" do
      visit_issuable_list(issuable_type)

      expect(first('[data-testid="issuable-upvotes"]')).to have_text(1)
      expect(first('[data-testid="issuable-downvotes"]')).to have_text(1)
    end

    it 'sorts labels alphabetically' do
      label1 = create(:label, project: project, title: 'a')
      label2 = create(:label, project: project, title: 'z')
      label3 = create(:label, project: project, title: 'x')
      label4 = create(:label, project: project, title: 'b')
      issuable = create_issuable(issuable_type)
      issuable.labels << [label1, label2, label3, label4]

      visit_issuable_list(issuable_type)

      expect(first('.gl-label-text').text).to have_text('a')
      expect(all('.gl-label-text')[1].text).to have_text('b')
      expect(all('.gl-label-text')[2].text).to have_text('x')
      expect(all('.gl-label-text')[3].text).to have_text('z')
    end
  end

  it "counts merge requests closing issues icons for each issue" do
    visit_issuable_list(:issue)

    expect(page).to have_css('[data-testid="merge-requests"]', count: 1)
    expect(first('[data-testid="merge-requests"]').find(:xpath, '..')).to have_text(1)
  end

  def visit_issuable_list(issuable_type)
    case issuable_type
    when :issue then visit project_work_items_path(project)
    else visit project_merge_requests_path(project)
    end
  end

  def create_issuable(issuable_type)
    case issuable_type
    when :issue then create(:issue, project: project)
    else create(:merge_request, :unique_branches, source_project: project)
    end
  end

  def create_issuables(issuable_type)
    3.times do
      issuable =
        case issuable_type
        when :issue then create(:issue, project: project, author: user)
        else create(:merge_request, :unique_branches, :with_head_pipeline, source_project: project)
        end

      create_list(:note_on_issue, 2, noteable: issuable, project: project)

      create(:award_emoji, :downvote, awardable: issuable)
      create(:award_emoji, :upvote, awardable: issuable)
    end

    case issuable_type
    when :issue
      issue = Issue.reorder(:iid).first
      merge_request = create(:merge_request, :unique_branches, source_project: project)

      create(:merge_request_issue, issue: issue, merge_request: merge_request)
    end
  end
end
